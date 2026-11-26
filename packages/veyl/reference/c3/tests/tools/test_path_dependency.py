"""Preserve exact upstream Lyon package identities at the private boundary."""
import json
from pathlib import Path
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[2]


class PathDependency(unittest.TestCase):
    def test_v127_locked_upstream_packages(self):
        native = ROOT / 'native/path'
        pin = json.loads((native/'pin.json').read_text())
        manifest = tomllib.loads((native/'Cargo.toml').read_text())
        packages = tomllib.loads((native/'Cargo.lock').read_text())['package']
        expected = {p['name']: p for p in pin['compiled_registry_packages']}
        actual = {p['name']: p for p in packages if 'checksum' in p}
        self.assertEqual(set(expected), set(actual))
        self.assertEqual(expected['lyon_tessellation']['version'], '1.0.16')
        self.assertEqual(expected['lyon_tessellation']['checksum'], 'f3f586142e1280335b1bc89539f7c97dd80f08fc43e9ab1b74ef0a42b04aa353')
        for name, package in expected.items():
            self.assertEqual(actual[name]['version'], package['version'], name)
            self.assertEqual(actual[name]['checksum'], package['checksum'], name)
            dependency = manifest['dependencies'][name]
            self.assertEqual(dependency['version'] if isinstance(dependency, dict) else dependency, '='+package['version'])
        self.assertIn('module render::path::raw @private;', (ROOT/'src/render/path/raw.c3').read_text())
        self.assertIn('src/render/path', json.loads((ROOT/'config/targets.json').read_text())['portableCheckDirectories'])
