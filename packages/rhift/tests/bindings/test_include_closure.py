"""tools/bindings/include_closure.py (H.2c): every header a layout compile opened under the SDK root is pinned with
its sha256; a planted header that shadows a system one (Include/stdint.h) is red. Parsers: cl /showIncludes, gcc
dependency files. Run by tools/check.ps1 (generators step) with the other tests/bindings suites.
"""
from __future__ import annotations

import hashlib
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'bindings'))
sys.dont_write_bytecode = True

import include_closure as ic  # noqa: E402


class Closure(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name) / 'sdk'
        self.outside = Path(self.tmp.name) / 'msvc' / 'stdint.h'
        files = {'Include/vulkan/vulkan.h': b'#include "vulkan_core.h"\n',
                 'Include/vulkan/vulkan_core.h': b'/* core */\n'}
        for rel, data in files.items():
            (self.root / rel).parent.mkdir(parents=True, exist_ok=True)
            (self.root / rel).write_bytes(data)
        self.outside.parent.mkdir(parents=True)
        self.outside.write_bytes(b'/* system */\n')
        self.pins = {rel: hashlib.sha256(data).hexdigest() for rel, data in files.items()}
        self.core = [str(self.root / 'Include/vulkan/vulkan.h'), str(self.root / 'Include/vulkan/vulkan_core.h')]

    def tearDown(self):
        self.tmp.cleanup()

    def test_pinned_headers_and_system_headers_pass(self):
        opened, problems = ic.closure(self.core + [str(self.outside)], self.root, self.pins)
        self.assertEqual(problems, [])
        self.assertEqual(sorted(opened), sorted(self.pins))

    def test_planted_header_under_the_sdk_root_is_red(self):
        plant = self.root / 'Include' / 'stdint.h'
        plant.write_bytes(b'/* shadows <stdint.h> */\n')
        _, problems = ic.closure(self.core + [str(plant)], self.root, self.pins)
        self.assertEqual(len(problems), 1)
        self.assertIn('unpinned file under the SDK root opened', problems[0])
        self.assertIn('stdint.h', problems[0])

    def test_changed_pinned_header_is_red(self):
        (self.root / 'Include/vulkan/vulkan_core.h').write_bytes(b'/* core, edited */\n')
        _, problems = ic.closure(self.core, self.root, self.pins)
        self.assertEqual(len(problems), 1)
        self.assertIn('pinned file changed: Include/vulkan/vulkan_core.h', problems[0])

    def test_other_case_and_separators_still_match_on_windows(self):
        if sys.platform != 'win32':
            self.skipTest('case-insensitive paths: Windows only')
        odd = [p.upper().replace('/', '\\') for p in self.core]
        opened, problems = ic.closure(odd, self.root, self.pins)
        self.assertEqual(problems, [])
        self.assertEqual(len(opened), 2)


class Parsers(unittest.TestCase):
    def test_msvc_show_includes(self):
        text = ('layout_vulkan.c\n'
                'Note: including file: C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan.h\n'
                'Note: including file:  C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan_core.h\n'
                'C:\\x.c(1): warning C4000: not an include\n')
        self.assertEqual(ic.parse_msvc(text), ['C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan.h',
                                               'C:\\VulkanSDK\\1.4\\Include\\vulkan\\vulkan_core.h'])

    def test_make_depfile(self):
        text = ('layout_vulkan: /src/layout_vulkan.c /sdk/Include/vulkan/vulkan.h \\\n'
                ' /sdk/Include/vulkan/vulkan_core.h /usr/include/stdint.h \\\n'
                ' /odd\\ dir/x.h\n')
        self.assertEqual(ic.parse_make(text), ['/src/layout_vulkan.c', '/sdk/Include/vulkan/vulkan.h',
                                               '/sdk/Include/vulkan/vulkan_core.h', '/usr/include/stdint.h',
                                               '/odd dir/x.h'])

    def test_output_without_the_sdk_core_header_is_red(self):
        with tempfile.TemporaryDirectory() as t:
            deps = Path(t) / 'out.txt'
            deps.write_text('layout_vulkan.c\n', encoding='utf-8')
            with self.assertRaises(SystemExit) as cm:
                ic.main(['--root', t, '--format', 'msvc', str(deps)])
            self.assertIn('vulkan_core.h not among 0 parsed includes', str(cm.exception))


if __name__ == '__main__':
    unittest.main()
