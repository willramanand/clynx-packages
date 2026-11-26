"""Keep the private SVG kernel and redistributed notices pinned."""
import hashlib
import json
from pathlib import Path
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[2]


class SvgDependency(unittest.TestCase):
    def test_v136_svg_fixtures_run_in_both_suites(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3']:
            text = (ROOT/filename).read_text()
            for module in ['svg_checks', 'svg_frame_checks', 'svg_cache_checks', 'asset_checks', 'font_feature_checks', 'font_run_checks', 'styled_text_checks', 'line_option_checks', 'underline_checks']:
                self.assertIn('import '+module+';', text)
                self.assertEqual(text.count(module+'::run();'), 1, filename)
        self.assertEqual((ROOT/'tests/unit/runner.c3').read_text().count('native_feature_checks::run();'), 1)
        self.assertEqual((ROOT/'tests/unit/runner.c3').read_text().count('native_run_checks::run();'), 1)
        self.assertEqual((ROOT/'tests/unit/runner.c3').read_text().count('native_styled_checks::run();'), 1)
        self.assertEqual((ROOT/'tests/unit/runner.c3').read_text().count('native_line_checks::run();'), 1)
        self.assertEqual((ROOT/'tests/support/main.c3').read_text().count('styled_probe_checks::run();'), 1)

    def test_v136_pinned_kernel_and_notices(self):
        native = ROOT / 'native/svg'
        pin = json.loads((native/'pin.json').read_text())
        manifest = tomllib.loads((native/'Cargo.toml').read_text())
        packages = tomllib.loads((native/'Cargo.lock').read_text())['package']
        expected = {p['name']: p for p in pin['compiled_registry_packages']}
        actual = {p['name']: p for p in packages if 'checksum' in p}
        self.assertEqual(set(expected), set(actual))
        self.assertEqual(expected['resvg']['version'], '0.46.0')
        self.assertEqual(expected['resvg']['checksum'], 'b563218631706d614e23059436526d005b50ab5f2d506b55a17eb65c5eb83419')
        self.assertFalse(manifest['dependencies']['resvg']['default-features'])
        self.assertFalse(manifest['dependencies']['usvg']['default-features'])
        for name, package in expected.items():
            self.assertEqual(actual[name]['version'], package['version'], name)
            self.assertEqual(actual[name]['checksum'], package['checksum'], name)
            dependency = manifest['dependencies'][name]
            self.assertEqual(dependency['version'] if isinstance(dependency, dict) else dependency, '='+package['version'])
            self.assertTrue(package['notices'], name)
            for notice in package['notices']:
                self.assertEqual(hashlib.sha256((ROOT/notice['path']).read_bytes()).hexdigest(), notice['sha256'])
        self.assertIn('module render::svg::raw @private;', (ROOT/'src/render/svg/raw.c3').read_text())
        self.assertIn('src/render/svg', json.loads((ROOT/'config/targets.json').read_text())['portableCheckDirectories'])
