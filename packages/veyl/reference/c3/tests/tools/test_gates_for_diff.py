"""tools/gates-for-diff.py: changed paths -> ordered, deduped gate list; --run summary + exit code."""
import importlib.util
import os
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / 'tools/gates-for-diff.py'
SPEC = importlib.util.spec_from_file_location('gates_for_diff', SCRIPT)
GFD = importlib.util.module_from_spec(SPEC)
sys.modules['gates_for_diff'] = GFD
SPEC.loader.exec_module(GFD)


def keys(*paths):
    return [gate.key for gate in GFD.gates_for_paths(paths)]


class Mapping(unittest.TestCase):
    def test_diff_check_is_always_first_even_with_no_paths(self):
        self.assertEqual(keys(), ['diff-check'])
        self.assertEqual(keys('README.txt')[0], 'diff-check')

    def test_framework_paths_run_the_four_framework_gates(self):
        self.assertEqual(keys('framework/compiler/x.c3'),
                         ['diff-check', 'check-layers', 'gen-fw-vocab', 'check-framework-bundle', 'check-framework'])

    def test_engine_paths_run_check_ps1(self):
        for path in ('src/render/a.c3', 'native/layout/src/lib.rs', 'tests/renderer/a.c3', 'third_party/svg/x'):
            self.assertEqual(keys(path), ['diff-check', 'check'], path)

    def test_plain_config_and_tools_run_unittest_and_layers(self):
        for path in ('config/engine-public-modules.json', 'tools/audit-public-api.py', 'tools/lib/python.ps1', 'tools/with-gate-lock.ps1'):
            self.assertEqual(keys(path), ['diff-check', 'check-layers', 'unittest'], path)

    def test_targets_json_runs_check_ps1_and_the_framework_gates(self):
        self.assertEqual(keys('config/targets.json'), ['diff-check', 'check-layers', 'gen-fw-vocab', 'check-framework-bundle',
                                                       'check-framework', 'unittest', 'check'])

    def test_build_scripts_and_engine_libs_also_run_check_ps1(self):
        for path in ('tools/build/layout.ps1', 'tools/build.ps1', 'tools/build-project.ps1', 'tools/build-prototype.ps1',
                     'tools/lib/cargo-shared.ps1', 'tools/lib/project.ps1', 'tools/lib/verification-wave.ps1', 'tools/check.ps1'):
            self.assertEqual(keys(path), ['diff-check', 'check-layers', 'unittest', 'check'], path)

    def test_framework_tools_run_the_framework_gates(self):
        for path in ('tools/check-framework.ps1', 'tools/check-framework-bundle.ps1', 'tools/gen-fw-vocab.py'):
            self.assertEqual(keys(path), ['diff-check', 'check-layers', 'gen-fw-vocab', 'check-framework-bundle', 'check-framework', 'unittest'], path)

    def test_wgpu_backend_changes_run_the_descriptor_heap_focused_check(self):
        for path in ('src/render/wgpu/descriptor_budget.c3', 'src/render/wgpu/device.c3', 'tests/focused/descriptor_heap.c3'):
            self.assertEqual(keys(path)[-2:], ['focused-descriptor-heap', 'check'], path)
        self.assertEqual(GFD.command_line(GFD.GATES['focused-descriptor-heap']),
                         "pwsh -NoProfile -File tools/with-gate-lock.ps1 -Run 'pwsh -NoProfile -File tools/check-focused-runtime.ps1 "
                         "-Entry tests/focused/descriptor_heap.c3 -Include tests/renderer/descriptor_heap.c3'")

    def test_descriptor_heap_check_is_offered_only_once_its_files_exist_in_the_tree(self):
        with tempfile.TemporaryDirectory(prefix='ptah-gfd-dh-') as temp:
            root = Path(temp)
            wanted = lambda: [g.key for g in GFD.gates_for_paths(['src/render/wgpu/a.c3'], None, root)]
            self.assertEqual(wanted(), ['diff-check', 'check'], 'not merged yet: leave it out, do not run a missing file')
            (root / 'tests/focused').mkdir(parents=True)
            (root / 'tests/renderer').mkdir(parents=True)
            (root / 'tests/focused/descriptor_heap.c3').write_text('x\n')
            self.assertEqual(wanted(), ['diff-check', 'check'], 'both files are required')
            (root / 'tests/renderer/descriptor_heap.c3').write_text('x\n')
            self.assertEqual(wanted(), ['diff-check', 'focused-descriptor-heap', 'check'])

    def test_cli_says_when_the_focused_check_is_left_out(self):
        with tempfile.TemporaryDirectory(prefix='ptah-gfd-cli-') as empty:
            result = Cli.cli(self, '--paths', 'src/render/wgpu/a.c3', root=empty)
        self.assertNotIn('descriptor_heap', result.stdout)
        self.assertIn('focused-descriptor-heap skipped', result.stderr)

    def test_cli_offers_the_focused_check_in_this_repo(self):
        result = Cli.cli(self, '--paths', 'src/render/wgpu/a.c3')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('-Entry tests/focused/descriptor_heap.c3', result.stdout)
        self.assertNotIn('skipped', result.stderr)

    def test_experiments_run_check_taffy(self):
        self.assertEqual(keys('experiments/taffy-bridge/src/lib.rs'), ['diff-check', 'check-taffy'])

    def test_a_path_no_rule_names_falls_back_to_check_ps1(self):
        for path in ('examples/counter/main.c3', '.gitattributes', '.gitignore', 'README.txt', 'something/new'):
            self.assertEqual(keys(path), ['diff-check', 'check'], path)
        self.assertEqual(GFD.fallback_paths(['.gitignore', 'src/a.c3', 'docs/a.md', 'examples/x']), ['.gitignore', 'examples/x'])

    def test_tests_tools_changes_run_the_unittest(self):
        self.assertEqual(keys('tests/tools/test_x.py'), ['diff-check', 'unittest'])

    def test_shader_paths_run_check_shaders(self):
        self.assertIn('check-shaders', keys('src/render/wgpu/shaders/fixture.slang'))
        self.assertIn('check-shaders', keys('tests/tools/shaders/generated/vs_main.spv'))
        self.assertIn('check-shaders', keys('tools/build-shaders.py'))
        self.assertNotIn('check-shaders', keys('src/render/wgpu/shaders/quad.wgsl'))  # wgsl is covered by check.ps1

    def test_docs_only_runs_roadmap_progress_and_diff_check(self):
        self.assertEqual(keys('docs/architecture/x.md', 'ROADMAP.md'), ['diff-check', 'roadmap-progress'])

    def test_docs_alongside_code_still_check_the_roadmap_header(self):
        self.assertEqual(keys('src/a.c3', 'ROADMAP.md'), ['diff-check', 'roadmap-progress', 'check'])

    def test_mixed_change_is_deduped_and_ordered_cheap_first(self):
        result = keys('framework/a.c3', 'framework/b.c3', 'tools/x.py', 'src/a.c3', 'tests/tools/shaders/f.slang', 'docs/a.md',
                      'experiments/t/x')
        self.assertEqual(result, ['diff-check', 'roadmap-progress', 'check-layers', 'gen-fw-vocab', 'check-framework-bundle',
                                  'check-framework', 'unittest', 'check-shaders', 'check-taffy', 'check'])
        self.assertEqual(len(result), len(set(result)))

    def test_path_spelling_is_normalized(self):
        self.assertEqual(keys('.\\framework\\compiler\\x.c3'), keys('framework/compiler/x.c3'))

    def test_heavy_gates_print_wrapped_in_the_lock_and_light_ones_do_not(self):
        lines = {g.key: GFD.command_line(g) for g in GFD.gates_for_paths(['src/a.c3', 'tools/x.py', 'framework/a.c3'])}
        self.assertEqual(lines['diff-check'], 'git diff --check')
        self.assertEqual(lines['check-framework'], 'pwsh -NoProfile -File tools/check-framework.ps1 -Fast')
        self.assertEqual(lines['check'], "pwsh -NoProfile -File tools/with-gate-lock.ps1 -Run 'pwsh -NoProfile -File tools/check.ps1'")
        self.assertEqual(lines['unittest'], "pwsh -NoProfile -File tools/with-gate-lock.ps1 -Run 'python -m unittest discover -s tests/tools'")
        self.assertEqual(lines['check-layers'], 'python -I tools/check-layers.py')


class Cli(unittest.TestCase):
    def cli(self, *arguments, root=ROOT):
        return subprocess.run([sys.executable, '-I', str(SCRIPT), '--root', str(root), *arguments], capture_output=True, text=True)

    def test_default_prints_the_commands_one_per_line(self):
        result = self.cli('--paths', 'framework/a.c3')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.splitlines(), [
            'git diff --check', 'python -I tools/check-layers.py', 'python -I tools/gen-fw-vocab.py --check',
            'pwsh -NoProfile -File tools/check-framework-bundle.ps1 -Fast', 'pwsh -NoProfile -File tools/check-framework.ps1 -Fast'])

    def test_unnamed_paths_fall_back_to_check_ps1_and_say_so(self):
        result = self.cli('--paths', 'examples/x')
        self.assertEqual(result.stdout.splitlines(), [
            'git diff --check', "pwsh -NoProfile -File tools/with-gate-lock.ps1 -Run 'pwsh -NoProfile -File tools/check.ps1'"])
        self.assertIn('no rule names 1 path', result.stderr)

    def make_topic_repo(self, temp):
        repo = Path(temp)
        git = lambda *a: subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@t', *a], cwd=repo, check=True, capture_output=True, text=True)
        git('init', '-q', '-b', 'master')
        (repo / 'docs').mkdir()
        (repo / 'docs/a.md').write_text('a\n')
        git('add', '.')
        git('commit', '-q', '-m', 'base')
        self.base = git('rev-parse', 'HEAD').stdout.strip()
        git('checkout', '-q', '-b', 'topic')
        (repo / 'src').mkdir()
        (repo / 'src/a.c3').write_text('x\n')
        git('add', '.')
        git('commit', '-q', '-m', 'engine')
        return repo

    def test_git_diff_mode_uses_the_merge_base_and_untracked_files(self):
        with tempfile.TemporaryDirectory(prefix='ptah-gfd-') as temp:
            repo = self.make_topic_repo(temp)
            (repo / 'config').mkdir()
            (repo / 'config/new.json').write_text('{}\n')  # untracked
            result = self.cli(root=repo)
            self.assertEqual(result.returncode, 0, result.stderr)
            lines = result.stdout.splitlines()
            self.assertEqual(lines[0], f'git diff --check {self.base}')
            self.assertTrue(any('check.ps1' in line for line in lines), lines)
            self.assertTrue(any('unittest' in line for line in lines), lines)
            self.assertFalse(any('roadmap-progress' in line for line in lines), 'docs/a.md is in the base, not the diff')


class Run(unittest.TestCase):
    """run_gates on a throwaway repo with only `git diff --check` selected: summary + exit code without the heavy gates."""

    def setUp(self):
        temporary = tempfile.TemporaryDirectory(prefix='ptah-gfd-run-')
        self.addCleanup(temporary.cleanup)
        self.repo = Path(temporary.name)
        self.git = lambda *a: subprocess.run(['git', '-c', 'user.name=t', '-c', 'user.email=t@t', *a], cwd=self.repo, check=True, capture_output=True, text=True)
        self.git('init', '-q', '-b', 'master')
        (self.repo / 'f.txt').write_text('a\n')
        self.git('add', '.')
        self.git('commit', '-q', '-m', 'base')

    def run_diff_check(self, merge_base=None):
        import io, contextlib
        buffer = io.StringIO()
        with contextlib.redirect_stdout(buffer):
            code = GFD.run_gates(GFD.gates_for_paths([], merge_base), self.repo)
        return code, buffer.getvalue()

    def test_green_run_prints_summary_and_exits_zero(self):
        code, output = self.run_diff_check()
        self.assertEqual(code, 0, output)
        self.assertIn('PASS diff-check', output)
        self.assertIn('PASS gates-for-diff: 1/1 gates green', output)

    def test_red_gate_prints_failure_tail_and_exits_nonzero(self):
        (self.repo / 'f.txt').write_text('a \n')  # trailing space -> git diff --check red
        code, output = self.run_diff_check()
        self.assertEqual(code, 1, output)
        self.assertIn('FAIL diff-check', output)
        self.assertIn('trailing whitespace', output)  # git's own message survives in the tail
        self.assertIn('FAIL gates-for-diff: 0/1 gates green', output)
        self.assertTrue((self.repo / 'build/gate-logs/gfd-diff-check.log').is_file())

    def test_committed_whitespace_error_is_caught_against_the_merge_base_only(self):
        base = self.git('rev-parse', 'HEAD').stdout.strip()
        self.git('checkout', '-q', '-b', 'topic')
        (self.repo / 'f.txt').write_text('a \n')
        self.git('commit', '-q', '-am', 'sloppy')  # committed, working tree clean
        self.assertEqual(self.run_diff_check()[0], 0, 'a bare `git diff --check` cannot see committed work')
        code, output = self.run_diff_check(merge_base=base)
        self.assertEqual(code, 1, output)
        self.assertIn('trailing whitespace', output)

    def test_summary_line_is_ascii_even_when_the_gate_prints_other_characters(self):
        with tempfile.TemporaryDirectory(prefix='ptah-gfd-ascii-') as temp:
            probe = Path(temp) / 'probe.py'
            probe.write_text("import sys\nsys.stdout.buffer.write('Engine 1/2 \\u00b7 Qual 0/3\\n'.encode('utf-8'))\n", encoding='utf-8')
            GFD.GATES['probe'] = GFD.Gate('probe', ('python', str(probe)))
            try:
                with tempfile.TemporaryDirectory(prefix='ptah-gfd-root-') as root:
                    import io, contextlib
                    buffer = io.StringIO()
                    with contextlib.redirect_stdout(buffer):
                        GFD.run_gates([GFD.GATES['probe']], Path(root))
                    self.assertTrue(buffer.getvalue().isascii(), buffer.getvalue())
                    self.assertIn('Qual 0/3', buffer.getvalue())
            finally:
                del GFD.GATES['probe']

    def test_run_sets_the_child_env_so_quiet_scripts_run_raw(self):
        # The env contract is exercised for real by running a gate that prints it.
        with tempfile.TemporaryDirectory(prefix='ptah-gfd-env-') as temp:
            probe = Path(temp) / 'probe.py'
            probe.write_text("import os,sys; print('child=' + os.environ.get('PTAH_GATE_CHILD','unset')); sys.exit(0)\n")
            GFD.GATES['probe'] = GFD.Gate('probe', ('python', str(probe)))
            try:
                with tempfile.TemporaryDirectory(prefix='ptah-gfd-root-') as root:
                    import io, contextlib
                    buffer = io.StringIO()
                    with contextlib.redirect_stdout(buffer):
                        code = GFD.run_gates([GFD.GATES['probe']], Path(root))
                    self.assertEqual(code, 0)
                    self.assertIn('child=1', buffer.getvalue())
            finally:
                del GFD.GATES['probe']


if __name__ == '__main__':
    unittest.main()
