"""Pin the shared native kernel and keep experimental frontends out of production."""
import json
from pathlib import Path
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[2]
PROBE = ROOT / 'experiments/taffy-bridge'
NATIVE = ROOT / 'native/layout'


class LayoutProbe(unittest.TestCase):
    def test_v116_exact_upstream_dependency_and_feature_set(self):
        pin = json.loads((NATIVE / 'pin.json').read_text())
        manifest = tomllib.loads((NATIVE / 'Cargo.toml').read_text())
        packages = tomllib.loads((NATIVE / 'Cargo.lock').read_text())['package']
        taffy = manifest['dependencies']['taffy']
        self.assertEqual(taffy['version'], '=0.15.0')
        self.assertFalse(taffy['default-features'])
        self.assertEqual(set(taffy['features']), set(pin['features']))
        self.assertEqual(set(pin['features']), {'std', 'taffy_tree', 'flexbox', 'grid',
                                              'block_layout', 'float_layout', 'content_size'})
        expected = {p['name']: p for p in pin['compiled_registry_packages']}
        self.assertEqual(expected['taffy']['checksum'],
                         '3c8480887e8803986d96a7173729565520d4bbb721ad6b7ad6941a22897207aa')
        for name, package in expected.items():
            actual = [p for p in packages if p['name'] == name]
            self.assertEqual(len(actual), 1, name)
            self.assertEqual(actual[0]['version'], package['version'], name)
            self.assertEqual(actual[0]['checksum'], package['checksum'], name)

    def test_v116_probe_is_excluded_and_audit_claims_are_bounded(self):
        config = json.loads((ROOT / 'config/targets.json').read_text())
        groups = config['commonDirectories'] + config['testDirectories'] + config['portableCheckDirectories']
        for backend in config['targets'].values():
            groups += backend.get('sourceDirectories', []) + backend.get('testDirectories', [])
        selected = {p.resolve() for group in groups for p in (ROOT / group).rglob('*.c3')}
        self.assertTrue(all(p.resolve() not in selected for p in (PROBE / 'c3').glob('*.c3')))
        self.assertIn('src/layout/taffy', config['targets']['windows-x64']['sourceDirectories'])
        self.assertNotIn('src/layout/taffy', config['commonDirectories'])
        self.assertIn('src/layout/taffy', config['portableCheckDirectories'])
        self.assertNotIn('tests/support/layout.c3', config['portableCheckFiles'])
        for path in (ROOT / 'src/layout/taffy').glob('*.c3'):
            self.assertRegex(path.read_text(), r'module\s+[\w:]+\s+@private;')
        audit = json.loads((ROOT / 'docs/api-audit.json').read_text())
        inventory = json.loads((ROOT / 'docs/upstream-inventory.json').read_text())
        self.assertEqual(audit['commit'], inventory['gpui']['commit'])
        self.assertIsNone(audit['coverage_percentage'])
        self.assertEqual(len({c['id'] for c in audit['contracts']}), len(audit['contracts']))
        sources = {s['path'] for s in audit['sources']}
        for source in audit['sources']:
            self.assertRegex(source['git_blob'], r'^[a-f0-9]{40}$')
        for contract in audit['contracts']:
            self.assertIn(contract['source'], sources)
            self.assertNotIn(contract['status'], ['complete', 'fully ported'])
            for field in ['implementation', 'evidence']:
                if field in contract:
                    self.assertTrue((ROOT / contract[field]).is_file(), contract['id'])


if __name__ == '__main__':
    unittest.main()
