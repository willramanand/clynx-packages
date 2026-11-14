"""Packaging refusal checks use isolated files and never execute fixture binaries."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
PWSH = shutil.which('pwsh')
# A hung pwsh child must fail the test, not stall the suite (seen 2026-11-13: 9 h stuck run).
TIMEOUT = 120


@unittest.skipUnless(PWSH, 'PowerShell 7 required')
class PackagePrototype(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(prefix='gpui-package-')
        self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name)
        (self.root / 'tools/lib').mkdir(parents=True)
        shutil.copyfile(ROOT / 'tools/package-prototype.ps1', self.root / 'tools/package-prototype.ps1')
        shutil.copyfile(ROOT / 'tools/lib/verification-wave.ps1', self.root / 'tools/lib/verification-wave.ps1')
        self.wave = self.root / 'build/verification-waves/fixture'
        self.output = self.wave / 'results/windows-prototype/checked'
        self.output.mkdir(parents=True)
        self.files = []
        for path, value in [('config/targets.json', b'{}'), ('src/main.c3', b'module fixture;')]:
            snapshot = self.wave / 'inputs' / path
            snapshot.parent.mkdir(parents=True, exist_ok=True)
            snapshot.write_bytes(value)
            self.files.append(dict(path=path, snapshot='inputs/' + path, sha256=hashlib.sha256(value).hexdigest()))
        self.manifest = dict(schema=1, name='fixture', original_git_head='a' * 40, layer_check='passed',
                             config_path='config/targets.json', runtime={}, portable={},
                             auxiliary_c3=[], native_inputs=[], files=self.files)
        result = subprocess.run([PWSH, '-NoProfile', '-Command',
                                 '. ./tools/lib/verification-wave.ps1; Get-VerificationMembershipHash @{} @{} @() @()'],
                                cwd=self.root, text=True, capture_output=True, check=True, timeout=TIMEOUT)
        self.manifest['membership_sha256'] = result.stdout.strip()
        (self.wave / 'manifest.json').write_text(json.dumps(self.manifest))
        exe = b'not executable: refusal fixtures must not launch'
        (self.output / 'gpui-c3-prototype.exe').write_bytes(exe)
        self.build = dict(sources=[self.files[1]], binary_sha256=hashlib.sha256(exe).hexdigest(),
                          optimization='-O1', safety='--safe=yes', kit_sources=False)
        self.write_build()

    def write_build(self):
        (self.output / 'build-inputs.json').write_text(json.dumps(self.build))

    def run_package(self, *args, name='candidate'):
        result = subprocess.run([PWSH, '-NoProfile', '-File', './tools/package-prototype.ps1',
                                 '-Wave', 'build/verification-waves/fixture/manifest.json',
                                 '-Name', name, *args], cwd=self.root, text=True, capture_output=True,
                                timeout=TIMEOUT)
        self.assertNotEqual(result.returncode, 0)
        self.assertFalse((self.root / 'build/packages').exists())
        return result.stdout + result.stderr

    def test_redistribution_blocked_without_internal_flag(self):
        self.assertIn('incomplete pinned wgpu', self.run_package())

    def test_modified_binary_rejected_before_staging(self):
        (self.output / 'gpui-c3-prototype.exe').write_bytes(b'changed')
        self.assertIn('binary hash does not match', self.run_package('-InternalTestOnly'))

    def test_build_must_match_frozen_source(self):
        self.build['sources'][0]['sha256'] = '0' * 64
        self.write_build()
        self.assertIn('does not match frozen wave', self.run_package('-InternalTestOnly'))

    def test_unchecked_or_debug_build_rejected(self):
        self.build['safety'] = '--safe=no'
        self.write_build()
        self.assertIn('optimized checked', self.run_package('-InternalTestOnly'))

    def test_profile_build_rejected(self):
        # -Profile builds carry STDX_PROFILE timing and must never become a package candidate.
        self.build['profile'] = True
        self.write_build()
        self.assertIn('optimized checked', self.run_package('-InternalTestOnly'))

    def test_duplicate_source_records_rejected(self):
        self.build['sources'].append(dict(self.build['sources'][0]))
        self.write_build()
        self.assertIn('Duplicate build source', self.run_package('-InternalTestOnly'))

    def test_existing_package_is_preserved(self):
        for dll in ['wgpu_native', 'gpui_c3_layout', 'gpui_c3_path', 'gpui_c3_svg',
                    'gpui_c3_text', 'gpui_c3_image', 'gpui_c3_accessibility']:
            (self.output / (dll + '.dll')).write_bytes(b'not loaded')
        sentinel = self.root / 'build/packages/candidate/keep.txt'
        sentinel.parent.mkdir(parents=True)
        sentinel.write_text('preserved')
        result = subprocess.run([PWSH, '-NoProfile', '-File', './tools/package-prototype.ps1',
                                 '-Wave', 'build/verification-waves/fixture/manifest.json',
                                 '-Name', 'candidate', '-InternalTestOnly'],
                                cwd=self.root, text=True, capture_output=True)
        self.assertNotEqual(result.returncode, 0)
        self.assertIn('already exists', result.stdout + result.stderr)
        self.assertEqual(sentinel.read_text(), 'preserved')
        self.assertFalse((self.root / 'build/packages/candidate.zip').exists())

    def test_output_traversal_rejected(self):
        self.assertIn('safe simple name', self.run_package('-InternalTestOnly', name='../escape'))


if __name__ == '__main__':
    unittest.main()
