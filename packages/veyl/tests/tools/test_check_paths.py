"""Live (non-wave) check-script compile arguments and native builder pipelines."""
import json
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')


def compile_scripts():
    for script in sorted((ROOT / 'tools').glob('check-*.ps1')):
        text = script.read_text(encoding='utf-8')
        if re.search(r'compile @sources', text) and 'Get-ProjectSources' in text:
            yield script, text


class CheckScriptPaths(unittest.TestCase):
    def test_live_project_sources_are_root_relative(self):
        # Absolute project source lists exceed Windows' 32K command-line limit.
        scripts = list(compile_scripts())
        self.assertGreaterEqual(len(scripts), 10)
        for script, text in scripts:
            with self.subTest(script=script.name):
                for line in text.splitlines():
                    if 'Get-ProjectSources' not in line or line.lstrip().startswith(('.', '#')):
                        continue
                    self.assertRegex(line, r'GetRelativePath|Get-VerificationRelativePath|Substring',
                                     'live project sources must be passed root-relative')
                self.assertRegex(text, r'Push-Location -LiteralPath (\$root|\$compileRoot|\$inputRoot)',
                                 'relative sources need the compile to run from the root')

    def test_native_builder_tools_never_leak_into_return_pipeline(self):
        # A builder function returns its link hashtable; any unpiped native tool
        # output joins that return value and corrupts compiler arguments.
        for builder in sorted((ROOT / 'tools/build').glob('*.ps1')):
            for number, line in enumerate(builder.read_text(encoding='utf-8').splitlines(), 1):
                if line.lstrip().startswith('& '):
                    with self.subTest(builder=builder.name, line=number):
                        self.assertRegex(line, r'\|\s*Out-(Host|Null)\s*$')


@unittest.skipUnless(POWERSHELL, 'PowerShell 7 required')
class CheckRuntimeLivePaths(unittest.TestCase):
    def test_live_runtime_compile_is_relative_from_root_and_restores_location(self):
        with tempfile.TemporaryDirectory(prefix='gpui-check-runtime-') as temporary:
            root = Path(temporary) / 'project with spaces'
            for directory in ('tools/lib', 'config', 'src', 'tests/unit'):
                (root / directory).mkdir(parents=True, exist_ok=True)
            for file in ('tools/check-runtime.ps1', 'tools/lib/project.ps1', 'tools/lib/verification-wave.ps1'):
                shutil.copy(ROOT / file, root / file)
            for file in ('src/main.c3', 'tests/unit/check.c3', 'tests/main.c3'):
                (root / file).touch()
            config = dict(commonDirectories=['src'], commonFiles=[], testDirectories=['tests/unit'],
                          example='src/main.c3', testEntry='tests/main.c3', targets={'fake': dict(
                              implemented=True, builder='tools/native.ps1', compiler='tools/compiler.ps1',
                              buildFunction='Build-Fake', sourceDirectories=[], testDirectories=[])})
            (root / 'config/targets.json').write_text(json.dumps(config))
            (root / 'tools/native.ps1').write_text('''function Build-Fake($root) {
return @{Link=@((Join-Path $root 'native.lib')); CompilerOptions=@('--wincrt=dynamic'); Verification=@(); RuntimeFiles=@()}
}
''')
            (root / 'tools/compiler.ps1').write_text('''[ordered]@{location=(Get-Location).Path; arguments=@($args)} | ConvertTo-Json -Compress | Add-Content -LiteralPath (Join-Path $PSScriptRoot '../calls.jsonl')
$global:LASTEXITCODE=1
''')
            script = '''$before=(Get-Location).Path
try { & $env:CHECK_RUNTIME_SCRIPT -Target fake } catch { $failure=$_.Exception.Message }
[ordered]@{before=$before; after=(Get-Location).Path; failure=$failure} | ConvertTo-Json -Compress
'''
            result = subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', '-Command', script],
                                    env=dict(os.environ, CHECK_RUNTIME_SCRIPT=str(root / 'tools/check-runtime.ps1')),
                                    capture_output=True, text=True, cwd=temporary)
            self.assertEqual(result.returncode, 0, result.stderr)
            state = json.loads(result.stdout.strip().splitlines()[-1])
            self.assertEqual(state['before'], state['after'])
            self.assertIn('Headless runtime compilation failed', state['failure'])
            invocations = [json.loads(line) for line in (root / 'calls.jsonl').read_text().splitlines()]
            self.assertEqual(len(invocations), 1)
            self.assertEqual(Path(invocations[0]['location']), root)
            # Inline @(...) arrays reach a .ps1 fake nested; a native compiler sees them flattened.
            args = [str(arg).replace('\\', '/') for value in invocations[0]['arguments']
                    for arg in (value if isinstance(value, list) else [value])]
            inputs = [arg for arg in args if arg.endswith('.c3')]
            self.assertIn('src/main.c3', inputs)
            self.assertIn('tests/unit/check.c3', inputs)
            self.assertTrue(all(not Path(arg).is_absolute() for arg in inputs), inputs)
            self.assertIn(str(root / 'native.lib').replace('\\', '/'), args)


if __name__ == '__main__':
    unittest.main()
