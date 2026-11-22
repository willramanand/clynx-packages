"""tools/bindings/d3d12.py expand_macros (H.2c): integer #defines that call a function-like macro
(D3D12_DEFAULT_SHADER_4_COMPONENT_MAPPING) are generated + cl-checked, never hand-written. Run by tools/check.ps1
(generators step): `python -I -m unittest discover -s tests/bindings -t tests/bindings`.
"""
from __future__ import annotations

import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'bindings'))
sys.dont_write_bytecode = True

import d3d12  # noqa: E402
from gen_common import ExprError, eval_c_int  # noqa: E402

# As um/d3d12.h (continuations joined).
ENCODE = (['Src0', 'Src1', 'Src2', 'Src3'],
          '((((Src0)&D3D12_SHADER_COMPONENT_MAPPING_MASK)| (((Src1)&D3D12_SHADER_COMPONENT_MAPPING_MASK)'
          '<<D3D12_SHADER_COMPONENT_MAPPING_SHIFT)| (((Src2)&D3D12_SHADER_COMPONENT_MAPPING_MASK)'
          '<<(D3D12_SHADER_COMPONENT_MAPPING_SHIFT*2))| (((Src3)&D3D12_SHADER_COMPONENT_MAPPING_MASK)'
          '<<(D3D12_SHADER_COMPONENT_MAPPING_SHIFT*3))| D3D12_SHADER_COMPONENT_MAPPING_ALWAYS_SET_BIT_AVOIDING_ZEROMEM_MISTAKES))')
CONSTS = {'D3D12_SHADER_COMPONENT_MAPPING_MASK': 7, 'D3D12_SHADER_COMPONENT_MAPPING_SHIFT': 3,
          'D3D12_SHADER_COMPONENT_MAPPING_ALWAYS_SET_BIT_AVOIDING_ZEROMEM_MISTAKES': 1 << 12}


def value(expr: str, macros: dict) -> int:
    return eval_c_int(d3d12.expand_macros(expr, macros), CONSTS)


class ExpandMacros(unittest.TestCase):
    def test_default_shader_4_component_mapping(self):
        macros = {'D3D12_ENCODE_SHADER_4_COMPONENT_MAPPING': ENCODE}
        self.assertEqual(value('D3D12_ENCODE_SHADER_4_COMPONENT_MAPPING(0,1,2,3)', macros), 0x1688)
        self.assertEqual(value('D3D12_ENCODE_SHADER_4_COMPONENT_MAPPING(4, 5, 0, 1)', macros), 0x1000 | 4 | 5 << 3 | 1 << 9)

    def test_arguments_and_expansions_are_parenthesized(self):
        macros = {'D3D12_TWICE': (['a'], 'a*2'), 'D3D12_ADD': (['a', 'b'], 'a+b')}
        self.assertEqual(value('D3D12_TWICE(1+1)', macros), 4)
        self.assertEqual(value('D3D12_ADD(1, 2)*3', macros), 9)
        self.assertEqual(value('D3D12_TWICE(D3D12_ADD(1, (2)))', macros), 6)  # nested + inner parentheses

    def test_no_call_is_unchanged(self):
        self.assertEqual(d3d12.expand_macros('(1<<3)|D3D12_X', {'D3D12_TWICE': (['a'], 'a*2')}), '(1<<3)|D3D12_X')

    def test_unknown_call_stays_and_is_refused_by_eval(self):
        with self.assertRaises(ExprError):
            value('D3D12_UNKNOWN(1)', {})

    def test_argument_count_mismatch_is_red(self):
        with self.assertRaisesRegex(ExprError, 'argument'):
            d3d12.expand_macros('D3D12_TWICE(1, 2)', {'D3D12_TWICE': (['a'], 'a*2')})

    def test_unbalanced_call_is_red(self):
        with self.assertRaisesRegex(ExprError, 'unbalanced'):
            d3d12.expand_macros('D3D12_TWICE(1', {'D3D12_TWICE': (['a'], 'a*2')})

    def test_self_recursive_macro_is_bounded(self):
        with self.assertRaisesRegex(ExprError, 'deeper than'):
            d3d12.expand_macros('D3D12_R(1)', {'D3D12_R': (['a'], 'D3D12_R(a)')})


if __name__ == '__main__':
    unittest.main()
