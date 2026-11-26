"""Exercise cleanup against disposable workspaces, never the real build tree."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
PWSH = shutil.which('pwsh')


@unittest.skipUnless(PWSH, 'PowerShell 7 is required')
class Clean(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='gpui-clean-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root/'tools').mkdir()
        shutil.copy2(ROOT/'tools/clean.ps1', self.root/'tools/clean.ps1')

    def file(self, name):
        path = self.root/name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text('preserve fixture', encoding='utf-8')
        return path

    def run_clean(self, *arguments):
        return subprocess.run([PWSH, '-NoProfile', '-NonInteractive', '-File',
                               str(self.root/'tools/clean.ps1'), *arguments],
                              capture_output=True, text=True)

    def test_keeps_current_waves_caches_and_unknown_folders(self):
        preserved = [self.file(name) for name in ['.local/pinned.bin', 'src/code.c3',
            'build/layout-native/cache.bin', 'build/windows-prototype/app.exe',
            'build/design-reference-review/source.txt', 'build/custom-data/input.txt',
            'build/t2-notes/notes.txt', 'build/customer-pixels-backup/backup.txt']]
        stale = self.file('build/focused-old/probe.exe')
        for index in range(3):
            path = self.file(f'build/verification-waves/wave{index}/manifest.json')
            os.utime(path.parent, (1000+index, 1000+index))
        result = self.run_clean()
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
        self.assertFalse(stale.exists())
        self.assertFalse((self.root/'build/verification-waves/wave0').exists())
        self.assertTrue((self.root/'build/verification-waves/wave1/manifest.json').is_file())
        self.assertTrue((self.root/'build/verification-waves/wave2/manifest.json').is_file())
        self.assertTrue(all(path.is_file() for path in preserved))

    def test_whatif_and_waves_only_preserve_builds(self):
        stale = self.file('build/focused-old/probe.exe')
        for arguments in [('-WhatIf',), ('-WavesOnly',), ('-Before', '2000-01-01')]:
            result = self.run_clean(*arguments)
            self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
            self.assertTrue(stale.is_file())

    def test_named_wave_preserves_an_older_active_build(self):
        for index in range(4):
            path = self.file(f'build/verification-waves/wave{index}/app.exe')
            os.utime(path.parent, (1000+index, 1000+index))
        result = self.run_clean('-WavesOnly', '-PreserveWaves', 'wave0')
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
        self.assertTrue((self.root/'build/verification-waves/wave0/app.exe').is_file())
        self.assertFalse((self.root/'build/verification-waves/wave1').exists())
        self.assertTrue((self.root/'build/verification-waves/wave2/app.exe').is_file())
        self.assertTrue((self.root/'build/verification-waves/wave3/app.exe').is_file())

    def test_named_wave_rejects_paths_before_deleting(self):
        stale = self.file('build/focused-old/probe.exe')
        result = self.run_clean('-PreserveWaves', '../src')
        self.assertNotEqual(result.returncode, 0)
        self.assertTrue(stale.is_file())

    def test_legacy_artifacts_require_opt_in_and_preserve_sources_and_pins(self):
        self.file('build/custom-data/keep.txt')
        preserved = [self.file(name) for name in ['.local/toolchain/c3/c3c.exe',
            '.local/wgpu/wgpu_native.dll', '.local/t201-draft/upstream-platform.rs',
            '.local/t201-draft/check.ps1', '.local/t201-draft/result.log',
            '.local/t201-draft/inputs/probe.c3', '.local/customer-app/app.exe']]
        artifact = self.file('.local/t201-draft/output/probe.exe')
        nested = self.file('.local/t201-draft/target/release/deps/kernel.rlib')
        for arguments in [(), ('-LegacyOutputs', '-WhatIf'), ('-LegacyOutputs', '-WavesOnly'),
                          ('-LegacyOutputs', '-Before', '2000-01-01')]:
            result = self.run_clean(*arguments)
            self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
            self.assertTrue(artifact.is_file())
            self.assertTrue(nested.is_file())
        result = self.run_clean('-LegacyOutputs')
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
        self.assertFalse(artifact.exists())
        self.assertFalse(nested.exists())
        self.assertTrue(all(path.is_file() for path in preserved))

    @unittest.skipUnless(os.name == 'nt', 'Windows junction behavior')
    def test_refuses_junction_to_source(self):
        source = self.file('src/precious.txt')
        (self.root/'build').mkdir()
        result = subprocess.run([PWSH, '-NoProfile', '-NonInteractive', '-Command',
            "New-Item -ItemType Junction -Path $env:CLEAN_LINK -Target $env:CLEAN_SOURCE | Out-Null"],
            env=dict(os.environ, CLEAN_LINK=str(self.root/'build/focused-link'),
                     CLEAN_SOURCE=str(source.parent)), capture_output=True, text=True)
        if result.returncode and 'Access is denied' in result.stderr:
            self.skipTest('Environment does not permit creating junction fixtures')
        self.assertEqual(result.returncode, 0, result.stdout+result.stderr)
        result = self.run_clean()
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('redirected directory', result.stderr)
        self.assertTrue(source.is_file())


if __name__ == '__main__':
    unittest.main()
