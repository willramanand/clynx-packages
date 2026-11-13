"""Roadmap box grammar, counting rules and the stale-header gate."""
import importlib.util
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / 'tools/roadmap-progress.py'
SPEC = importlib.util.spec_from_file_location('roadmap_progress', SCRIPT)
PROGRESS = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(PROGRESS)

FIXTURE = '''# Fixture roadmap

Progress (`tools/roadmap-progress.py`): {summary}.

## Engine track
### E0 done
- [x] A1 shipped
- [ ] A2 open
### E1 core (G-F)
- [x] B1 ticked
- [ ] B2 open
- [ ] B3 open
### E2 later (G-W)
- [ ] C1 open
- [x] C2 ticked
### E3 extra (non-gate)
- [ ] D1 open
### Gates
- [ ] G-F gate
- [x] G-W gate

## Framework track
- [x] FW-B spec
- [ ] FW-C compiler
Conditional, uncounted: FW-H AOT (no box).

## Qualification (user-run)
- [ ] Q2 IME (G-F)
- [x] Q1 · [ ] Q3 · [ ] Q5

## Backlog (LATER [trigger])
- [ ] not counted here
## Sign-off
- [x] not counted either
'''
EXPECTED = 'Engine 4/10 · G-F 1/4 · G-W 2/3 · Framework 1/2 · Qual 1/4'


def fixture(summary=EXPECTED, replace=None):
    text = FIXTURE.format(summary=summary)
    for old, new in (replace or {}).items():
        assert old in text, old
        text = text.replace(old, new)
    return text


class RoadmapProgress(unittest.TestCase):
    def test_counts_ticked_unticked_tags_and_ignored_sections(self):
        self.assertEqual(PROGRESS.summary(PROGRESS.parse(fixture())), EXPECTED)

    def test_gate_box_tagged_by_id_and_heading_tag_by_suffix(self):
        counts = PROGRESS.parse(fixture())
        self.assertEqual(counts['G-F'], [1, 4])
        self.assertEqual(counts['G-W'], [2, 3])
        self.assertEqual(counts['Engine'], [4, 10])

    def test_untagged_and_non_gate_boxes_count_for_engine_only(self):
        counts = PROGRESS.parse(fixture())
        self.assertEqual(counts['Engine'][1] - counts['G-F'][1] - counts['G-W'][1], 3)

    def test_qualification_line_with_several_boxes(self):
        self.assertEqual(PROGRESS.parse(fixture())['Qual'], [1, 4])

    def test_conditional_item_without_box_is_uncounted(self):
        self.assertEqual(PROGRESS.parse(fixture())['Framework'], [1, 2])

    def test_malformed_boxes_are_errors(self):
        for old, new in (('- [x] A1 shipped', '- [X] A1 shipped'),
                         ('- [x] A1 shipped', '- [-] A1 shipped'),
                         ('- [x] A1 shipped', '- [x]A1 shipped'),
                         ('- [x] A1 shipped', '- [x]'),
                         ('[ ] Q3', '[X] Q3'),
                         ('[ ] Q3', '[ ]')):
            with self.subTest(new=new):
                with self.assertRaises(PROGRESS.RoadmapError):
                    PROGRESS.parse(fixture(replace={old: new}))

    def test_list_lines_that_are_not_one_character_boxes_are_ignored(self):
        for text in ('- [] A1 shipped', '- [ x] A1 shipped', '- [link](docs/x.md) note', '- [[nested]] note'):
            with self.subTest(text=text):
                counts = PROGRESS.parse(fixture(replace={'- [x] A1 shipped': text}))
                self.assertEqual(counts['Engine'], [3, 9])

    def test_near_miss_engine_heading_tags_are_errors(self):
        for tag in ('(g-f)', '(G-w)', '(Non-Gate)', '(NON-GATE)', '(G-F )'):
            with self.subTest(tag=tag):
                with self.assertRaisesRegex(PROGRESS.RoadmapError, 'heading tag'):
                    PROGRESS.parse(fixture(replace={'### E1 core (G-F)': '### E1 core ' + tag}))

    def test_other_trailing_parentheses_are_not_tags(self):
        counts = PROGRESS.parse(fixture(replace={'### E1 core (G-F)': '### E1 core (see notes)'}))
        self.assertEqual(counts['G-F'], [0, 1])
        counts = PROGRESS.parse(fixture(replace={'## Framework track': '## Framework track\n### notes (g-f)'}))
        self.assertEqual(counts['Framework'], [1, 2])

    def test_duplicate_id_is_an_error(self):
        with self.assertRaisesRegex(PROGRESS.RoadmapError, 'duplicate ID B1'):
            PROGRESS.parse(fixture(replace={'- [ ] B2 open': '- [ ] B1 open'}))

    def test_missing_counted_section_is_an_error(self):
        with self.assertRaisesRegex(PROGRESS.RoadmapError, 'missing section'):
            PROGRESS.parse(fixture(replace={'## Framework track': '## Framework notes'}))

    def test_header_must_be_unique(self):
        with self.assertRaises(PROGRESS.RoadmapError):
            PROGRESS.header_summary(fixture() + '\nProgress (x): Engine 0/0.\n')
        with self.assertRaises(PROGRESS.RoadmapError):
            PROGRESS.header_summary('# no header\n')

    def run_cli(self, text, *args):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'ROADMAP.md'
            path.write_text(text, encoding='utf-8', newline='\n')
            return subprocess.run([sys.executable, '-I', str(SCRIPT), *args, str(path)],
                                  capture_output=True, text=True, encoding='utf-8')

    def test_check_passes_on_current_header_and_prints_it(self):
        result = self.run_cli(fixture(), '--check')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertEqual(result.stdout.strip(), EXPECTED)

    def test_check_fails_on_stale_header(self):
        result = self.run_cli(fixture(summary=EXPECTED.replace('Engine 4/10', 'Engine 5/10')), '--check')
        self.assertEqual(result.returncode, 1)
        self.assertIn('stale header', result.stderr)

    def test_stale_header_is_ignored_without_check(self):
        result = self.run_cli(fixture(summary='Engine 0/0'))
        self.assertEqual(result.returncode, 0, result.stderr)

    def test_tick_without_header_update_turns_check_red(self):
        result = self.run_cli(fixture(replace={'- [ ] A2 open': '- [x] A2 open'}), '--check')
        self.assertEqual(result.returncode, 1)

    def test_repository_roadmap_header_is_current(self):
        result = subprocess.run([sys.executable, '-I', str(SCRIPT), '--check'],
                                capture_output=True, text=True, encoding='utf-8')
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == '__main__':
    unittest.main()
