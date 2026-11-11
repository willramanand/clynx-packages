"""Deterministic, bounded forwarding generation; handwritten logic is preserved."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('context_facade_generator', ROOT / 'tools/generate-context-facade.py')
GEN = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(GEN)


class ContextFacadeGeneration(unittest.TestCase):
    def test_repository_is_current(self):
        GEN.update(ROOT, check=True)

    def test_deterministic_and_preserves_handwritten_code(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            (root / GEN.MANIFEST).parent.mkdir(parents=True)
            (root / GEN.OUTPUT).parent.mkdir(parents=True)
            (root / GEN.MANIFEST).write_bytes((ROOT / GEN.MANIFEST).read_bytes())
            original = 'handwritten before\n' + GEN.BEGIN + 'stale\n' + GEN.END + '\nhandwritten after\n'
            output = root / GEN.OUTPUT
            output.write_text(original, encoding='utf-8')
            with self.assertRaisesRegex(ValueError, 'differs'):
                GEN.update(root, check=True)
            self.assertEqual(output.read_text(encoding='utf-8'), original)
            GEN.update(root)
            first = output.read_bytes()
            GEN.update(root)
            GEN.update(root, check=True)
            self.assertEqual(first, output.read_bytes())
            self.assertTrue(first.startswith(b'handwritten before\n'))
            self.assertTrue(first.endswith(b'\nhandwritten after\n'))

    def test_rejects_ownership_targets_and_duplicate_names(self):
        manifest = json.loads((ROOT / GEN.MANIFEST).read_text(encoding='utf-8'))
        manifest['forwarders'][0]['target'] = 'adopt'
        with self.assertRaisesRegex(ValueError, 'simple Store'):
            GEN.render(manifest)
        manifest['forwarders'][0]['target'] = 'new'
        manifest['forwarders'].append(manifest['forwarders'][0])
        with self.assertRaisesRegex(ValueError, 'Duplicate'):
            GEN.render(manifest)


if __name__ == '__main__':
    unittest.main()
