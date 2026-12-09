"""Enforce portable/backend boundaries and fail unsupported targets explicitly."""
import json
from pathlib import Path
import re
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
CONFIG = json.loads((ROOT/'config/targets.json').read_text())


class Architecture(unittest.TestCase):
    def test_v32_portable_modules_do_not_import_native_abi(self):
        paths = [p for group in ['core', 'assets', 'input', 'ui', 'kit', 'text', 'platform/services'] for p in (ROOT/'src'/group).rglob('*.c3')]
        paths.extend((ROOT/'src/render').glob('*.c3'))
        for path in paths:
            for imports in re.findall(r'\bimport\s+(.*?);', path.read_text(encoding='utf-8'), re.S):
                for imported in imports.split(','):
                    # Match module roots; ui::windows is portable window state.
                    self.assertNotRegex(imported.strip(), r'^(?:(?:platform::)?(?:windows|macos|linux)(?:::|\s|$)|wgpu::raw\b|platform::raw\b|text::native\b|layout::taffy::raw\b|render::(?:path|svg)::raw\b)', str(path))

    def test_v33_source_groups_exclude_other_backends_and_entrypoints(self):
        common = []
        for group in CONFIG['commonDirectories']:
            common += list((ROOT/group).rglob('*.c3'))
        common += [ROOT/name for name in CONFIG['commonFiles']]
        for target, backend in CONFIG['targets'].items():
            if not backend['implemented']:
                continue
            selected = common + [p for group in backend['sourceDirectories'] for p in (ROOT/group).rglob('*.c3')]
            self.assertEqual(len(selected), len(set(selected)))
            self.assertTrue(all('/tests/' not in p.as_posix() and '/examples/' not in p.as_posix() for p in selected))
            self.assertTrue(all('/macos/' not in p.as_posix() and '/linux/' not in p.as_posix() for p in selected))
            self.assertEqual(sum('fn OperatingSystem current()' in p.read_text(encoding='utf-8') for p in selected), 1, target)
            self.assertTrue((ROOT/backend['builder']).is_file())

    def test_v33_unsupported_target_fails_before_toolchain(self):
        shell = shutil.which('pwsh')
        if not shell:
            self.skipTest('PowerShell 7 unavailable')
        for target in ['macos-arm64', 'linux-x64', 'nonexistent']:
            result = subprocess.run([shell, '-NoProfile', '-File', str(ROOT/'tools/build.ps1'), '-Target', target], capture_output=True, text=True)
            self.assertNotEqual(result.returncode, 0)
            self.assertIn('not implemented' if target != 'nonexistent' else 'Unknown target', result.stdout + result.stderr)
            self.assertNotIn('window.c', result.stdout)

    def test_shared_checks_do_not_import_os_modules(self):
        for path in (ROOT/'tests/unit').glob('*.c3'):
            for imports in re.findall(r'\bimport\s+(.*?);', path.read_text(encoding='utf-8'), re.S):
                self.assertNotRegex(imports, r'platform::(?:windows|macos|linux)', str(path))
