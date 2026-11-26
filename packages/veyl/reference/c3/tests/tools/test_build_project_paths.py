"""Native build argument paths, without invoking native compilers."""
import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')


@unittest.skipUnless(POWERSHELL, 'PowerShell 7 required')
class BuildProjectPaths(unittest.TestCase):
    def test_relative_inputs_absolute_links_and_location_restoration(self):
        with tempfile.TemporaryDirectory(prefix='gpui-build-paths-') as temporary:
            root = Path(temporary) / 'project with spaces'
            for directory in ('tools/lib', 'config', 'src', 'tests', 'examples'):
                (root / directory).mkdir(parents=True, exist_ok=True)
            shutil.copy(ROOT / 'tools/build-project.ps1', root / 'tools/build-project.ps1')
            shutil.copy(ROOT / 'tools/lib/project.ps1', root / 'tools/lib/project.ps1')
            for file in ('src/main.c3', 'tests/check.c3', 'tests/main.c3', 'examples/main.c3'):
                (root / file).touch()
            config = dict(commonDirectories=['src'], commonFiles=[], testDirectories=['tests'],
                          example='examples/main.c3', testEntry='tests/main.c3', targets={'fake': dict(
                              implemented=True, builder='tools/native.ps1', compiler='tools/compiler.ps1',
                              buildFunction='Build-Fake', sourceDirectories=[], testDirectories=[])})
            (root / 'config/targets.json').write_text(json.dumps(config))
            (root / 'tools/native.ps1').write_text('''function Build-Fake($root) {
return @{Link=@((Join-Path $root 'native.lib')); CompilerOptions=@('--wincrt=dynamic'); Verification=@((Join-Path $root 'verify.lib')); RuntimeFiles=@()}
}
''')
            (root / 'tools/compiler.ps1').write_text('''[ordered]@{location=(Get-Location).Path; arguments=@($args)} | ConvertTo-Json -Compress | Add-Content -LiteralPath (Join-Path $PSScriptRoot '../calls.jsonl')
if ($env:BUILD_PATH_FAIL -eq 'yes') { throw 'fake compiler failure' }
$global:LASTEXITCODE=0
''')
            script = '''$before=(Get-Location).Path
try { & $env:BUILD_PATH_SCRIPT -Target fake -Checks } catch { $failure=$_.Exception.Message }
[ordered]@{before=$before; after=(Get-Location).Path; failure=$failure} | ConvertTo-Json -Compress
'''
            import os
            for fail in ('no', 'yes'):
                with self.subTest(fail=fail):
                    calls = root / 'calls.jsonl'
                    calls.unlink(missing_ok=True)
                    result = subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-Command', script],
                        env=dict(os.environ, BUILD_PATH_SCRIPT=str(root / 'tools/build-project.ps1'), BUILD_PATH_FAIL=fail),
                        capture_output=True, text=True, cwd=temporary)
                    self.assertEqual(result.returncode, 0, result.stderr)
                    state = json.loads(result.stdout.strip().splitlines()[-1])
                    self.assertEqual(state['before'], state['after'])
                    self.assertEqual(bool(state['failure']), fail == 'yes')
                    invocations = [json.loads(line) for line in calls.read_text().splitlines()]
                    self.assertEqual(len(invocations), 1 if fail == 'yes' else 2)
                    for invocation in invocations:
                        self.assertEqual(Path(invocation['location']), root)
                        # Inline @(...) arrays reach a .ps1 fake nested; a native compiler sees them flattened.
                        args = [arg for value in invocation['arguments'] for arg in (value if isinstance(value, list) else [value])]
                        inputs = [arg for arg in args if arg.endswith('.c3') or (root / arg).is_dir()]
                        self.assertTrue(inputs)
                        self.assertTrue(all(not Path(arg).is_absolute() for arg in inputs))
                        # Complete directories collapse to one argument; c3c expands them.
                        self.assertIn('src', [arg.replace('\\', '/') for arg in inputs])
                        self.assertIn('-O1', args)
                        self.assertIn('--safe=yes', args)
                        self.assertIn('--wincrt=dynamic', args)
                        self.assertTrue(Path(args[args.index('-o') + 1]).is_absolute())
                        self.assertIn(str(root / 'native.lib'), args)
                    if fail == 'no':
                        self.assertIn(str(root / 'verify.lib'), invocations[1]['arguments'])
                        self.assertIn('tests/main.c3', invocations[1]['arguments'])


if __name__ == '__main__':
    unittest.main()
