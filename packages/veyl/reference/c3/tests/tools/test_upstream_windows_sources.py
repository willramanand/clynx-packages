"""Pinned upstream gpui_windows reference index: valid, same commit as the API index, no network."""
import importlib.util
import json
from pathlib import Path
import shutil
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('api_source_sync', ROOT / 'tools/sync-api-sources.py')
SYNC = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SYNC)
INDEX = 'config/upstream-windows-sources.json'


class UpstreamWindowsSources(unittest.TestCase):
    def test_index_loads_and_matches_api_index_commit(self):
        # Validate in a scratch root: worktrees may junction .local, which the loader rejects.
        with tempfile.TemporaryDirectory() as scratch:
            (Path(scratch) / 'config').mkdir()
            shutil.copyfile(ROOT / INDEX, Path(scratch) / INDEX)
            repository, commit, entries = SYNC.load_index(Path(scratch).resolve(), INDEX)
        api = json.loads((ROOT / 'config/upstream-api-sources.json').read_text(encoding='utf-8'))
        self.assertEqual((repository, commit), (api['repository'], api['commit']))
        paths = {entry['path'] for entry in entries}
        for name in ('window.rs', 'events.rs', 'platform.rs', 'directx_renderer.rs', 'dispatcher.rs', 'shaders.hlsl'):
            self.assertIn('crates/gpui_windows/src/' + name, paths)
        # Upstream attribution travels with the reference sources.
        self.assertIn('LICENSE-APACHE', paths)
        for entry in entries:
            self.assertEqual(entry['cache_path'], '.local/gpui-pinned/' + entry['path'])

    def test_windows_sources_stay_out_of_public_api_inventory(self):
        api = json.loads((ROOT / 'config/upstream-api-sources.json').read_text(encoding='utf-8'))
        self.assertFalse(any(row['path'].startswith('crates/gpui_windows/') for row in api['sources']))


if __name__ == '__main__':
    unittest.main()
