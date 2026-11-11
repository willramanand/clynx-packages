"""Original TrueType fixtures reproduce exactly with valid whole-font checksums."""
import importlib.util
import struct
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class FontFixtures(unittest.TestCase):
    def test_original_reproducible_fonts(self):
        spec = importlib.util.spec_from_file_location('original_fonts', ROOT/'tools/fixtures/fonts.py')
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        for path, data in module.outputs().items():
            self.assertEqual(path.read_bytes(), data)
            self.assertEqual(module.checksum(data), 0xb1b0afba)
        self.assertNotEqual(module.font(600), module.font(900))

    def test_feature_fixture_layout_tables(self):
        data = (ROOT/'tests/data/fonts/original-features.ttf').read_bytes()
        count = struct.unpack_from('>H', data, 4)[0]
        tables = {}
        for i in range(count):
            tag, _, offset, length = struct.unpack_from('>4sIII', data, 12+i*16)
            tables[tag] = data[offset:offset+length]
        self.assertEqual(struct.unpack_from('>H', tables[b'maxp'], 4)[0], 5)
        self.assertEqual(struct.unpack_from('>H', tables[b'hmtx'], 16)[0], 900)
        gsub = tables[b'GSUB']
        version, script, feature, lookup = struct.unpack_from('>IHHH', gsub)
        self.assertEqual(version, 0x10000)
        self.assertEqual(struct.unpack_from('>H', gsub, script)[0], 2)
        self.assertEqual([gsub[script+2+i*6:script+6+i*6] for i in range(2)], [b'DFLT', b'latn'])
        self.assertEqual([gsub[feature+2+i*6:feature+6+i*6] for i in range(2)], [b'calt', b'ss01'])
        self.assertEqual(struct.unpack_from('>H', gsub, lookup)[0], 2)
        for i, original in enumerate([2, 3]):
            record = lookup+struct.unpack_from('>H', gsub, lookup+2+i*2)[0]
            kind, flags, subcount, sub = struct.unpack_from('>4H', gsub, record)
            self.assertEqual((kind, flags, subcount), (1, 0, 1))
            offset = record+sub
            fmt, coverage, glyphs, target = struct.unpack_from('>4H', gsub, offset)
            self.assertEqual((fmt, glyphs, target), (2, 1, 4))
            self.assertEqual(struct.unpack_from('>3H', gsub, offset+coverage), (1, 1, original))

    def test_ligature_fixture_layout(self):
        data = (ROOT/'tests/data/fonts/original-ligature.ttf').read_bytes()
        tables = {}
        for i in range(struct.unpack_from('>H', data, 4)[0]):
            tag, _, offset, length = struct.unpack_from('>4sIII', data, 12+i*16)
            tables[tag] = data[offset:offset+length]
        self.assertEqual(struct.unpack_from('>H', tables[b'hmtx'], 16)[0], 900)
        gsub = tables[b'GSUB']
        _, script, feature, lookup = struct.unpack_from('>IHHH', gsub)
        self.assertEqual(gsub[feature+2:feature+6], b'liga')
        record = lookup+struct.unpack_from('>H', gsub, lookup+2)[0]
        kind, flags, count, offset = struct.unpack_from('>4H', gsub, record)
        self.assertEqual((kind, flags, count), (4, 0, 1))
        sub = record+offset
        fmt, coverage, count, set_offset = struct.unpack_from('>4H', gsub, sub)
        self.assertEqual((fmt, count), (1, 1))
        self.assertEqual(struct.unpack_from('>3H', gsub, sub+coverage), (1, 1, 2))
        lig_set = sub+set_offset
        count, offset = struct.unpack_from('>2H', gsub, lig_set)
        self.assertEqual(count, 1)
        self.assertEqual(struct.unpack_from('>3H', gsub, lig_set+offset), (4, 2, 3))
