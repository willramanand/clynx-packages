"""Original TrueType fixtures reproduce exactly with valid whole-font checksums."""
import importlib.util
import struct
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]


class FontFixtures(unittest.TestCase):
    def test_bold_collection_style_fixture(self):
        data = (ROOT/'tests/data/fonts/original-bold.ttf').read_bytes()
        tables = {}
        for i in range(struct.unpack_from('>H', data, 4)[0]):
            tag, _, offset, length = struct.unpack_from('>4sIII', data, 12+i*16)
            tables[tag] = data[offset:offset+length]
        self.assertEqual(struct.unpack_from('>H', tables[b'OS/2'], 4)[0], 700)
        self.assertEqual(struct.unpack_from('>H', tables[b'OS/2'], 62)[0], 32)
        self.assertEqual(struct.unpack_from('>H', tables[b'head'], 44)[0], 1)
        self.assertEqual(struct.unpack_from('>H', tables[b'hmtx'], 8)[0], 900)
        names = tables[b'name']
        count, strings = struct.unpack_from('>HH', names, 2)
        decoded = {}
        for i in range(count):
            _, _, _, ident, length, offset = struct.unpack_from('>6H', names, 6+i*12)
            decoded[ident] = names[strings+offset:strings+offset+length].decode('utf-16-be')
        self.assertEqual(decoded[1], 'GPUI-C3-TestFont')
        self.assertEqual((decoded[2], decoded[17]), ('Bold', 'Bold'))

    def test_metric_fixture_explicit_em_ch_geometry(self):
        data = (ROOT/'tests/data/fonts/original-metrics.ttf').read_bytes()
        tables = {}
        for i in range(struct.unpack_from('>H', data, 4)[0]):
            tag, _, offset, length = struct.unpack_from('>4sIII', data, 12+i*16)
            tables[tag] = data[offset:offset+length]
        self.assertEqual(struct.unpack_from('>H', tables[b'maxp'], 4)[0], 6)
        self.assertEqual(struct.unpack_from('>4h', tables[b'head'], 36), (50, 0, 950, 700))
        self.assertEqual(struct.unpack_from('>H', tables[b'OS/2'])[0], 2)
        self.assertEqual(struct.unpack_from('>hh', tables[b'OS/2'], 86), (500, 700))
        self.assertEqual(struct.unpack_from('>4H', tables[b'hmtx'], 16), (500, 50, 1000, 50))
        self.assertEqual(struct.unpack_from('>6h', tables[b'cmap'], 12+40), (-31, -44, -63, -63, -104, 1))

    def test_sparse_fallback_fixture_coverage(self):
        for name, expected, advance in [
            ('original-only-a.ttf', (2, 0), 600),
            ('original-only-b.ttf', (0, 3), 900),
            ('original-only-b-narrow.ttf', (0, 3), 600),
        ]:
            data = (ROOT/'tests/data/fonts'/name).read_bytes()
            tables = {}
            for i in range(struct.unpack_from('>H', data, 4)[0]):
                tag, _, offset, length = struct.unpack_from('>4sIII', data, 12+i*16)
                tables[tag] = data[offset:offset+length]
            self.assertEqual(struct.unpack_from('>H', tables[b'cmap'], 12)[0], 4)
            delta = struct.unpack_from('>4h', tables[b'cmap'], 12+32)
            self.assertEqual(((65+delta[1]) & 65535, (66+delta[2]) & 65535), expected)
            self.assertEqual(struct.unpack_from('>H', tables[b'hmtx'], 12)[0], advance)

    def test_color_fixture_palette_and_ordered_layers(self):
        data = (ROOT/'tests/data/fonts/original-color.ttf').read_bytes()
        tables = {}
        for i in range(struct.unpack_from('>H', data, 4)[0]):
            tag, _, offset, length = struct.unpack_from('>4sIII', data, 12+i*16)
            tables[tag] = data[offset:offset+length]
        self.assertEqual(struct.unpack_from('>H', tables[b'maxp'], 4)[0], 11)
        self.assertEqual(struct.unpack_from('>4h', tables[b'head'], 36), (0, 0, 900, 700))
        version, bases, base_offset, layer_offset, count = struct.unpack_from('>HHIIH', tables[b'COLR'])
        self.assertEqual((version, bases, count), (0, 2, 6))
        self.assertEqual(struct.unpack_from('>6H', tables[b'COLR'], base_offset), (2, 0, 3, 4, 3, 3))
        self.assertEqual(struct.unpack_from('>12H', tables[b'COLR'], layer_offset), (5, 0, 6, 1, 7, 65535, 8, 0, 9, 1, 10, 65535))
        version, entries, palettes, records, offset = struct.unpack_from('>4HI', tables[b'CPAL'])
        self.assertEqual((version, entries, palettes, records, offset), (0, 2, 2, 4, 16))
        self.assertEqual(struct.unpack_from('>2H', tables[b'CPAL'], 12), (0, 2))
        self.assertEqual(tables[b'CPAL'][offset+3::4], bytes([255, 128, 192, 255]))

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
