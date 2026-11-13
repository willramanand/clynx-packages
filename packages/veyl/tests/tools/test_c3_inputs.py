"""Directory-collapsed c3c inputs: exact file-set preservation and the c3c expansion model."""
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')
COMPILER = ROOT / '.local/toolchain/c3/c3c.exe'
HELPER = ROOT / 'tools/lib/project.ps1'

# Files c3c must pick up from a directory argument, and files it must skip.
VISIBLE = ('d/a.c3', 'd/b.c3t', 'd/.hidden_file.c3', 'd/sub/c.c3', 'd/lib.c3l/e.c3', 'd/_under/f.c3')
INVISIBLE = ('d/g.C3', 'd/h.c', 'd/i.h', 'd/j.txt', 'd/k.c3x', 'd/.dot/l.c3')


@unittest.skipUnless(POWERSHELL, 'PowerShell 7 required')
class C3InputArguments(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='gpui-c3-inputs-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name) / 'root with spaces'
        for path in VISIBLE + INVISIBLE + ('d/m.c3i', 'p/x.c3', 'p/y.c3', 'p/q/z.c3', 'top.c3'):
            (self.root / path).parent.mkdir(parents=True, exist_ok=True)
            (self.root / path).write_text('', encoding='utf-8')

    def collapse(self, paths, expand=False):
        command = ("$ErrorActionPreference='Stop'; . $env:C3_HELPER; Set-Location -LiteralPath $env:C3_ROOT; "
                   "$paths=@($env:C3_PATHS | ConvertFrom-Json); $arguments=@(Get-C3InputArguments $paths); "
                   "[ordered]@{arguments=$arguments; files=@(Expand-C3InputArguments $arguments | Sort-Object)} "
                   "| ConvertTo-Json -Compress")
        result = subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-Command', command],
                                env=dict(os.environ, C3_HELPER=str(HELPER), C3_ROOT=str(self.root),
                                         C3_PATHS=json.dumps(list(paths))),
                                capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        observed = json.loads(result.stdout)
        return [observed['arguments']] if isinstance(observed['arguments'], str) else observed['arguments']

    def test_complete_directory_collapses(self):
        paths = list(VISIBLE) + ['d/m.c3i', 'p/x.c3', 'top.c3']
        self.assertEqual(self.collapse(paths), ['d', 'p/x.c3', 'top.c3'])

    def test_partial_directory_keeps_explicit_files(self):
        # p/y.c3 missing from the request: p must not collapse; p/q may.
        self.assertEqual(self.collapse(['p/x.c3', 'p/q/z.c3']), ['p/q', 'p/x.c3'])

    def test_skipped_files_stay_explicit_beside_collapsed_directory(self):
        # c3c skips '.dot/' and non-.c3 suffixes inside a directory argument.
        paths = list(VISIBLE) + ['d/m.c3i', 'd/.dot/l.c3', 'd/g.C3']
        self.assertEqual(self.collapse(paths), ['d', 'd/.dot/l.c3', 'd/g.C3'])

    def test_missing_and_absolute_inputs_pass_through(self):
        outside = Path(tempfile.gettempdir()) / 'gpui-c3-outside-missing.c3'
        arguments = self.collapse(['p/x.c3', 'p/y.c3', 'p/q/z.c3', 'p/missing.c3', str(outside)])
        self.assertEqual(arguments, ['p', str(outside).replace('\\', '/'), 'p/missing.c3'])

    def test_duplicates_collapse_once(self):
        self.assertEqual(self.collapse(['p/q/z.c3', 'p/q/z.c3', './p/q/z.c3']), ['p/q'])

    @unittest.skipUnless(COMPILER.exists(), 'pinned c3c toolchain required')
    def test_expansion_model_matches_c3c(self):
        # Re-validates the helper's model of c3c directory expansion on the
        # pinned toolchain: each file is its own module; emitted IR names the
        # modules c3c actually compiled from the directory argument.
        modules = {}
        for index, path in enumerate(VISIBLE + INVISIBLE, 1):
            modules[f'probe{index}'] = path
            (self.root / path).write_text(f'module probe{index}; fn int f{index}() @export("f{index}") => {index};\n',
                                          encoding='utf-8')
        (self.root / 'd/m.c3i').write_text('module ifaceprobe; fn int g();\n', encoding='utf-8')
        out = self.root.parent / 'll'
        result = subprocess.run([str(COMPILER), 'compile-only', 'd', '--no-obj', '--emit-llvm', '--llvm-out', str(out)],
                                cwd=self.root, capture_output=True, text=True)
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        compiled = sorted(modules[p.stem] for p in out.glob('probe*.ll'))
        command = ("$ErrorActionPreference='Stop'; . $env:C3_HELPER; Set-Location -LiteralPath $env:C3_ROOT; "
                   "@(Expand-C3InputArguments @('d') | Where-Object { !$_.EndsWith('.c3i') } | Sort-Object) | ConvertTo-Json -Compress")
        expanded = subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-Command', command],
                                  env=dict(os.environ, C3_HELPER=str(HELPER), C3_ROOT=str(self.root)),
                                  capture_output=True, text=True)
        self.assertEqual(expanded.returncode, 0, expanded.stderr)
        self.assertEqual(sorted(json.loads(expanded.stdout)), compiled)
        self.assertEqual(compiled, sorted(VISIBLE))


if __name__ == '__main__':
    unittest.main()
