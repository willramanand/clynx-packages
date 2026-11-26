"""Keep the published planning denominator and evidence references explicit."""
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class ProgressBaseline(unittest.TestCase):
    def test_fixed_scope_and_evidence(self):
        progress = json.loads((ROOT/'docs/port-progress.json').read_text(encoding='utf-8'))
        milestones = [m for d in progress['domains'] for m in d['milestones']]
        self.assertEqual(progress['baseline_version'], 1)
        self.assertEqual(progress['status'], 'historical; frozen 2026-11-13; progress = ROADMAP.md boxes')
        self.assertEqual(len(milestones), 100)
        self.assertEqual(len({m['id'] for m in milestones}), 100)
        self.assertIn('excludes Kit', progress['scope'])
        self.assertIn('not audited', progress['method'])
        windows = [m for d in progress['domains'] if d['id'] not in ('MAC', 'LINUX') for m in d['milestones']]
        self.assertEqual(len(windows), 90)
        for m in milestones:
            self.assertIsInstance(m['earned'], bool)
            if m['earned']:
                self.assertTrue(m['evidence'], m['id'])
            for evidence in m['evidence']:
                self.assertTrue((ROOT/evidence).is_file(), (m['id'], evidence))
