"""Pinned dev-cache provisioning fixtures. No test uses network transport."""
import contextlib
import copy
import importlib.util
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest import mock

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('api_source_sync', ROOT / 'tools/sync-api-sources.py')
SYNC = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(SYNC)
COMMIT = 'f0d896f2c18a543335eb155f729d36b624695591'
REPOSITORY = 'zed-industries/zed'


class ApiSourceSync(unittest.TestCase):
    def fixture(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        root = Path(directory.name).resolve()
        data = {
            'crates/gpui/src/z.rs': b'// Copyright fixture; license preserved.\r\npub struct Z;\r\n',
            'crates/gpui/src/a.rs': b'pub struct A;\n// UTF8: \xc3\xa9\n',
        }
        entries = []
        for path, body in data.items():
            entries.append({'path': path, 'cache_path': '.local/gpui-pinned/' + path,
                            'sha256': SYNC.hashlib.sha256(body).hexdigest(), 'git_blob': SYNC.git_blob(body),
                            'line_count': len(body.splitlines())})
        index = {'schema_version': 1, 'repository': REPOSITORY, 'commit': COMMIT, 'sources': entries}
        (root / 'config').mkdir()
        self.write_index(root, index)
        calls = []

        def fetch(url):
            calls.append(url)
            expected = {SYNC.source_url(REPOSITORY, COMMIT, path): body for path, body in data.items()}
            self.assertIn(url, expected)
            return expected[url]

        return root, index, data, calls, fetch

    @staticmethod
    def write_index(root, index, filename=SYNC.INDEX):
        (root / filename).write_text(json.dumps(index), encoding='utf-8')

    @staticmethod
    def install(root, entry, body):
        path = root / entry['cache_path']
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(body)
        return path

    @staticmethod
    def tree(root):
        return {path.relative_to(root).as_posix(): ('directory' if path.is_dir() else path.read_bytes(), path.stat().st_mtime_ns)
                for path in root.rglob('*')}

    def test_success_preserves_bytes_and_does_not_refetch(self):
        root, index, data, calls, fetch = self.fixture()
        result = SYNC.sync(root, fetch=fetch)
        self.assertEqual(result, {'sources': 2, 'verified': 0, 'fetched': 2, 'repaired': 0})
        self.assertEqual(calls, [SYNC.source_url(REPOSITORY, COMMIT, path) for path in sorted(data)])
        for entry in index['sources']:
            self.assertEqual((root / entry['cache_path']).read_bytes(), data[entry['path']])
        before = self.tree(root)
        fetch = mock.Mock(side_effect=AssertionError('verified cache must not fetch'))
        self.assertEqual(SYNC.sync(root, fetch=fetch)['verified'], 2)
        fetch.assert_not_called()
        self.assertEqual(before, self.tree(root))

    def test_missing_check_is_offline_and_creates_nothing(self):
        root, _, _, _, _ = self.fixture()
        before = self.tree(root)
        fetch = mock.Mock(side_effect=AssertionError('offline check must not fetch'))
        with mock.patch.object(SYNC.Path, 'mkdir', side_effect=AssertionError('check must not mkdir')), \
                mock.patch.object(SYNC.tempfile, 'mkstemp', side_effect=AssertionError('check must not stage')), \
                mock.patch.object(SYNC.os, 'replace', side_effect=AssertionError('check must not publish')):
            with self.assertRaisesRegex(SYNC.SyncError, 'Missing pinned'):
                SYNC.sync(root, check=True, fetch=fetch)
        fetch.assert_not_called()
        self.assertEqual(before, self.tree(root))

    def test_present_check_is_offline_and_has_zero_writes(self):
        root, _, _, _, fetch = self.fixture()
        SYNC.sync(root, fetch=fetch)
        before = self.tree(root)
        with mock.patch.object(SYNC, 'fetch_bytes', side_effect=AssertionError('offline')), \
                mock.patch.object(SYNC.Path, 'write_bytes', side_effect=AssertionError('read-only')), \
                mock.patch.object(SYNC.Path, 'write_text', side_effect=AssertionError('read-only')), \
                mock.patch.object(SYNC.Path, 'mkdir', side_effect=AssertionError('read-only')), \
                mock.patch.object(SYNC.tempfile, 'mkstemp', side_effect=AssertionError('read-only')):
            self.assertEqual(SYNC.sync(root, check=True)['verified'], 2)
        self.assertEqual(before, self.tree(root))

    def test_drift_preflight_refuses_before_fetch_and_repair_is_explicit(self):
        root, index, data, calls, fetch = self.fixture()
        drifted = index['sources'][0]  # z sorts after the missing a entry.
        path = self.install(root, drifted, b'local altered bytes')
        before = self.tree(root)
        with self.assertRaisesRegex(SYNC.SyncError, 'explicit --repair'):
            SYNC.sync(root, fetch=fetch)
        self.assertFalse(calls)
        self.assertEqual(before, self.tree(root))
        with self.assertRaisesRegex(SYNC.SyncError, 'Missing pinned|drift'):
            SYNC.sync(root, check=True, fetch=fetch)
        self.assertFalse(calls)
        result = SYNC.sync(root, repair=True, fetch=fetch)
        self.assertEqual(result['repaired'], 1)
        self.assertEqual(result['fetched'], 2)
        self.assertEqual(path.read_bytes(), data[drifted['path']])

    def test_both_manifest_hashes_are_independently_required(self):
        for field, digest, message in [('sha256', '0' * 64, 'SHA256'), ('git_blob', '0' * 40, 'Git blob')]:
            with self.subTest(field=field):
                root, index, _, _, fetch = self.fixture()
                entry = next(entry for entry in index['sources'] if entry['path'].endswith('/a.rs'))
                entry[field] = digest
                self.write_index(root, index)
                before = self.tree(root)
                with self.assertRaisesRegex(SYNC.SyncError, message):
                    SYNC.sync(root, fetch=fetch)
                self.assertEqual(before, self.tree(root))

    def test_bad_download_leaves_existing_drift_untouched(self):
        root, index, _, _, _ = self.fixture()
        for entry in index['sources']:
            self.install(root, entry, b'drifted existing source')
        before = self.tree(root)
        with self.assertRaisesRegex(SYNC.SyncError, 'drift'):
            SYNC.sync(root, repair=True, fetch=lambda url: b'wrong download')
        self.assertEqual(before, self.tree(root))
        self.assertFalse(list(root.rglob('*.tmp')))

    def test_oversized_cache_can_be_repaired_without_reading_it(self):
        root, index, data, _, fetch = self.fixture()
        entry = index['sources'][0]
        path = self.install(root, entry, b'x' * 1024)
        with mock.patch.object(SYNC, 'MAX_SOURCE_BYTES', 128):
            with self.assertRaisesRegex(SYNC.SyncError, 'explicit --repair'):
                SYNC.sync(root, fetch=fetch)
            result = SYNC.sync(root, repair=True, fetch=fetch)
        self.assertEqual(result['repaired'], 1)
        self.assertEqual(path.read_bytes(), data[entry['path']])

    def test_nonbyte_or_oversized_download_never_creates_cache(self):
        for body in ('not bytes', b'x' * 129):
            with self.subTest(body_type=type(body)):
                root, _, _, _, _ = self.fixture()
                before = self.tree(root)
                with mock.patch.object(SYNC, 'MAX_SOURCE_BYTES', 128):
                    with self.assertRaisesRegex(SYNC.SyncError, 'bounded source bytes'):
                        SYNC.sync(root, fetch=lambda url: body)
                self.assertEqual(before, self.tree(root))

    def test_atomic_replace_failure_preserves_file_and_removes_scratch(self):
        root, index, _, _, fetch = self.fixture()
        entry = next(entry for entry in index['sources'] if entry['path'].endswith('/a.rs'))
        path = self.install(root, entry, b'drift')
        with mock.patch.object(SYNC.os, 'replace', side_effect=OSError('fixture publish failure')):
            with self.assertRaisesRegex(SYNC.SyncError, 'Cannot publish'):
                SYNC.sync(root, repair=True, fetch=fetch)
        self.assertEqual(path.read_bytes(), b'drift')
        self.assertFalse(list(root.rglob('*.tmp')))

    def test_stream_open_failure_closes_descriptor_and_removes_scratch(self):
        root, _, _, _, fetch = self.fixture()
        with mock.patch.object(SYNC.os, 'fdopen', side_effect=OSError('fixture stream failure')):
            with self.assertRaisesRegex(SYNC.SyncError, 'Cannot publish'):
                SYNC.sync(root, fetch=fetch)
        self.assertFalse(list(root.rglob('*.tmp')))

    def test_invalid_manifest_identities(self):
        changes = [
            ('schema_version', 2), ('schema_version', True), ('repository', 'https://github.com/owner/repo'),
            ('repository', '../repo'), ('repository', 'owner/..'), ('repository', 'owner/repo?query'),
            ('commit', 'main'), ('commit', 'A' * 40), ('sources', []), ('sources', None),
        ]
        for key, value in changes:
            with self.subTest(key=key, value=value):
                root, index, _, _, fetch = self.fixture()
                index[key] = value
                self.write_index(root, index)
                with self.assertRaises(SYNC.SyncError):
                    SYNC.sync(root, fetch=fetch)
        root, index, _, _, fetch = self.fixture()
        index['schema'] = 1; index['schema_version'] = True
        self.write_index(root, index)
        with self.assertRaisesRegex(SYNC.SyncError, 'schema'):
            SYNC.sync(root, fetch=fetch)

    def test_invalid_hash_shape_duplicate_rows_and_aliases(self):
        for field, value in [('sha256', 'abc'), ('git_blob', 'g' * 40), ('line_count', -1), ('line_count', True)]:
            with self.subTest(field=field):
                root, index, _, _, fetch = self.fixture()
                index['sources'][0][field] = value
                self.write_index(root, index)
                with self.assertRaises(SYNC.SyncError):
                    SYNC.sync(root, fetch=fetch)
        for field in ('path', 'cache_path'):
            root, index, _, _, fetch = self.fixture()
            duplicate = copy.deepcopy(index['sources'][0])
            duplicate[field] = duplicate[field].upper()
            if field == 'path':
                duplicate['cache_path'] += '.other'
            else:
                duplicate['path'] += '.other'
            index['sources'].append(duplicate)
            self.write_index(root, index)
            with self.assertRaises(SYNC.SyncError):
                SYNC.sync(root, fetch=fetch)

    def test_invalid_source_cache_and_index_paths(self):
        invalid = ['../outside.rs', '/absolute.rs', 'C:/outside.rs', 'C:relative.rs', '\\\\server\\file.rs',
                   'a\\b.rs', 'a/../b.rs', 'a/./b.rs', 'a//b.rs', 'a/CON.rs', 'a/b. ',
                   'https://example.com/source.rs', 'file:///source.rs', 'a.rs?query', 'a.rs#fragment', 'a\0.rs']
        for field in ('path', 'cache_path'):
            for value in invalid:
                with self.subTest(field=field, value=value):
                    root, index, _, _, fetch = self.fixture()
                    index['sources'][0][field] = value
                    self.write_index(root, index)
                    with self.assertRaises(SYNC.SyncError):
                        SYNC.sync(root, fetch=fetch)
        root, index, _, _, fetch = self.fixture()
        index['sources'][0]['cache_path'] = 'README.md'
        self.write_index(root, index)
        with self.assertRaisesRegex(SYNC.SyncError, 'ignored .local'):
            SYNC.sync(root, fetch=fetch)
        with self.assertRaises(SYNC.SyncError):
            SYNC.sync(root, index='../outside.json', fetch=fetch)

    def test_symlink_or_junction_components_are_rejected_before_fetch(self):
        root, _, _, calls, fetch = self.fixture()
        with mock.patch.object(SYNC.Path, 'is_symlink', autospec=True, side_effect=lambda path: path == root / '.local'):
            with self.assertRaisesRegex(SYNC.SyncError, 'symlinks'):
                SYNC.sync(root, fetch=fetch)
        self.assertFalse(calls)
        if hasattr(Path, 'is_junction'):
            with mock.patch.object(SYNC.Path, 'is_junction', autospec=True, side_effect=lambda path: path == root / 'crates'):
                with self.assertRaisesRegex(SYNC.SyncError, 'junctions'):
                    SYNC.sync(root, fetch=fetch)
        self.assertFalse(calls)

    def test_real_symlink_escape_rejects_without_touching_outside(self):
        root, _, _, calls, fetch = self.fixture()
        with tempfile.TemporaryDirectory() as directory:
            outside = Path(directory)
            try:
                (root / '.local').symlink_to(outside, target_is_directory=True)
            except OSError:
                self.skipTest('This host does not permit creating symlinks; deterministic link guards tested separately')
            with self.assertRaisesRegex(SYNC.SyncError, 'symlinks'):
                SYNC.sync(root, fetch=fetch)
            self.assertFalse(calls)
            self.assertFalse(list(outside.iterdir()))

    def test_rejects_nonpinned_urls_schemes_and_redirects_without_network(self):
        urls = ['http://raw.githubusercontent.com/owner/repo/' + COMMIT + '/a.rs',
                'https://example.com/owner/repo/' + COMMIT + '/a.rs',
                'https://raw.githubusercontent.com/owner/repo/main/a.rs',
                'https://raw.githubusercontent.com/owner/repo/' + COMMIT + '/a.rs?query',
                'https://raw.githubusercontent.com/owner/repo/' + COMMIT + '/%2e%2e/a.rs',
                'file:///tmp/source.rs']
        with mock.patch.object(SYNC, 'build_opener', side_effect=AssertionError('invalid URL reached transport')):
            for url in urls:
                with self.subTest(url=url), self.assertRaises(SYNC.SyncError):
                    SYNC.fetch_bytes(url)
        with self.assertRaisesRegex(SYNC.SyncError, 'redirect'):
            SYNC.NoRedirect().redirect_request(None, None, 302, '', {}, 'https://example.com')

    def test_duplicate_json_keys_and_index_cache_alias_reject(self):
        root, index, _, _, fetch = self.fixture()
        path = root / SYNC.INDEX
        path.write_text('{"schema_version":1,"schema_version":2}', encoding='utf-8')
        with self.assertRaisesRegex(SYNC.SyncError, 'Duplicate JSON'):
            SYNC.sync(root, fetch=fetch)
        (root / '.local').mkdir()
        index['sources'][0]['cache_path'] = '.local/index.json'
        self.write_index(root, index, '.local/index.json')
        with self.assertRaisesRegex(SYNC.SyncError, 'source index'):
            SYNC.sync(root, index='.local/index.json', fetch=fetch)

    def test_root_index_cli_and_conflicting_modes(self):
        root, index, _, _, fetch = self.fixture()
        self.write_index(root, index, 'config/fixture.json')
        SYNC.sync(root, index='config/fixture.json', fetch=fetch)
        with contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(SYNC.main(['--root', str(root), '--index', 'config/fixture.json', '--check']), 0)
        self.assertIn('2 verified, 0 fetched', output.getvalue())
        with self.assertRaisesRegex(SYNC.SyncError, 'cannot be combined'):
            SYNC.sync(root, check=True, repair=True, fetch=fetch)


if __name__ == '__main__':
    unittest.main()
