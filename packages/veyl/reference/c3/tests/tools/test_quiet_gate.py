"""Quiet-by-default gate scripts (tools/lib/quiet-gate.ps1): summary on success, failure detail kept, same exit/throw."""
import os
import shutil
import subprocess
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
POWERSHELL = shutil.which('pwsh')

FIXTURE = '''# fixture gate
[CmdletBinding()]
param([switch]$Fail, [string]$Label = 'none', [int]$Lines = 30, [int]$ExitCode = 0)
. "$PSScriptRoot/lib/quiet-gate.ps1"
if (Invoke-QuietGate $PSCommandPath $MyInvocation.PSCommandPath $PSBoundParameters) { return }
$VerbosePreference = 'SilentlyContinue'
1..$Lines | ForEach-Object { Write-Host "noise line $_" }
cmd /c "echo native stdout & echo native stderr 1>&2"
Write-Host "label=$Label"
[Console]::Out.WriteLine("$([char]27)[31;1mcolored$([char]27)[0m")
if ($ExitCode) { exit $ExitCode }
if ($Fail) { throw 'fixture gate exploded' }
Write-Host 'fixture gate passed'
'''

CALLER = '''. "$PSScriptRoot/lib/quiet-gate.ps1"
& "$PSScriptRoot/gate.ps1" -Lines 5
'''


@unittest.skipUnless(POWERSHELL, 'PowerShell 7 required')
class QuietGate(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='ptah-quiet-gate-')
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)
        (self.root / 'tools/lib').mkdir(parents=True)
        shutil.copy(ROOT / 'tools/lib/quiet-gate.ps1', self.root / 'tools/lib/quiet-gate.ps1')
        (self.root / 'tools/gate.ps1').write_text(FIXTURE, encoding='utf-8')
        (self.root / 'tools/outer.ps1').write_text(CALLER, encoding='utf-8')
        self.env = {k: v for k, v in os.environ.items() if not k.startswith('PTAH_GATE_')}

    def run_ps(self, *arguments, env=None):
        return subprocess.run([POWERSHELL, '-NoProfile', '-NonInteractive', *arguments], capture_output=True, text=True,
                              env=env or self.env, cwd=self.root)

    def gate(self, *arguments, env=None):
        return self.run_ps('-File', str(self.root / 'tools/gate.ps1'), *arguments, env=env)

    def test_success_prints_one_summary_line_with_last_output_line(self):
        result = self.gate('-Label', 'x y')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        lines = result.stdout.strip().splitlines()
        self.assertEqual(len(lines), 1, result.stdout)
        self.assertTrue(lines[0].startswith('PASS gate '), lines[0])
        self.assertIn('fixture gate passed', lines[0])
        self.assertIn('build/gate-logs/gate.log', lines[0])
        self.assertNotIn('noise line', result.stdout)

    def test_log_keeps_the_full_output_including_native_streams(self):
        self.gate('-Lines', '40')
        log = (self.root / 'build/gate-logs/gate.log').read_text()
        for needle in ('noise line 1', 'noise line 40', 'native stdout', 'native stderr', 'fixture gate passed'):
            self.assertIn(needle, log)

    def test_parameters_reach_the_gate(self):
        self.gate('-Label', 'two words')
        self.assertIn('label=two words', (self.root / 'build/gate-logs/gate.log').read_text())

    def test_failure_keeps_tail_and_exits_nonzero(self):
        result = self.gate('-Fail', '-Lines', '200')
        self.assertNotEqual(result.returncode, 0, result.stdout)
        self.assertIn('FAIL gate', result.stdout + result.stderr)
        self.assertIn('fixture gate exploded', result.stderr)  # same terminating error text a raw run reports
        self.assertIn('noise line 200', result.stdout)
        self.assertIn('earlier lines hidden', result.stdout)
        self.assertNotIn('noise line 2\n', result.stdout)  # bounded tail, not the whole 200 lines
        self.assertIn('noise line 1', (self.root / 'build/gate-logs/gate.log').read_text())

    def test_exit_code_of_the_gate_is_forwarded_under_pwsh_file(self):
        quiet = self.gate('-ExitCode', '4')
        raw = self.gate('-ExitCode', '4', env={**self.env, 'PTAH_GATE_VERBOSE': '1'})
        self.assertEqual(raw.returncode, 4)
        self.assertEqual(quiet.returncode, 4, quiet.stdout + quiet.stderr)
        self.assertIn('FAIL gate (exit 4', quiet.stdout)

    def test_ansi_colour_codes_are_stripped_from_the_log_and_the_failure_output(self):
        result = self.gate('-Fail')
        log = (self.root / 'build/gate-logs/gate.log').read_text()
        self.assertIn('colored', log)
        self.assertNotIn(chr(27), log)
        self.assertNotIn(chr(27) + '[31;1mcolored', result.stdout)
        self.assertIn('colored', result.stdout)

    def test_verbose_runs_raw_with_full_output(self):
        result = self.gate('-Verbose', '-Lines', '12')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('noise line 12', result.stdout)
        self.assertNotIn('PASS gate', result.stdout)
        self.assertFalse((self.root / 'build/gate-logs/gate.log').exists())

    def test_env_switch_runs_raw(self):
        result = self.gate('-Lines', '3', env={**self.env, 'PTAH_GATE_VERBOSE': '1'})
        self.assertIn('noise line 3', result.stdout)
        self.assertNotIn('PASS gate', result.stdout)

    def test_nested_call_runs_raw_so_the_outer_gate_summarises(self):
        result = self.run_ps('-File', str(self.root / 'tools/outer.ps1'))
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('noise line 5', result.stdout)
        self.assertNotIn('PASS gate', result.stdout)

    def test_in_process_call_still_throws_on_failure(self):
        script = (f"try {{ & '{(self.root / 'tools/gate.ps1').as_posix()}' -Fail -Lines 3 }} catch {{ \"caught: $($_.Exception.Message)\" }}; "
                  "'location=' + (Get-Location).Path")
        result = self.run_ps('-Command', script)
        self.assertIn('caught: FAIL gate', result.stdout)
        self.assertIn('fixture gate exploded', result.stdout)
        self.assertIn('location=' + str(self.root), result.stdout)


if __name__ == '__main__':
    unittest.main()
