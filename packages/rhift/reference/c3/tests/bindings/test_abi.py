"""tools/bindings/abi.py header parser (H.1 D11): a struct / union body the parser does not understand must be red,
never silently left without layout pins. Run by tools/check.ps1 (generators step):
`python -I -m unittest discover -s tests/bindings -t tests/bindings`.
"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'bindings'))
sys.dont_write_bytecode = True

import abi  # noqa: E402

BASE = '\n'.join([
    '#include <stdint.h>',
    'typedef struct RhiftDevice_T *RhiftDevice;',  # opaque handle: no body, never a struct to pin
    'typedef struct RhiftInstanceDesc { uint32_t struct_size; uint32_t flags; } RhiftInstanceDesc;',
    'typedef struct RhiftApiV1 { uint32_t struct_size; uint32_t version; } RhiftApiV1;',
    '/* a comment naming struct RhiftNotAStruct { is not a body */',
    '@EXTRA@',
    'RHIFT_IMPORT const RhiftApiV1 *rhift_get_api(uint32_t version);',
    abi.BEGIN, abi.END, '',
])


def header(extra: str = '') -> str:
    return BASE.replace('@EXTRA@', extra)


class StructCoverage(unittest.TestCase):
    def test_parsed_forms_accepted(self):
        h = abi.Header(header())
        self.assertEqual(set(h.structs), {'RhiftInstanceDesc', 'RhiftApiV1'})
        h = abi.Header(header('typedef struct RhiftExtent { uint32_t w; uint32_t h; } RhiftExtent;'))
        self.assertIn('RhiftExtent', h.structs)

    def test_unparsed_struct_forms_red(self):
        cases = {
            'no typedef': 'struct RhiftLoose { uint32_t a; };',
            'typedef with pointer alias': 'typedef struct RhiftTwo { uint32_t a; } RhiftTwo, *RhiftTwoPtr;',
            'anonymous typedef': 'typedef struct { uint32_t a; } RhiftAnon;',
            'nested body': 'typedef struct RhiftOuter { struct RhiftInner { uint32_t a; } inner; } RhiftOuter;',
            'union': 'typedef union RhiftU { uint32_t a; float b; } RhiftU;',
        }
        for label, extra in cases.items():
            with self.subTest(label), self.assertRaisesRegex(SystemExit, 'struct bodies|struct tag'):
                abi.Header(header(extra))

    def test_real_header_fully_parsed(self):
        h = abi.Header((ROOT / 'include' / 'rhift.h').read_text(encoding='utf-8'))
        self.assertGreaterEqual(len(h.structs), 46)


if __name__ == '__main__':
    unittest.main()
