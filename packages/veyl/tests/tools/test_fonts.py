"""Original TrueType fixtures reproduce exactly with valid whole-font checksums."""
import importlib.util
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
