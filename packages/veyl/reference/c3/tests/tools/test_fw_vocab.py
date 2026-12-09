"""tools/gen-fw-vocab.py: generator golden, id stability (lock), engine-name drift (framework-bundle.md step 2).

Fixtures are fresh copies of the committed vocab + engine files in a temp root, mutated per test, so they never go
stale. Each guard is shown red by its mutation.
"""
import importlib.util
import json
import re
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / 'tools/gen-fw-vocab.py'
PRIMITIVES = 'framework/bundle/primitives.json'
LOCK = 'framework/bundle/vocab.lock.json'
OUTPUT = 'framework/bundle/vocab_gen.c3'
FORMAT_C3 = 'framework/bundle/format.c3'
ROLE_SRC = 'src/accessibility/values.c3'

_spec = importlib.util.spec_from_file_location('gen_fw_vocab', SCRIPT)
gen = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(gen)


def run(root: Path, *args):
    return subprocess.run([sys.executable, '-I', str(SCRIPT), '--root', str(root), *args], capture_output=True,
                          text=True, timeout=120)


class TempRoot:
    """Copy of the files the generator reads, under a temp dir."""

    def __init__(self):
        self.dir = tempfile.TemporaryDirectory()
        self.root = Path(self.dir.name)
        data = json.loads((ROOT / PRIMITIVES).read_text(encoding='utf-8'))
        rels = {PRIMITIVES, LOCK, OUTPUT, FORMAT_C3}
        rels |= {spec.split('#')[0] for spec in data['engine_enums'].values()}
        for rel in rels:
            dst = self.root / rel
            dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(ROOT / rel, dst)

    def close(self):
        self.dir.cleanup()

    def path(self, rel):
        return self.root / rel

    def load(self, rel=PRIMITIVES):
        return json.loads(self.path(rel).read_text(encoding='utf-8'))

    def save(self, data, rel=PRIMITIVES):
        self.path(rel).write_text(json.dumps(data, indent=1), encoding='utf-8', newline='\n')

    def edit_text(self, rel, old, new, count=1):
        text = self.path(rel).read_text(encoding='utf-8')
        if old not in text:
            raise AssertionError(f'{old!r} not in {rel}')
        self.path(rel).write_text(text.replace(old, new, count), encoding='utf-8', newline='\n')


class VocabTestCase(unittest.TestCase):
    def setUp(self):
        self.t = TempRoot()
        self.addCleanup(self.t.close)

    def assertRed(self, result, *needles):
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        for n in needles:
            self.assertIn(n, result.stderr)

    def assertGreen(self, result):
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)


class GoldenTests(VocabTestCase):
    def test_repo_check_green(self):
        self.assertGreen(run(ROOT, '--check'))

    def test_temp_copy_check_green(self):
        self.assertGreen(run(self.t.root, '--check'))

    def test_regenerated_output_equals_committed_golden(self):
        # Delete output + lock, regenerate twice (fresh hash seed per process): byte-identical to the committed files.
        self.t.path(OUTPUT).unlink()
        self.t.path(LOCK).unlink()
        self.assertGreen(run(self.t.root))
        self.assertEqual(self.t.path(OUTPUT).read_bytes(), (ROOT / OUTPUT).read_bytes())
        self.assertEqual(self.t.path(LOCK).read_bytes(), (ROOT / LOCK).read_bytes())
        self.assertGreen(run(self.t.root))
        self.assertEqual(self.t.path(OUTPUT).read_bytes(), (ROOT / OUTPUT).read_bytes())

    def test_stale_output_red(self):
        self.t.edit_text(OUTPUT, 'const uint ELEMENT_COUNT = 16;', 'const uint ELEMENT_COUNT = 17;')
        self.assertRed(run(self.t.root, '--check'), 'vocab_gen.c3 is stale')

    def test_missing_lock_red_in_check(self):
        self.t.path(LOCK).unlink()
        self.assertRed(run(self.t.root, '--check'), 'vocab.lock.json: missing')

    def test_check_never_writes(self):
        d = self.t.load()
        d['tables']['element']['rows'].append({'id': 16, 'name': 'panel', 'role': 'group', 'attrs': [], 'events': []})
        self.t.save(d)
        before = (self.t.path(LOCK).read_bytes(), self.t.path(OUTPUT).read_bytes())
        self.assertRed(run(self.t.root, '--check'), 'lacks new rows', 'is stale')
        self.assertEqual((self.t.path(LOCK).read_bytes(), self.t.path(OUTPUT).read_bytes()), before)

    def test_append_row_extends_lock_only_at_end(self):
        d = self.t.load()
        d['tables']['element']['rows'].append({'id': 16, 'name': 'panel', 'role': 'group', 'attrs': [], 'events': []})
        self.t.save(d)
        old = self.t.load(LOCK)
        self.assertGreen(run(self.t.root))
        new = self.t.load(LOCK)
        self.assertEqual(new['tables']['element'][:-1], old['tables']['element'])
        self.assertEqual(new['tables']['element'][-1], ['panel', 0, '', {'attrs': [], 'events': [], 'required': []}])
        self.assertEqual({k: v for k, v in new['tables'].items() if k != 'element'},
                         {k: v for k, v in old['tables'].items() if k != 'element'})
        self.assertIn('const ushort ELEMENT_PANEL = 16;', self.t.path(OUTPUT).read_text(encoding='utf-8'))
        self.assertGreen(run(self.t.root, '--check'))


class StabilityTests(VocabTestCase):
    def rows(self, d, table):
        return d['tables'][table]['rows']

    def test_reordered_ids_red(self):
        d = self.t.load()
        rows = self.rows(d, 'element')
        rows[0]['name'], rows[1]['name'] = rows[1]['name'], rows[0]['name']   # box <-> row swap ids
        self.t.save(d)
        self.assertRed(run(self.t.root), "element: id 0 reordered: lock has 'box', now 'row'")

    def test_reordered_nested_values_red(self):
        d = self.t.load()
        disp = next(r for r in self.rows(d, 'style_prop') if r['name'] == 'display')
        disp['values'][0]['name'], disp['values'][1]['name'] = 'grid', 'flex'
        self.t.save(d)
        self.assertRed(run(self.t.root), 'style_prop/display/values: id 0 reordered')

    def test_reused_id_red(self):
        d = self.t.load()
        self.rows(d, 'element')[15]['name'] = 'panel'        # tooltip's id given to a new name
        self.t.save(d)
        self.assertRed(run(self.t.root), "element: id 15 reused: lock has 'tooltip', now 'panel'")

    def test_removed_row_red(self):
        d = self.t.load()
        d['tables']['builtin']['rows'].pop()
        self.t.save(d)
        self.assertRed(run(self.t.root), "builtin: locked id 19 'plural' removed")

    def test_removed_value_list_red(self):
        d = self.t.load()
        fit = next(r for r in self.rows(d, 'attr') if r['name'] == 'fit')
        fit['type'] = 'string'
        del fit['values']
        self.t.save(d)
        self.assertRed(run(self.t.root), 'attr/fit/values: locked list removed', "'fit' meaning changed 'enum' -> 'string'")

    def test_changed_meaning_red(self):
        d = self.t.load()
        ev = next(r for r in self.rows(d, 'event') if r['name'] == 'scroll')
        ev['args'] = [ev['args'][1], ev['args'][0]]
        self.t.save(d)
        self.assertRed(run(self.t.root), "event: id 10 'scroll' meaning changed")

    def test_since_changed_red(self):
        # Reader minor 1 so the row itself is valid: only the lock guard can catch the moved since.
        self.t.edit_text(FORMAT_C3, 'const ushort FORMAT_MINOR = 0;', 'const ushort FORMAT_MINOR = 1;')
        d = self.t.load()
        self.rows(d, 'unit')[-1]['since'] = 1
        self.t.save(d)
        r = run(self.t.root)
        self.assertRed(r, "unit: id 7 'deg' since changed 0 -> 1")
        self.assertNotIn('reader minor', r.stderr)

    def test_element_attr_removed_red(self):
        d = self.t.load()
        vl = next(r for r in self.rows(d, 'element') if r['name'] == 'image')
        vl['attrs'].remove('fit')
        self.t.save(d)
        self.assertRed(run(self.t.root), "element: id 5 'image' attrs lost ['fit']")

    def test_element_event_removed_red(self):
        d = self.t.load()
        self.rows(d, 'element')[7]['events'].remove('click')
        self.t.save(d)
        self.assertRed(run(self.t.root), "element: id 7 'button' events lost ['click']")

    def test_element_new_required_red(self):
        d = self.t.load()
        img = next(r for r in self.rows(d, 'element') if r['name'] == 'image')
        img['required'] = sorted(set(img.get('required', [])) | {'fit'})
        self.t.save(d)
        self.assertRed(run(self.t.root), "element: id 5 'image' required gained ['fit']")

    def test_style_unit_removed_red(self):
        d = self.t.load()
        w = next(r for r in self.rows(d, 'style_prop') if r['name'] == 'width')
        w['units'].remove('rem')
        self.t.save(d)
        self.assertRed(run(self.t.root), "style_prop: id 15 'width' units lost ['rem']")

    def test_style_degrade_changed_red(self):
        d = self.t.load()
        w = next(r for r in self.rows(d, 'style_prop') if r['name'] == 'width')
        w['degrade'] = 'base'
        self.t.save(d)
        self.assertRed(run(self.t.root), "'width' meaning changed 'length/none' -> 'length/base'")

    def test_set_addition_green_and_lock_follows(self):
        d = self.t.load()
        self.rows(d, 'element')[0]['events'].append('focus')      # box gains an event: allowed
        self.t.save(d)
        self.assertRed(run(self.t.root, '--check'), 'vocab.lock.json lacks new rows')
        self.assertGreen(run(self.t.root))
        self.assertIn('focus', self.t.load(LOCK)['tables']['element'][0][3]['events'])
        self.assertGreen(run(self.t.root, '--check'))

    def test_table_version_changed_red(self):
        d = self.t.load()
        d['tables']['state']['version'] = 'isa'
        self.t.save(d)
        self.assertRed(run(self.t.root), "state: version changed 'format' -> 'isa'")

    def test_malformed_lock_entry_red_without_traceback(self):
        for bad in (['box', 0], 'box', ['box', '0', ''], ['box', 0, '', {'attrs': 'x'}], ['box', True, '']):
            lock = self.t.load(LOCK)
            lock['tables']['element'][0] = bad
            self.t.save(lock, LOCK)
            r = run(self.t.root)
            self.assertRed(r, 'vocab.lock.json: element[0]: entry must be')
            self.assertNotIn('Traceback', r.stderr)
        lock = self.t.load(LOCK)
        lock['versions'] = {'element': 'major'}
        self.t.save(lock, LOCK)
        self.assertRed(run(self.t.root), '"versions" must map')

    def test_new_row_in_frozen_minor_red(self):
        lock = self.t.load(LOCK)
        lock['frozen']['format'] = [0]
        self.t.save(lock, LOCK)
        d = self.t.load()
        self.rows(d, 'state').append({'id': 6, 'name': 'checked'})
        self.t.save(d)
        self.assertRed(run(self.t.root), "state: new id 6 'checked' added to frozen format minor 0")

    def test_retire_keeps_id_green(self):
        d = self.t.load()
        self.rows(d, 'element')[13]['retired'] = True
        self.t.save(d)
        self.assertGreen(run(self.t.root))
        self.assertIn('ELEMENT_RETIRED', self.t.path(OUTPUT).read_text(encoding='utf-8'))


class SchemaTests(VocabTestCase):
    def mutate(self, fn):
        d = self.t.load()
        fn(d['tables'])
        self.t.save(d)
        return run(self.t.root)

    def test_id_gap_red(self):
        def f(t):
            t['media']['rows'][2]['id'] = 5
        self.assertRed(self.mutate(f), 'media[2]: id 5 != position 2')

    def test_duplicate_name_red(self):
        def f(t):
            t['state']['rows'][1]['name'] = 'hover'
        self.assertRed(self.mutate(f), "state[1]: duplicate name 'hover'")

    def test_lexical_rule_red(self):
        def f(t):
            t['element']['rows'][0]['name'] = 'Box'
        self.assertRed(self.mutate(f), "element[0]: name 'Box' breaks the lexical rule")

    def test_unknown_cross_reference_red(self):
        def f(t):
            t['element']['rows'][7]['events'].append('double-click')
        self.assertRed(self.mutate(f), "element/button: events names unknown 'double-click'")

    def test_unknown_unit_and_degrade_red(self):
        def f(t):
            t['style_prop']['rows'][0]['units'] = ['em']
            t['style_prop']['rows'][1]['degrade'] = 'skip'
        self.assertRed(self.mutate(f), 'style_prop/display: units', 'style_prop/flex-direction: degrade')

    def test_since_decreasing_red(self):
        d = self.t.load()
        self.t.edit_text(FORMAT_C3, 'const ushort FORMAT_MINOR = 0;', 'const ushort FORMAT_MINOR = 1;')
        d['tables']['unit']['rows'][2]['since'] = 1
        self.t.save(d)
        self.assertRed(run(self.t.root), "unit[3] 'percent': since 0 < earlier row since 1")

    def test_since_past_reader_minor_red(self):
        # New (unlocked) row stamped minor 1 while format.c3 says reader minor 0: only the reader-minor guard fires.
        def f(t):
            t['element']['rows'].append({'id': 16, 'name': 'panel', 'role': 'group', 'attrs': [], 'events': [],
                                         'since': 1})
        r = self.mutate(f)
        self.assertRed(r, "element[16] 'panel': since 1 > reader minor 0")
        self.assertEqual(r.stderr.count('since'), 1, r.stderr)

    def test_builtin_cap_red(self):
        # CALL carries the builtin id as u8: 257 builtins cannot be encoded.
        def f(t):
            rows = t['builtin']['rows']
            for i in range(len(rows), 257):
                rows.append({'id': i, 'name': f'fn_{i}', 'params': [], 'result': 'bool'})
        r = self.mutate(f)
        self.assertRed(r, 'builtin: 257 ids > cap 256')

    def _letters(self, i: int) -> str:
        out = ''
        while True:
            out = chr(ord('a') + i % 26) + out
            i = i // 26 - 1
            if i < 0:
                return 'z' + out          # 'z' prefix: no clash with existing unit names

    def _units_to(self, n):
        def f(t):
            rows = t['unit']['rows']
            for i in range(len(rows), n):
                rows.append({'id': i, 'name': self._letters(i), 'css': self._letters(i)})
        return f

    def _a11y_live_to(self, n):
        # aria-live mirrors the engine Live enum; drop the mirror so only the cap speaks.
        def f(t):
            row = next(r for r in t['a11y_prop']['rows'] if r['name'] == 'aria-live')
            row.pop('mirror', None)
            vs = row['values']
            for i in range(len(vs), n):
                vs.append({'id': i, 'name': f'v{i}'})
        return f

    def _attr_axis_to(self, n):
        def f(t):
            vs = next(r for r in t['attr']['rows'] if r['name'] == 'axis')['values']
            for i in range(len(vs), n):
                vs.append({'id': i, 'name': f'v{i}'})
        return f

    def test_unit_cap_red_and_edge_green(self):
        self.assertGreen(self.mutate(self._units_to(32)))
        self.t = TempRoot()
        self.addCleanup(self.t.close)
        self.assertRed(self.mutate(self._units_to(33)), 'unit: more than 32 units')

    def test_a11y_value_cap_red_and_edge_green(self):
        # A11Y record stores the live value as u8.
        self.assertGreen(self.mutate(self._a11y_live_to(256)))
        self.t = TempRoot()
        self.addCleanup(self.t.close)
        self.assertRed(self.mutate(self._a11y_live_to(257)), 'a11y_prop/aria-live/values: 257 ids > cap 256')

    def test_u16_value_list_cap_red_and_edge_green(self):
        self.assertGreen(self.mutate(self._attr_axis_to(65536)))
        self.assertIn('65536', self.t.path(OUTPUT).read_text(encoding='utf-8'))
        self.t = TempRoot()
        self.addCleanup(self.t.close)
        self.assertRed(self.mutate(self._attr_axis_to(65537)), 'attr/axis/values: 65537 ids > cap 65536')

    def test_since_cap_red(self):
        def f(t):
            t['unit']['rows'][-1]['since'] = 256
        self.assertRed(self.mutate(f), "unit[7] 'deg': since 256 > 255")

    def test_constant_collision_red(self):
        def f(t):
            t['attr']['rows'].append({'id': 19, 'name': 'type', 'type': 'string'})   # ATTR_TYPE = table array
        self.assertRed(self.mutate(f), 'generated name ATTR_TYPE declared twice')


class DriftTests(VocabTestCase):
    def test_role_set_is_kebab_of_engine_roles(self):
        # Independent of the generator's parser: own regex over the engine source, same order.
        text = (ROOT / ROLE_SRC).read_text(encoding='utf-8')
        body = re.search(r'\benum\s+Role\b[^{]*\{([^}]*)\}', text).group(1)
        members = [m.strip() for m in body.split(',') if m.strip()]
        data = json.loads((ROOT / PRIMITIVES).read_text(encoding='utf-8'))
        names = [r['name'] for r in data['tables']['role']['rows']]
        self.assertGreater(len(members), 100)
        self.assertEqual(names, [m.lower().replace('_', '-') for m in members])

    def test_renamed_role_red(self):
        self.t.edit_text(ROLE_SRC, ' CHECK_BOX,', ' CHECKBOX,')
        self.assertRed(run(self.t.root, '--check'), "engine Role.CHECKBOX has no vocab row 'checkbox'",
                       "vocab 'check-box' has no engine Role member")

    def test_added_engine_role_red(self):
        self.t.edit_text(ROLE_SRC, ' LIST_GRID, TERMINAL }', ' LIST_GRID, TERMINAL, CAROUSEL }')
        self.assertRed(run(self.t.root, '--check'), "engine Role.CAROUSEL has no vocab row 'carousel'")

    def test_renamed_role_fixed_by_retire_and_append(self):
        # The documented fix: retire the old row (id kept), append the new name.
        self.t.edit_text(ROLE_SRC, ' CHECK_BOX,', ' CHECKBOX,')
        d = self.t.load()
        rows = d['tables']['role']['rows']
        next(r for r in rows if r['name'] == 'check-box')['retired'] = True
        rows.append({'id': len(rows), 'name': 'checkbox'})
        self.t.save(d)
        self.assertGreen(run(self.t.root))

    def test_engine_field_rename_red(self):
        self.t.edit_text('src/ui/style/values.c3', 'enum Field : uint { WIDTH,', 'enum Field : uint { WIDE,')
        self.assertRed(run(self.t.root, '--check'), 'style_prop/width: engine name Field.WIDTH not found')

    def test_engine_live_mirror_red(self):
        self.t.edit_text(ROLE_SRC, 'enum Live : uint { OFF, POLITE, ASSERTIVE }', 'enum Live : uint { OFF, POLITE }')
        self.assertRed(run(self.t.root, '--check'), "a11y_prop/aria-live/values: vocab 'assertive' has no engine Live")

    def test_engine_keyword_ref_red(self):
        self.t.edit_text('src/platform/windowing.c3', 'POINTING_HAND,', 'HAND,')
        self.assertRed(run(self.t.root, '--check'), 'style_prop/cursor/pointer: engine name CursorStyle.POINTING_HAND')

    def test_engine_enum_missing_red(self):
        self.t.edit_text('src/input/listeners/values.c3', 'enum Kind :', 'enum ListenerKindRenamed :')
        self.assertRed(run(self.t.root, '--check'), 'engine_enums/ListenerKind: enum Kind not found')

    def test_parse_engine_enum_ignores_comments(self):
        text = 'enum A : uint { X, // Y,\n /* Z, */ W }\nenum B { Q }'
        self.assertEqual(gen.parse_engine_enum(text, 'A'), ['X', 'W'])
        self.assertEqual(gen.parse_engine_enum(text, 'C'), [])


if __name__ == '__main__':
    unittest.main()
