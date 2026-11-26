"""Strict floating-point codegen guard: passes on the pinned lines, fails on relaxed/fast IR."""
import os
from pathlib import Path
import shutil
import subprocess
import unittest

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')
COMPILER = ROOT / '.local/toolchain/c3/c3c.exe'


@unittest.skipUnless(POWERSHELL and COMPILER.exists(), 'PowerShell 7 and pinned c3c required')
class FpMathGuard(unittest.TestCase):
    def guard(self, options=None):
        command = "& $env:FP_GUARD" + ('' if options is None else ' -Options ' + ','.join(f"'{o}'" for o in options))
        return subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-Command', command],
                              env={**os.environ, 'FP_GUARD': str(ROOT / 'tools/check-fp-math.ps1')},
                              capture_output=True, text=True, cwd=ROOT)

    def test_project_lines_are_strict(self):
        result = self.guard()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn('fp-math guard passed', result.stdout)

    def test_relaxed_and_fast_options_fail(self):
        for options in (['-O2', '--fp-math=relaxed', '--x86cpu=native'], ['-O5']):
            with self.subTest(options=options):
                result = self.guard(options)
                self.assertNotEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn('relaxed/fast IR', result.stdout + result.stderr)


if __name__ == '__main__':
    unittest.main()
