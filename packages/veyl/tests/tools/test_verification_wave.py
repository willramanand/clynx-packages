"""Exercise freeze/load helpers in temporary workspaces; never build project code."""
import hashlib
import json
import os
from pathlib import Path
import shutil
import stat
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')


@unittest.skipUnless(POWERSHELL, 'PowerShell 7 is required for verification-wave fixture tests')
class VerificationWave(unittest.TestCase):
    def setUp(self):
        self.temporary = tempfile.TemporaryDirectory(prefix='gpui-wave-fixture-')
        self.root = Path(self.temporary.name)
        self.addCleanup(self.cleanup)
        files = {
            'src/common/core.c3': 'module fixture; const char[*] DATA=$embed("../assets/pattern.bin");\n',
            'src/assets/pattern.bin': b'pattern fixture\x00',
            'src/platform/contracts.c3': 'module platform;\n',
            'src/platform/windows/backend.c3': 'module platform::windows;\n',
            'src/platform/windows/native/window.c': '#include "native.h"\nint window_fixture;\n',
            'src/platform/windows/native/native.h': '#define NATIVE_FIXTURE 1\n',
            'src/unselected/unregistered.c3': 'module not_selected;\n',
            'tests/main.c3': 'module fixture_entry;\n',
            'tests/unit/core.c3': 'module fixture_checks;\n',
            'tests/unit/runner.c3': 'module fixture_runner;\n',
            'tests/data/font_fixture.c3': 'module fonts; const char[*] FONT=$embed("fonts/sample.ttf");\n',
            'tests/data/fonts/sample.ttf': b'font fixture\x00',
            'tests/platform/windows/checks.c3': 'module native_checks;\n',
            'tests/platform/windows/packet.c': '#include "../../../src/platform/windows/native/window.c"\n',
            'tests/abi/dwrite.cpp': 'int abi_fixture;\n',
            'tests/support/main.c3': 'module portable_entry;\n',
            'tests/renderer/text_system.c3': 'module focused_text;\n',
            'tests/renderer/color_pixels.c3': 'module focused_color;\n',
            'tests/renderer/wrapped_pixels.c3': 'module focused_wrapped;\n',
            'examples/windows-prototype/app.c3': 'module app; const char[*] EMBED=$embed("assets/preview.gif");\n',
            'examples/windows-prototype/main.c3': 'module app; fn int main() => 0;\n',
            'examples/windows-prototype/prototype.manifest': '<assembly/>\n',
            'examples/windows-prototype/assets/preview.gif': b'GIF fixture\x00',
            'examples/windows-prototype/assets/sample-pack.txt': 'runtime file fixture\n',
        }
        for relative, content in files.items():
            path = self.root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(content if isinstance(content, bytes) else content.encode('utf-8'))
        self.config = {
            'commonDirectories': ['src/common'], 'commonFiles': ['src/platform/contracts.c3'],
            'testDirectories': ['tests/unit', 'tests/abi', 'tests/data'], 'testEntry': 'tests/main.c3',
            'targets': {'windows-x64': {'implemented': True, 'sourceDirectories': ['src/platform/windows'],
                                      'testDirectories': ['tests/platform/windows'],
                                      'nativeSources': ['src/platform/windows/native/window.c'],
                                      'verificationSources': ['tests/abi/dwrite.cpp'],
                                      'compiler': '.local/compiler.exe', 'builder': 'tools/build/windows.ps1'}},
            'portableCheckDirectories': ['src/common', 'tests/data'], 'portableCheckFiles': ['tests/support/main.c3'],
        }
        (self.root / 'config').mkdir()
        self.write_config()
        (self.root / 'config/engine-public-modules.json').write_text('{"version":1,"modules":[]}\n', encoding='utf-8')
        self.git('init', '-q')
        self.git('add', '.')
        self.git('-c', 'user.name=Wave Fixture', '-c', 'user.email=fixture@example.invalid', 'commit', '-qm', 'fixture')
        self.manifest = self.root / 'build/verification-waves/ready/manifest.json'

    def cleanup(self):
        for path in self.root.rglob('*'):
            if path.is_file():
                path.chmod(stat.S_IWRITE | stat.S_IREAD)
        self.temporary.cleanup()

    def git(self, *args):
        return subprocess.run(['git', '-C', str(self.root), *args], capture_output=True, text=True, check=True).stdout.strip()

    def write_config(self):
        (self.root / 'config/targets.json').write_text(json.dumps(self.config), encoding='utf-8')

    def freeze(self, name='ready', success=True):
        result = subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-File', str(ROOT / 'tools/freeze-check-wave.ps1'),
                                 '-Name', name, '-WorkspaceRoot', str(self.root)], capture_output=True, text=True)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def helper(self, expression, success=True):
        env = dict(os.environ, WAVE_TEST_ROOT=str(self.root), WAVE_TEST_MANIFEST=str(self.manifest),
                   WAVE_TEST_HELPER=str(ROOT / 'tools/lib/verification-wave.ps1'))
        command = "$ErrorActionPreference='Stop'; . $env:WAVE_TEST_HELPER; $root=$env:WAVE_TEST_ROOT; " + expression
        result = subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-Command', command],
                                env=env, capture_output=True, text=True)
        if success:
            self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        else:
            self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        return result

    def test_freeze_captures_exact_lists_embeddings_headers_and_git_head(self):
        original = {p.relative_to(self.root).as_posix(): p.read_bytes() for p in self.root.rglob('*') if p.is_file()}
        self.freeze()
        manifest = json.loads(self.manifest.read_text(encoding='utf-8'))
        self.assertEqual(manifest['original_git_head'], self.git('rev-parse', 'HEAD'))
        self.assertEqual(manifest['schema'], 1)
        entries = {entry['path']: entry for entry in manifest['files']}
        expected = ['config/targets.json', 'config/engine-public-modules.json', 'tests/renderer/text_system.c3', 'tests/renderer/color_pixels.c3',
                    'tests/renderer/wrapped_pixels.c3', 'tests/data/fonts/sample.ttf', 'src/assets/pattern.bin',
                    'src/platform/windows/native/native.h', 'src/platform/windows/native/window.c',
                    'tests/abi/dwrite.cpp', 'tests/platform/windows/packet.c']
        expected += ['examples/windows-prototype/app.c3', 'examples/windows-prototype/main.c3',
                     'examples/windows-prototype/prototype.manifest',
                     'examples/windows-prototype/assets/preview.gif',
                     'examples/windows-prototype/assets/sample-pack.txt']
        self.assertTrue(set(expected) <= entries.keys())
        self.assertNotIn('src/unselected/unregistered.c3', entries)
        self.assertNotIn('tests/unit/runner.c3', manifest['portable']['sources'])
        self.assertIn('examples/windows-prototype/app.c3', manifest['auxiliary_c3'])
        self.assertNotIn('examples/windows-prototype/main.c3', manifest['portable']['sources'])
        self.assertNotIn('examples/windows-prototype/main.c3', manifest['runtime']['windows-x64']['sources'])
        for entry in entries.values():
            snapshot = self.manifest.parent / entry['snapshot']
            self.assertEqual(hashlib.sha256(snapshot.read_bytes()).hexdigest(), entry['sha256'])
            self.assertEqual(snapshot.read_bytes(), original[entry['path']])
        for relative, content in original.items():
            self.assertEqual((self.root / relative).read_bytes(), content)
        created = [p.relative_to(self.root).as_posix() for p in self.root.rglob('*') if p.is_file() and p.relative_to(self.root).as_posix() not in original]
        self.assertTrue(all(path.startswith('build/verification-waves/ready/') for path in created))
        self.helper('$wave=Get-VerificationWave $root $env:WAVE_TEST_MANIFEST; if (!$wave.Config.targets.\'windows-x64\'.implemented) { throw "missing config" }')

    def test_existing_names_and_unsafe_paths_rejected_without_overwrite(self):
        self.freeze()
        original = self.manifest.read_bytes()
        result = self.freeze(success=False)
        self.assertIn('already exists', result.stderr)
        self.assertEqual(self.manifest.read_bytes(), original)
        for name in ('../outside', 'bad.name', 'CON'):
            result = self.freeze(name, success=False)
            self.assertIn('safe simple name', result.stderr)
        self.config['commonFiles'] = ['../outside.c3']
        self.write_config()
        result = self.freeze('invalid-config', success=False)
        self.assertIn('escapes workspace', result.stderr)
        self.assertFalse((self.root / 'build/verification-waves/invalid-config/manifest.json').exists())

    def test_layer_fixture_tree_is_not_captured(self):
        # The real layer-check fixture tree (ok + r1..r9): never compiled, its
        # $embed / #include targets are absent on purpose. Copying it whole catches
        # every discovery path (C3 lists, native file scan, embed/include walk).
        shutil.copytree(ROOT / 'tests/tools/layers', self.root / 'tests/tools/layers')
        self.git('add', '.')
        self.git('-c', 'user.name=Wave Fixture', '-c', 'user.email=fixture@example.invalid', 'commit', '-qm', 'layers')
        self.freeze()
        manifest = json.loads(self.manifest.read_text(encoding='utf-8'))
        captured = [entry['path'] for entry in manifest['files']] + manifest['auxiliary_c3'] \
            + manifest['native_inputs'] + manifest['portable']['sources'] \
            + [path for target in manifest['runtime'].values() for path in target['sources'] + target['tests']]
        self.assertFalse([path for path in captured if path.startswith('tests/tools/layers/')])
        self.assertTrue(list((self.root / 'tests/tools/layers').glob('r*')))
        self.assertIn('tests/renderer/text_system.c3', manifest['auxiliary_c3'])

    def test_layer_violation_blocks_freeze_and_unstamped_wave_rejected(self):
        bad = self.root / 'src/common/framework_leak.c3'
        bad.write_text('module fixture_leak;\nimport fw;\n', encoding='utf-8')
        result = self.freeze('leak', success=False)
        self.assertIn('R2', result.stdout)
        self.assertIn('Layer-boundary check failed', result.stderr)
        self.assertFalse((self.root / 'build/verification-waves/leak').exists())
        bad.unlink()
        self.freeze()
        self.manifest.chmod(stat.S_IWRITE | stat.S_IREAD)
        manifest = json.loads(self.manifest.read_text(encoding='utf-8'))
        self.assertEqual(manifest['layer_check'], 'passed')
        del manifest['layer_check']
        self.manifest.write_text(json.dumps(manifest), encoding='utf-8')
        result = self.helper('Get-VerificationWave $root $env:WAVE_TEST_MANIFEST | Out-Null', success=False)
        self.assertIn('layer-boundary gate', result.stderr)

    def test_hash_mutation_and_membership_mutation_detected(self):
        self.freeze()
        snapshot = self.manifest.parent / 'inputs/src/common/core.c3'
        snapshot.chmod(stat.S_IWRITE | stat.S_IREAD)
        original = snapshot.read_bytes()
        snapshot.write_bytes(original + b'changed')
        result = self.helper('Get-VerificationWave $root $env:WAVE_TEST_MANIFEST | Out-Null', success=False)
        self.assertIn('snapshot hash drift', result.stderr)
        snapshot.write_bytes(original)
        self.manifest.chmod(stat.S_IWRITE | stat.S_IREAD)
        manifest = json.loads(self.manifest.read_text(encoding='utf-8'))
        manifest['portable']['sources'].append('tests/renderer/color_pixels.c3')
        self.manifest.write_text(json.dumps(manifest), encoding='utf-8')
        result = self.helper('Get-VerificationWave $root $env:WAVE_TEST_MANIFEST | Out-Null', success=False)
        self.assertIn('source membership hash drift', result.stderr)

    @unittest.skipUnless(os.name == 'nt', 'NTFS junction behavior requires Windows')
    def test_new_junction_is_rejected_after_an_earlier_valid_call(self):
        result = self.helper(
            'Resolve-VerificationWorkspacePath $root "src/common/core.c3" -MustExist | Out-Null; '
            'New-Item -ItemType Junction -Path (Join-Path $root "linked") '
            '-Target (Join-Path $root "src/common") | Out-Null; '
            'Resolve-VerificationWorkspacePath $root "linked/core.c3" -MustExist | Out-Null',
            success=False)
        if 'New-Item: Access is denied' in result.stderr:
            self.skipTest('Environment does not permit creating junction fixtures')
        self.assertIn('cannot traverse a link', result.stderr)

    def test_live_edits_and_new_files_do_not_change_config_or_membership(self):
        self.freeze()
        frozen = json.loads(self.manifest.read_text(encoding='utf-8'))
        (self.root / 'src/common/later.c3').write_text('module later;\n', encoding='utf-8')
        (self.root / 'src/common/core.c3').write_text('mutated live source\n', encoding='utf-8')
        self.config['commonDirectories'] = ['src/unselected']
        self.write_config()
        result = self.helper('''$wave=Get-VerificationWave $root $env:WAVE_TEST_MANIFEST;
            $sources=@(Get-VerificationSources $root $wave runtime);
            if ($sources | Where-Object { $_ -like '*later.c3' -or $_ -like '*unregistered.c3' }) { throw 'source membership changed' };
            if ($wave.Config.commonDirectories[0] -ne 'src/common') { throw 'config changed' };
            $input=Resolve-VerificationInput $root $wave 'src/common/core.c3';
            if ((Get-Content -LiteralPath $input -Raw) -notlike '*module fixture*') { throw 'source bytes changed' };
            $sources | ConvertTo-Json -Compress''')
        self.assertEqual(len(json.loads(result.stdout)), len(frozen['runtime']['windows-x64']['sources']))
        self.helper("$wave=Get-VerificationWave $root $env:WAVE_TEST_MANIFEST; Resolve-VerificationInput $root $wave 'src/common/later.c3'", success=False)

    def test_distinct_wave_outputs_redirected_native_and_unchanged_live_helpers(self):
        self.freeze()
        result = self.helper('''$wave=Get-VerificationWave $root $env:WAVE_TEST_MANIFEST;
            $backend=Get-VerificationBackend $root $wave $wave.Config.targets.'windows-x64';
            $value=[ordered]@{
                checked=Get-VerificationOutput $root $wave runtime checked 'build/runtime';
                unchecked=Get-VerificationOutput $root $wave runtime unchecked 'build/runtime';
                focused=Get-VerificationOutput $root $wave text-system checked 'build/text-system';
                native=$backend.nativeSources; verification=$backend.verificationSources;
                live=Get-VerificationOutput $root $null portable checked 'build/portable-checks';
                live_input=Resolve-VerificationInput $root $null 'src/common/core.c3'
            }; $value | ConvertTo-Json -Compress''')
        value = json.loads(result.stdout)
        self.assertEqual(len({value['checked'], value['unchecked'], value['focused']}), 3)
        for name in ('checked', 'unchecked', 'focused'):
            self.assertTrue(Path(value[name]).is_relative_to(self.manifest.parent / 'results'))
        self.assertTrue(all(path.replace('\\', '/').startswith('build/verification-waves/ready/inputs/') for path in value['native'] + value['verification']))
        self.assertEqual(Path(value['live']), self.root / 'build/portable-checks')
        self.assertEqual(Path(value['live_input']), self.root / 'src/common/core.c3')

    def test_script_entrypoints_have_wave_option_and_preserve_native_glyph_source(self):
        for filename in ('check-runtime.ps1', 'check-portable.ps1', 'check-text-system.ps1', 'check-color-pixels.ps1', 'check-wrapped-pixels.ps1', 'check-glyph-pixels.ps1', 'check-force-width-pixels.ps1', 'check-window-text-pixels.ps1', 'check-styled-line-pixels.ps1'):
            text = (ROOT / 'tools' / filename).read_text(encoding='utf-8')
            self.assertIn('[string]$Wave', text)
            self.assertIn('Get-VerificationWave', text)
            self.assertIn('Get-VerificationOutput', text)
            self.assertIn('Push-Location -LiteralPath $waveState.InputRoot', text)
            self.assertIn('finally { if ($compileLocationPushed) { Pop-Location } }', text)
            self.assertIn('-Relative', text)
        text = (ROOT / 'tools/check-text-system.ps1').read_text(encoding='utf-8')
        self.assertIn('tests/platform/windows/shaped_glyphs.c3', text)

    @unittest.skipUnless(os.name == 'nt' and (Path.home()/'.cargo/bin/cargo.exe').is_file(), 'Installed Windows Rust toolchain required')
    def test_captured_native_kernel_builds_independently(self):
        self.native_kernel_fixture('path', 'gpui_c3_path', 'Build-PathNative')

    @unittest.skipUnless(os.name == 'nt' and (Path.home()/'.cargo/bin/cargo.exe').is_file(), 'Installed Windows Rust toolchain required')
    def test_captured_layout_kernel_builds_independently(self):
        self.native_kernel_fixture('layout', 'gpui_c3_layout', 'Build-LayoutNative')

    @unittest.skipUnless(os.name == 'nt' and (Path.home()/'.cargo/bin/cargo.exe').is_file(), 'Installed Windows Rust toolchain required')
    def test_captured_svg_kernel_builds_independently(self):
        self.native_kernel_fixture('svg', 'gpui_c3_svg', 'Build-SvgNative')

    def native_kernel_fixture(self, kernel, crate, function):
        import ctypes
        native = self.root/'native'/kernel
        (native/'src').mkdir(parents=True)
        (native/'Cargo.toml').write_text(f'[package]\nname="{crate}"\nversion="0.1.0"\nedition="2021"\n[lib]\ncrate-type=["cdylib"]\n', encoding='utf-8')
        (native/'Cargo.lock').write_text(f'version = 4\n[[package]]\nname="{crate}"\nversion="0.1.0"\n', encoding='utf-8')
        (native/'pin.json').write_text('{"compiled_registry_packages":[]}', encoding='utf-8')
        source = native/'src/lib.rs'
        source.write_text('#[no_mangle] pub extern "C" fn wave_value()->u32 {17}\n', encoding='utf-8')
        self.freeze()
        manifest = json.loads(self.manifest.read_text(encoding='utf-8'))
        self.assertIn(f'native/{kernel}/src/lib.rs', manifest['native_inputs'])
        source.write_text('#[no_mangle] pub extern "C" fn wave_value()->u32 {29}\n', encoding='utf-8')
        builder = str(ROOT/f'tools/build/{kernel}.ps1').replace("'", "''")
        result = self.helper(f". '{builder}'; " + '''$wave=Get-VerificationWave $root $env:WAVE_TEST_MANIFEST;
            $beforeCargo=$env:CARGO_HOME; $beforeTarget=$env:CARGO_TARGET_DIR;
            $frozen=Build-PathNative $root -ProjectSourceRoot $wave.InputRoot;
            $live=Build-PathNative $root;
            if ($env:CARGO_HOME -ne $beforeCargo -or $env:CARGO_TARGET_DIR -ne $beforeTarget) { throw 'native builder leaked environment' };
            [ordered]@{frozen=$frozen.RuntimeFiles[0]; live=$live.RuntimeFiles[0]; captured=$frozen.Captured; source=$frozen.Source} | ConvertTo-Json -Compress'''.replace('Build-PathNative', function))
        observed = json.loads(result.stdout.strip().splitlines()[-1])
        self.assertTrue(observed['captured'])
        self.assertNotEqual(observed['frozen'], observed['live'])
        self.assertIn('verification-waves', observed['source'])
        def value(path):
            library = ctypes.CDLL(path)
            try:
                library.wave_value.restype = ctypes.c_uint32
                return library.wave_value()
            finally:
                free = ctypes.WinDLL('kernel32').FreeLibrary
                free.argtypes = [ctypes.c_void_p]
                free.restype = ctypes.c_int
                self.assertTrue(free(library._handle))
        self.assertEqual(value(observed['frozen']), 17)
        self.assertEqual(value(observed['live']), 29)

    def test_compact_compiler_arguments_and_compile_scope_restore(self):
        for index in range(600):
            (self.root / f'src/common/m{index:04d}.c3').write_text('module many_sources;\n', encoding='utf-8')
        name = 'ready-' + 'long-wave-' * 5
        self.manifest = self.root / 'build/verification-waves' / name / 'manifest.json'
        self.freeze(name)
        fake = self.root / 'fake-compiler.ps1'
        fake.write_text('''if ($env:WAVE_FAKE_FAIL -eq 'yes') { throw 'fixture compile failure' }
            $flat=@($args | ForEach-Object { $_ })
            foreach ($value in $flat) {
                if ($value.EndsWith('.c3') -and !(Test-Path -LiteralPath $value -PathType Leaf)) { throw "missing compact input $value" }
            }
            [ordered]@{location=(Get-Location).Path; arguments=$flat} | ConvertTo-Json -Compress
            ''', encoding='utf-8')
        script = (ROOT / 'tools/check-portable.ps1').read_text(encoding='utf-8')
        compile_block = script.split('# BEGIN SCOPED VERIFICATION COMPILE', 1)[1].split('# END SCOPED VERIFICATION COMPILE', 1)[0]
        result = self.helper('''. (Join-Path (Split-Path $env:WAVE_TEST_HELPER) 'project.ps1');
            $waveState=Get-VerificationWave $root $env:WAVE_TEST_MANIFEST;
            $absolute=@(Get-VerificationSources $root $waveState portable);
            $sources=@(Get-VerificationSources $root $waveState portable -Relative);
            $absoluteLength=($absolute -join ' ').Length;
            $relativeLength=($sources -join ' ').Length;
            if ($absoluteLength -le 32767 -or $relativeLength -ge 30000) { throw "fixture did not reproduce compact budget: $absoluteLength/$relativeLength" };
            $focused=Resolve-VerificationInput $root $waveState 'tests/renderer/color_pixels.c3' -Relative;
            if ([IO.Path]::IsPathRooted($focused)) { throw 'auxiliary input is still absolute' };
            $compiler=Join-Path $root 'fake-compiler.ps1'; $output=Join-Path $root 'build/fake-output';
            $safety='--safe=yes'; $link=@('-z',(Join-Path $root 'fake-absolute.dll.lib'));
            $before=(Get-Location).Path;
            $compiled=@(& {''' + compile_block + '''});
            if ((Get-Location).Path -ne $before) { throw 'compile success changed caller location' };
            $observed=$compiled -join "`n" | ConvertFrom-Json;
            if ($observed.location -ne $waveState.InputRoot) { throw 'compiler did not run from input root' };
            if (!($observed.arguments -contains $link[1]) -or !($observed.arguments -contains "$output/core-ui-checks")) { throw 'absolute link/output changed' };
            $inputs=@($observed.arguments | Where-Object { $_ -ne 'compile' -and $_ -notmatch '^-' -and $_ -ne $link[1] -and $_ -ne "$output/core-ui-checks" });
            $compiledFiles=@(Expand-C3InputArguments $inputs $waveState.InputRoot | Sort-Object -Unique);
            if (Compare-Object $compiledFiles @($sources | Sort-Object -Unique)) { throw 'directory arguments changed the compiled file set' };
            $compactLength=($inputs -join ' ').Length;
            $env:WAVE_FAKE_FAIL='yes'; $caught=$false;
            try { & {''' + compile_block + '''} } catch { $caught=$true } finally { Remove-Item Env:WAVE_FAKE_FAIL };
            if (!$caught -or (Get-Location).Path -ne $before) { throw 'compile failure did not restore caller location' };
            [ordered]@{absolute_length=$absoluteLength; relative_length=$relativeLength; compact_length=$compactLength; sources=$sources.Count; restored=$true} | ConvertTo-Json -Compress''')
        observed = json.loads(result.stdout)
        self.assertGreater(observed['absolute_length'], 32767)
        self.assertLess(observed['relative_length'], 30000)
        # Directory arguments keep the line flat as the file count grows.
        self.assertLess(observed['compact_length'], observed['relative_length'] // 2)
        self.assertGreaterEqual(observed['sources'], 600)
        self.assertTrue(observed['restored'])


if __name__ == '__main__':
    unittest.main()
