import importlib.util
import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / 'tools/check-layers.py'
FIXTURES = ROOT / 'tests/tools/layers'

_spec = importlib.util.spec_from_file_location('check_layers', SCRIPT)
layers = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(layers)


def run(*args):
    return subprocess.run([sys.executable, '-I', str(SCRIPT), *args], capture_output=True, text=True, timeout=120)


def rule_ids(stdout):
    return {line.split(' ', 2)[1] for line in stdout.splitlines() if line.strip()}


class FixtureTests(unittest.TestCase):
    def test_ok_fixture_green(self):
        # Includes allowlisted `import ui::elements @norecurse`, nested comments, raw strings, char literals.
        result = run('--root', str(FIXTURES / 'ok'))
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(result.stdout, '')

    def test_each_rule_fixture_red_with_exactly_its_rule(self):
        for n in range(1, 10):
            with self.subTest(rule=f'R{n}'):
                result = run('--root', str(FIXTURES / f'r{n}'))
                self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
                self.assertEqual(rule_ids(result.stdout), {f'R{n}'}, result.stdout)
                for line in result.stdout.splitlines():
                    self.assertRegex(line, r'^[^ :]+:\d+ R\d [^ ].*$')

    def assert_reported(self, fixture, locations):
        out = layers.Checker(FIXTURES / fixture).run()
        got = {line.split(' ', 1)[0] for line in out}
        self.assertTrue(set(locations) <= got, f'missing {sorted(set(locations) - got)} in {out}')

    def test_r8_c3_host_module_and_paths(self):
        self.assert_reported('r8', ['bindings/c3/shim.c3:1', 'bindings/c3/shim.c3:2'])

    def test_r8_c_host_includes_resolved_against_engine_dirs(self):
        self.assert_reported('r8', ['apps/c/main.c:3', 'apps/c/main.c:4'])

    def test_r9_dot_glob_and_fixture_paths(self):
        self.assert_reported('r9', ['config/targets.json:12', 'config/targets.json:15', 'config/targets.json:18'])

    def test_r9_framework_targets_list_only_framework_paths(self):
        # frameworkTargets may name framework/ + tests/framework/ (ok fixture green); engine paths, bare 'src',
        # '..' and '.' are red.
        self.assert_reported('r9', ['config/targets.json:26', 'config/targets.json:29', 'config/targets.json:30',
                                   'config/targets.json:31', 'config/targets.json:32'])
        out = layers.Checker(FIXTURES / 'r9').run()
        # Framework paths (line 25) pass; `output` holds a name, so "src" there is not a second report.
        self.assertFalse(any(line.startswith('config/targets.json:25 ') for line in out), out)
        self.assertEqual(sum(line.endswith(': src') for line in out), 1, out)

    def test_r7_root_embed_and_multi_arg_exec(self):
        self.assert_reported('r7', ['framework/fw/a.c3:6', 'framework/fw/a.c3:7', 'framework/fw/a.c3:8'])

    def test_r7_path_must_stay_in_framework_from_file_and_root(self):
        ok = layers._stays_in_framework
        self.assertTrue(ok('framework/fw/a.c3', 'framework/fw/logo.png'))
        self.assertTrue(ok('tests/framework/t.c3', 'tests/framework/data.bin'))
        for bad in ('logo.png', 'ROADMAP.md', '../../ROADMAP.md', 'framework/../src/x', '/etc/x', 'C:/x', ''):
            with self.subTest(path=bad):
                self.assertFalse(ok('framework/fw/a.c3', bad))

    def test_self_test_passes(self):
        result = run('--self-test')
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)

    def test_repository_is_clean(self):
        result = run()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class AllowlistTests(unittest.TestCase):
    def check_with_allowlist(self, modules):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / 'tree'
            shutil.copytree(FIXTURES / 'ok', root)
            (root / layers.ALLOWLIST).write_text(json.dumps({'version': 1, 'modules': modules}, indent=2),
                                                 encoding='utf-8')
            return layers.Checker(root).run()

    def test_never_public_modules_rejected(self):
        for name in ('gpu', 'testing', 'kit', 'wgpu', 'ui::elements::raw'):
            with self.subTest(name=name):
                out = self.check_with_allowlist([{'module': 'ui::elements', 'note': ''}, {'module': name, 'note': ''}])
                self.assertTrue(any(' CFG ' in line and name in line for line in out), out)

    def test_cfg_errors_report_entry_line(self):
        # indent=2: entry 1 spans lines 4-7, entry 2's "module" key is on line 9.
        first = {'module': 'ui::elements', 'note': ''}
        for second, message in (({'module': 'gpu', 'note': ''}, 'may never be public'),
                                ({'module': 'ui::elements', 'note': ''}, 'listed twice')):
            with self.subTest(message=message):
                out = self.check_with_allowlist([first, second])
                self.assertEqual([line for line in out if ' CFG ' in line],
                                 [f'{layers.ALLOWLIST}:9 CFG {second["module"]} {message}'])

    def test_unknown_module_rejected(self):
        out = self.check_with_allowlist([{'module': 'ui::elements', 'note': ''}, {'module': 'ui::nope', 'note': ''}])
        self.assertTrue(any(' CFG ' in line for line in out), out)

    def test_repository_allowlist_is_v1(self):
        data = json.loads((ROOT / layers.ALLOWLIST).read_text(encoding='utf-8'))
        self.assertEqual(data['version'], 1)
        self.assertIsInstance(data['modules'], list)


class LexerTests(unittest.TestCase):
    def test_nested_comment_strings_and_char_literals_blanked(self):
        src = 'a /* x /* y */ import gpu; */ b "fw::x" c `r``import gpu;` d \'"\' e \'\\\'\' f;\n<* import gpu; *> g\n'
        lexed = layers.lex(src)
        words = lexed.clean.split()
        self.assertEqual(words, ['a', 'b', 'c', 'd', 'e', 'f;', 'g'])
        self.assertIn('r`import gpu;', [s for _, s in lexed.strings])

    def test_vector_length_and_less_than_deref_are_not_contracts(self):
        lexed = layers.lex('fn void f()\n{\n    int[<*>] v = { 1, 2 };\n    bool b = a <*p;\n    gpu::Device d;\n}\n')
        self.assertIn('gpu::Device d;', lexed.clean)
        self.assertIn('[<*>]', lexed.clean)

    def test_contract_at_declaration_start_is_stripped(self):
        lexed = layers.lex('module fw::a;\n<* import gpu; *>\nfn void f() {}\n')
        self.assertNotIn('gpu', lexed.clean)

    def test_unterminated_comment_contract_raw_string_fail_closed(self):
        for src in ('module a;\n/* open /* */\n', 'module a;\n<* open\n', 'module a;\nString s = `open;\n'):
            with self.subTest(src=src):
                with self.assertRaises(layers.LexError):
                    layers.lex(src)

    def test_unlexable_file_is_reported(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp) / 'tree'
            shutil.copytree(FIXTURES / 'ok', root)
            (root / 'framework/fw/broken.c3').write_text('module fw::broken;\n\n/* never closed\n', encoding='utf-8')
            out = layers.Checker(root).run()
        self.assertEqual(out, ['framework/fw/broken.c3:3 LEX unterminated /* comment; file not checked'])

    def test_leading_bom_ignored(self):
        f = layers.C3File('x.c3', '﻿module fw::a;\nimport gpu;\n')
        self.assertEqual([m for m, _ in f.modules], ['fw::a'])
        self.assertEqual([m for m, _, _ in f.imports], ['gpu'])

    def test_import_list_attributes_are_per_item(self):
        f = layers.C3File('x.c3', 'module fw::a;\nimport ui::a @norecurse, ui::b @public;\n')
        self.assertEqual([(m, attrs) for m, attrs, _ in f.imports],
                         [('ui::a', {'@norecurse'}), ('ui::b', {'@public'})])

    def test_line_numbers_survive_multiline_comments(self):
        f = layers.C3File('x.c3', '/*\n/*\n*/\n*/\nmodule fw::a;\n')
        self.assertEqual([f.line(off) for _, off in f.modules], [5])


if __name__ == '__main__':
    unittest.main()
