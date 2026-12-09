"""Pinned ICU configuration, exact redistribution notices and suite registration."""
import hashlib
import json
import re
from pathlib import Path
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[2]


class TextDependency(unittest.TestCase):
    def test_v144_pins_and_notices(self):
        native = ROOT/'native/text'
        pin = json.loads((native/'pin.json').read_text())
        manifest = tomllib.loads((native/'Cargo.toml').read_text())
        packages = tomllib.loads((native/'Cargo.lock').read_text())['package']
        actual = {(p['name'], p['version']): p for p in packages if 'checksum' in p}
        expected = {(p['name'], p['version']): p for p in pin['locked_registry_packages']}
        self.assertEqual(set(actual), set(expected))
        self.assertEqual(len(actual), 31)
        self.assertEqual(pin['commit'], 'f0d896f2c18a543335eb155f729d36b624695591')
        self.assertEqual(manifest['dependencies']['icu_segmenter'], {
            'version': '=2.3.0', 'default-features': False, 'features': ['compiled_data']})
        compiled = {(p['name'], p['version']) for p in pin['compiled_registry_packages']}
        self.assertEqual(compiled, {key for key, p in expected.items() if p['compiled']})
        self.assertEqual(len(compiled), 28)
        for key, package in expected.items():
            self.assertEqual(actual[key]['checksum'], package['checksum'], key)
            self.assertTrue(package['notices'], key)
            for notice in package['notices']:
                self.assertTrue(notice['path'].startswith('third_party/text/'))
                self.assertEqual(hashlib.sha256((ROOT/notice['path']).read_bytes()).hexdigest(), notice['sha256'])
        self.assertIn('module text::linebreak::raw @private;', (ROOT/'src/text/linebreak/raw.c3').read_text())
        service = (native/'src/lib.rs').read_text()
        self.assertIn('new_for_non_complex_scripts(Default::default())', service)
        self.assertIn('catch_unwind', service)

    def test_v144_registered_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(source.count('text_wrap_plan_checks::run();'), 1)
            self.assertIn('import text_wrap_plan_checks;', source)
            if filename != 'tests/support/main.c3':
                self.assertEqual(source.count('native_wrap_plan_checks::run();'), 1)
        focus = (ROOT/'tools/check-typography.ps1').read_text()
        for filename in ['tests/unit/text_wrap_plan.c3', 'tests/platform/windows/text_wrap_plan.c3']:
            self.assertIn(filename, focus)
        for filename in ['tools/build/windows.ps1', 'tools/check-portable.ps1']:
            self.assertIn('Build-TextNative', (ROOT/filename).read_text())
        self.assertIn("'--offline'", (ROOT/'tools/build/text.ps1').read_text())

    def test_v145_wrapped_raster_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(source.count('wrapped_text_checks::run();')-source.count('native_wrapped_text_checks::run();'), 1)
            self.assertIn('import wrapped_text_checks;', source)
            if filename != 'tests/support/main.c3':
                self.assertEqual(source.count('native_wrapped_text_checks::run();'), 1)
            else:
                self.assertEqual(source.count('wrapped_probe_checks::run();'), 1)
        self.assertIn('tests/support/wrapped_probe.c3', json.loads((ROOT/'config/targets.json').read_text())['portableCheckFiles'])
        script = (ROOT/'tools/check-wrapped-pixels.ps1').read_text()
        self.assertIn('tests/renderer/wrapped_pixels.c3', script)
        self.assertIn('switch]$Unchecked', script)

    def test_v146_responsive_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(source.count('wrapped_label_checks::run();')-source.count('native_wrapped_label_checks::run();'), 1)
            self.assertIn('import wrapped_label_checks;', source)
            if filename != 'tests/support/main.c3':
                self.assertEqual(source.count('native_wrapped_label_checks::run();'), 1)
        self.assertIn('.text_wrap()', (ROOT/'tests/renderer/wrapped_pixels.c3').read_text())

    def test_v147_rich_wrapping_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(source.count('rich_wrap_checks::run();')-source.count('native_rich_wrap_checks::run();'), 1)
            self.assertIn('import rich_wrap_checks;', source)
            if filename != 'tests/support/main.c3':
                self.assertEqual(source.count('native_rich_wrap_checks::run();'), 1)
            else:
                self.assertEqual(source.count('rich_wrap_probe_checks::run();'), 1)
        self.assertIn('tests/support/rich_wrap_probe.c3', json.loads((ROOT/'config/targets.json').read_text())['portableCheckFiles'])
        focused = (ROOT/'tools/check-typography.ps1').read_text()
        self.assertIn('tests/unit/rich_wrap.c3', focused)
        self.assertIn('tests/platform/windows/rich_wrap.c3', focused)

    def test_v150_truncation_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(len(re.findall(r'\btruncation_checks::run\(\);', source)), 1)
            self.assertIn('import truncation_checks;', source)
            if filename != 'tests/support/main.c3':
                self.assertEqual(source.count('native_truncation_checks::run();'), 1)
            else:
                self.assertEqual(source.count('truncation_probe_checks::run();'), 1)
        self.assertIn('tests/support/truncation_probe.c3', json.loads((ROOT/'config/targets.json').read_text())['portableCheckFiles'])
        focused = (ROOT/'tools/check-typography.ps1').read_text()
        self.assertIn('tests/unit/truncation.c3', focused)
        self.assertIn('tests/platform/windows/truncation.c3', focused)

    def test_v151_wrapped_truncation_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(len(re.findall(r'\bwrapped_truncation_checks::run\(\);', source)), 1)
            self.assertIn('import wrapped_truncation_checks;', source)
            if filename != 'tests/support/main.c3':
                self.assertEqual(source.count('native_wrap_truncate_checks::run();'), 1)
        focused = (ROOT/'tools/check-typography.ps1').read_text()
        self.assertIn('tests/unit/wrapped_truncation.c3', focused)
        self.assertIn('tests/platform/windows/wrapped_truncation.c3', focused)
        for source in (ROOT/'src/text/truncation').glob('*.c3'):
            source.read_bytes().decode('utf-8')

    def test_v152_responsive_overflow_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(len(re.findall(r'\btext_overflow_checks::run\(\);', source)), 1)
            if filename != 'tests/support/main.c3':
                self.assertEqual(source.count('native_overflow_checks::run();'), 1)
        focused = (ROOT/'tools/check-typography.ps1').read_text()
        self.assertIn('tests/unit/text_overflow.c3', focused)
        self.assertIn('tests/platform/windows/text_overflow.c3', focused)
        fixture = (ROOT/'tests/renderer/wrapped_pixels.c3').read_text()
        self.assertIn('.line_clamp(2)', fixture)
        self.assertIn('.text_overflow(overflow)', fixture)
        self.assertIn('overflow_styles', fixture)

    def test_v148_paragraph_checks(self):
        for filename in ['tests/unit/runner.c3', 'tests/support/main.c3', 'tests/renderer/typography.c3']:
            source = (ROOT/filename).read_text()
            self.assertEqual(len(re.findall(r'\bparagraph_checks::run\(\);', source)), 1)
            self.assertIn('import paragraph_checks;', source)
            if filename != 'tests/support/main.c3':
                self.assertEqual(len(re.findall(r'\bnative_paragraph_checks::run\(\);', source)), 1)
            else:
                self.assertEqual(len(re.findall(r'\bparagraph_probe_checks::run\(\);', source)), 1)
        self.assertIn('tests/support/paragraph_probe.c3', json.loads((ROOT/'config/targets.json').read_text())['portableCheckFiles'])
        fixture = (ROOT/'tests/renderer/wrapped_pixels.c3').read_text()
        self.assertIn('AB\\nAB', fixture)
        self.assertIn('phase_reference', fixture)
