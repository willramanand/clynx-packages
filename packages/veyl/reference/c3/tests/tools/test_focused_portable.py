"""Focused portable runner behavior without C3 or native kernel builds."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')


@unittest.skipUnless(POWERSHELL, 'PowerShell 7 is required for focused portable fixture tests')
class FocusedPortable(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='gpui-focused-fixture-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        self.script = (ROOT / 'tools/check-portable.ps1').read_text(encoding='utf-8')
        tools = self.root / 'tools'
        (tools / 'lib').mkdir(parents=True)
        (tools / 'build').mkdir()
        (tools / 'check-portable.ps1').write_text(self.script, encoding='utf-8')
        shutil.copy(ROOT / 'tools/lib/project.ps1', tools / 'lib/project.ps1')
        shutil.copy(ROOT / 'tools/lib/quiet-gate.ps1', tools / 'lib/quiet-gate.ps1')
        (tools / 'check-fp-math.ps1').write_text('', encoding='utf-8')  # IR guard needs c3c
        # Stub wave lib: -Wave yields a fake frozen state; the layer gate records
        # its call and throws when FOCUSED_LAYER_FAIL is set.
        (tools / 'lib/verification-wave.ps1').write_text(
            'function Get-VerificationWave($Root, $Manifest) { if ($Manifest) { return @{InputRoot=$Root} } return $null }\n'
            'function Invoke-LayerBoundaryCheck($Root) {\n'
            "    Set-Content -LiteralPath (Join-Path $Root 'layer-checked') -Value yes\n"
            "    if ($env:FOCUSED_LAYER_FAIL) { throw 'fixture layer violation' }\n"
            '}\n', encoding='utf-8')
        # build-started records whether the layer gate ran before any native build.
        (tools / 'build/layout.ps1').write_text(
            "$gated=Test-Path -LiteralPath (Join-Path $PSScriptRoot '../../layer-checked'); "
            "Set-Content -LiteralPath (Join-Path $PSScriptRoot '../../build-started') -Value \"gated=$gated\"; "
            "throw 'fixture reached native build'\n", encoding='utf-8')

    def run_ps(self, *arguments, **kwargs):
        return subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', *arguments],
                              capture_output=True, text=True, **kwargs)

    def assert_rejected_before_build(self, arguments, message):
        result = self.run_ps('-File', str(self.root / 'tools/check-portable.ps1'), *arguments)
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn(message, result.stderr)
        self.assertFalse((self.root / 'build-started').exists())

    def test_fast_full_preflight_is_admitted(self):
        result=self.run_ps('-File',str(self.root/'tools/check-portable.ps1'),'-Fast')
        self.assertNotEqual(result.returncode,0,result.stdout+result.stderr)
        self.assertIn('fixture reached native build',result.stderr)
        self.assertEqual((self.root/'build-started').read_text().strip(),'gated=True')

    def test_live_run_gates_layers_before_build(self):
        for arguments in (['-Fast'], ['-Fast', '-Entry', 'tests/focused/fixture.c3']):
            with self.subTest(arguments=arguments):
                for marker in ('layer-checked', 'build-started'):
                    (self.root / marker).unlink(missing_ok=True)
                result = self.run_ps('-File', str(self.root / 'tools/check-portable.ps1'), *arguments)
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn('fixture reached native build', result.stderr)
                self.assertEqual((self.root / 'build-started').read_text().strip(), 'gated=True')

    def test_layer_violation_stops_before_build(self):
        result = self.run_ps('-File', str(self.root / 'tools/check-portable.ps1'), '-Fast',
                             env=dict(os.environ, FOCUSED_LAYER_FAIL='yes'))
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('fixture layer violation', result.stderr)
        self.assertTrue((self.root / 'layer-checked').exists())
        self.assertFalse((self.root / 'build-started').exists())

    def test_frozen_wave_skips_live_layer_scan(self):
        result = self.run_ps('-File', str(self.root / 'tools/check-portable.ps1'), '-Fast',
                             '-Wave', 'build/verification-waves/fixture/manifest.json')
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('fixture reached native build', result.stderr)
        self.assertFalse((self.root / 'layer-checked').exists())
        self.assertEqual((self.root / 'build-started').read_text().strip(), 'gated=False')

    def test_invalid_entry_paths_reject_before_native_build(self):
        for entry in ('../outside.c3', 'tests/focused/../outside.c3',
                      'tests/focused/nested/check.c3', 'tests/unit/check.c3',
                      'tests/focused/check.ps1', 'C:/outside.c3'):
            with self.subTest(entry=entry):
                self.assert_rejected_before_build(
                    ['-Entry', entry], 'Focused entry must be a C3 file directly inside tests/focused')

    def test_compiler_optimization_and_location_restoration(self):
        block = self.script.split('# BEGIN SCOPED VERIFICATION COMPILE', 1)[1].split(
            '# END SCOPED VERIFICATION COMPILE', 1)[0]
        fake = self.root / 'fake-compiler.ps1'
        fake.write_text("""if ($env:FOCUSED_FAKE_FAIL -eq 'yes') { throw 'fixture compiler failure' }
[ordered]@{location=(Get-Location).Path; arguments=@($args | ForEach-Object { $_ })} | ConvertTo-Json -Compress
""", encoding='utf-8')
        caller = self.root / 'caller'
        caller.mkdir()
        frozen = self.root / 'frozen'
        frozen.mkdir()
        env = dict(os.environ, FOCUSED_ROOT=str(self.root), FOCUSED_COMPILER=str(fake),
                   FOCUSED_FROZEN=str(frozen))
        for fast in (False, True):
            for wave in (False, True):
                with self.subTest(fast=fast, wave=wave):
                    command = """$ErrorActionPreference='Stop';
$root=$env:FOCUSED_ROOT; $compiler=$env:FOCUSED_COMPILER; . (Join-Path $root 'tools/lib/project.ps1');
$sources=@('tests/focused/fixture.c3'); $safety='--safe=yes'; $output='fixture-output'; $link=@();
$Fast=FAST_VALUE; $waveState=WAVE_VALUE;
$before=(Get-Location).Path;
$observed=@(& {COMPILE_BLOCK}) -join "`n" | ConvertFrom-Json;
$afterSuccess=(Get-Location).Path;
$env:FOCUSED_FAKE_FAIL='yes'; $failure='';
try { & {COMPILE_BLOCK} } catch { $failure=$_.Exception.Message }
[ordered]@{compile=$observed; before=$before; after_success=$afterSuccess;
    after_failure=(Get-Location).Path; failure=$failure} | ConvertTo-Json -Depth 5 -Compress
""".replace('FAST_VALUE', '$true' if fast else '$false').replace(
                        'WAVE_VALUE', '@{InputRoot=$env:FOCUSED_FROZEN}' if wave else '$null').replace(
                        'COMPILE_BLOCK', block)
                    result = self.run_ps('-Command', command, cwd=caller, env=env)
                    self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                    observed = json.loads(result.stdout)
                    arguments = observed['compile']['arguments']
                    self.assertEqual([arg for arg in arguments if arg.startswith('-O')],
                                     ['-O0' if fast else '-O1'])
                    self.assertIn('--safe=yes', arguments)
                    self.assertEqual(Path(observed['compile']['location']), frozen if wave else self.root)
                    self.assertEqual(Path(observed['before']), caller)
                    self.assertEqual(observed['after_success'], observed['before'])
                    self.assertEqual(observed['after_failure'], observed['before'])
                    self.assertIn('fixture compiler failure', observed['failure'])


@unittest.skipUnless(POWERSHELL, 'PowerShell 7 is required for focused runtime fixture tests')
class FocusedRuntimeLayerGate(unittest.TestCase):
    """check-focused-runtime gates layers on live runs only, before the native build."""
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='gpui-focused-runtime-fixture-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        tools = self.root / 'tools'
        (tools / 'lib').mkdir(parents=True)
        (tools / 'build').mkdir()
        (self.root / 'config').mkdir()
        shutil.copy(ROOT / 'tools/check-focused-runtime.ps1', tools / 'check-focused-runtime.ps1')
        shutil.copy(ROOT / 'tools/lib/quiet-gate.ps1', tools / 'lib/quiet-gate.ps1')
        (tools / 'lib/project.ps1').write_text('', encoding='utf-8')
        (self.root / 'config/targets.json').write_text('{"targets":{"windows-x64":{}}}', encoding='utf-8')
        (tools / 'lib/verification-wave.ps1').write_text(
            'function Get-VerificationWave($Root, $Manifest) { if ($Manifest) { return @{InputRoot=$Root; Config=@{targets=@{\'windows-x64\'=@{}}}} } return $null }\n'
            'function Get-VerificationBackend($Root, $Wave, $Backend) { return $Backend }\n'
            'function Invoke-LayerBoundaryCheck($Root) {\n'
            "    Set-Content -LiteralPath (Join-Path $Root 'layer-checked') -Value yes\n"
            "    if ($env:FOCUSED_LAYER_FAIL) { throw 'fixture layer violation' }\n"
            '}\n', encoding='utf-8')
        (tools / 'build/windows.ps1').write_text(
            "$gated=Test-Path -LiteralPath (Join-Path $PSScriptRoot '../../layer-checked'); "
            "Set-Content -LiteralPath (Join-Path $PSScriptRoot '../../build-started') -Value \"gated=$gated\"; "
            "throw 'fixture reached native build'\n", encoding='utf-8')

    def run_entry(self, *extra, env=None):
        return subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-File',
                               str(self.root / 'tools/check-focused-runtime.ps1'),
                               '-Entry', 'tests/focused/fixture.c3', '-Fast', *extra],
                              capture_output=True, text=True, env=env)

    def test_live_run_gates_before_build(self):
        result = self.run_entry()
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('fixture reached native build', result.stderr)
        self.assertEqual((self.root / 'build-started').read_text().strip(), 'gated=True')

    def test_layer_violation_stops_before_build(self):
        result = self.run_entry(env=dict(os.environ, FOCUSED_LAYER_FAIL='yes'))
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('fixture layer violation', result.stderr)
        self.assertFalse((self.root / 'build-started').exists())

    def test_frozen_wave_skips_live_layer_scan(self):
        result = self.run_entry('-Wave', 'build/verification-waves/fixture/manifest.json')
        self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('fixture reached native build', result.stderr)
        self.assertFalse((self.root / 'layer-checked').exists())


if __name__ == '__main__':
    unittest.main()
