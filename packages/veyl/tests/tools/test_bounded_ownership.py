"""The explicit pool must retain every checked-lease branch of the default pool."""
from pathlib import Path
import unittest
ROOT = Path(__file__).resolve().parents[2]
class BoundedOwnership(unittest.TestCase):
    def test_v284_explicit_pool_algorithm_matches_default(self):
        default = (ROOT/'src/core/ownership.c3').read_text(encoding='utf-8')
        explicit = (ROOT/'src/core/bounded_ownership.c3').read_text(encoding='utf-8')
        marker = 'ulong next_registry_identity'
        self.assertEqual(default[default.index(marker):], explicit[explicit.index(marker):])
        self.assertIn('const OBJECT_CAPACITY = 64;', default)
        self.assertIn('const LEASE_CAPACITY = 256;', default)
