"""Focused lexical inventory, pin integrity, determinism and reviewed-map checks."""
import importlib.util
import json
from pathlib import Path
import tempfile
import unittest

ROOT = Path(__file__).resolve().parents[2]
SPEC = importlib.util.spec_from_file_location('public_api_inventory', ROOT / 'tools/audit-public-api.py')
AUDIT = importlib.util.module_from_spec(SPEC)
SPEC.loader.exec_module(AUDIT)
COMMIT = 'f0d896f2c18a543335eb155f729d36b624695591'
REPOSITORY = 'zed-industries/zed'
ROOT_SOURCE = '''
mod text_system;
#[cfg(feature = "fixture-condition")]
pub mod conditional_file;
pub use text_system::*;
pub use foreign_crate::{Thing, nested::*};
pub mod public_inline {
    pub trait Contract {
        type Output;
        const LIMIT: usize;
        fn implicit(&self) -> Self::Output;
        fn default_method(&self) { let ignored = "pub fn fake_trait() {}"; }
    }
    struct Private;
    impl Private { pub fn visible_spelling_but_private_owner() {} }
    pub(crate) struct Restricted;
    impl Restricted { pub fn hidden_owner() {} }
    pub struct Public;
    impl Public {
        pub(crate) fn crate_only() {}
        pub fn ordinary() {}
        fn private_method() {}
    }
}
mod not_exported { pub struct Unreachable; impl Unreachable { pub fn mystery() {} } }
mod named_only { pub struct Named; impl Named { pub fn named_export() {} } }
pub use named_only::Named as Alias;
unsafe extern "C" { pub fn foreign_function(value: u32) -> u32; }
#[cfg(target_os = "windows")]
pub fn repeated() {}
#[cfg(target_os = "linux")]
pub fn repeated() {}
macro_rules! generate { () => { pub fn fake_macro() {} } }
generate!();
pub fn literals() {
    // pub fn fake_comment() {}
    /* outer /* pub fn fake_nested_comment() {} */ nested */
    let raw = br###"pub fn fake_raw() { /* not comment */ }"###;
    let text = "pub fn fake_string() {}";
    let character = 'x';
}
'''
TEXT_SOURCE = '''
pub struct TextSystem<'a, T> { pub family: &'a T, pub value: Vec<(u8, u8)> }
impl<'a, T: Iterator<Item = Vec<Vec<u8>>>> TextSystem<'a, T> {
    pub fn font_id(&self, name: &'a str) -> u32 { 0 }
    pub async unsafe fn layout_line(&self) -> u32 { 0 }
}
impl<'a, T> Clone for TextSystem<'a, T> {
    fn clone(&self) -> Self { todo!() }
}
'''


class PublicApiInventory(unittest.TestCase):
    def fixture(self, directory):
        root = Path(directory)
        sources = []
        for filename, content in [('gpui.rs', ROOT_SOURCE), ('text_system.rs', TEXT_SOURCE), ('conditional_file.rs', 'pub struct Conditional; impl Conditional { pub fn gated() {} }')]:
            upstream = 'crates/gpui/src/' + filename
            cache = '.local/gpui-pinned/' + upstream
            path = root / cache
            path.parent.mkdir(parents=True, exist_ok=True)
            data = content.encode('utf-8')
            path.write_bytes(data)
            sources.append({'path': upstream, 'cache_path': cache, 'sha256': AUDIT.hashlib.sha256(data).hexdigest(), 'git_blob': AUDIT.git_blob(data)})
        index = {'schema': 1, 'repository': REPOSITORY, 'commit': COMMIT, 'sources': sources,
                 'unresolved_external_exports': [{'name': 'foreign_crate', 'reason': 'external fixture'}]}
        parity = {'schema': 1, 'repository': REPOSITORY, 'commit': COMMIT, 'mappings': []}
        (root / 'config').mkdir()
        self.write_json(root / AUDIT.INDEX, index)
        self.write_json(root / AUDIT.PARITY, parity)
        (root / 'src').mkdir()
        (root / 'src/implementation.c3').write_text('module text;\n', encoding='utf-8')
        (root / 'evidence.md').write_text('Fixture checked behavior; remaining work explicit.\n', encoding='utf-8')
        return root, index, parity

    @staticmethod
    def write_json(path, value):
        path.write_text(json.dumps(value), encoding='utf-8')

    def test_comments_literals_lifetimes_generics_and_trait_members(self):
        with tempfile.TemporaryDirectory() as directory:
            root, _, _ = self.fixture(directory)
            data = AUDIT.inventory(root)
            names = {item['name'] for item in data['items']}
            self.assertFalse(any(name.startswith('fake_') for name in names))
            self.assertTrue({'font_id', 'layout_line', 'implicit', 'Output', 'LIMIT', 'default_method'} <= names)
            self.assertIn('foreign_function', names)
            method = next(item for item in data['items'] if item['name'] == 'font_id')
            self.assertEqual(method['owner'], 'TextSystem')
            self.assertTrue(method['review_eligible'])
            trait = next(item for item in data['items'] if item['name'] == 'implicit')
            self.assertEqual(trait['visibility'], 'implicit_trait')
            self.assertTrue(trait['review_eligible'])
            self.assertTrue(any(item.get('name') == 'clone' and item['reason'] == 'trait_impl_member_not_independent_api' for item in data['skipped']))
            self.assertTrue(any(item['category'] == 'macro_generated_api' for item in data['unresolved']))

    def test_private_owner_restricted_visibility_and_unresolved_exports(self):
        with tempfile.TemporaryDirectory() as directory:
            root, _, _ = self.fixture(directory)
            data = AUDIT.inventory(root)
            by_name = {item['name']: item for item in data['items']}
            for name in ('visible_spelling_but_private_owner', 'hidden_owner', 'crate_only'):
                self.assertFalse(by_name[name]['review_eligible'])
                self.assertEqual(by_name[name]['reachability']['state'], 'inaccessible')
            self.assertFalse(by_name['mystery']['review_eligible'])
            self.assertEqual(by_name['mystery']['reachability']['state'], 'unresolved')
            self.assertTrue(by_name['ordinary']['review_eligible'])
            self.assertTrue(by_name['named_export']['review_eligible'])
            self.assertTrue(any('fixture-condition' in condition for condition in by_name['gated']['cfg_context']))
            self.assertEqual(data['coverage_percentage'], None)
            self.assertTrue(data['root_reexports'])
            self.assertTrue(any(item['category'] == 'external_or_unresolved_reexport' for item in data['unresolved']))
            self.assertEqual(data['unresolved_external_exports'][0]['name'], 'foreign_crate')

    def test_cfg_duplicate_ids_and_determinism_check_has_no_writes(self):
        with tempfile.TemporaryDirectory() as directory:
            root, _, _ = self.fixture(directory)
            data = AUDIT.update(root)
            repeated = [item for item in data['items'] if item['name'] == 'repeated']
            self.assertEqual(len(repeated), 2)
            self.assertEqual(len({item['id'] for item in repeated}), 2)
            self.assertTrue(all(item['cfg_context'] and '@' in item['id'] for item in repeated))
            before = {p.relative_to(root): (p.read_bytes(), p.stat().st_mtime_ns) for p in root.rglob('*') if p.is_file()}
            AUDIT.update(root, check=True)
            after = {p.relative_to(root): (p.read_bytes(), p.stat().st_mtime_ns) for p in root.rglob('*') if p.is_file()}
            self.assertEqual(before, after)
            AUDIT.update(root)
            self.assertEqual(before[AUDIT.JSON_OUTPUT][0], (root / AUDIT.JSON_OUTPUT).read_bytes())
            self.assertEqual(before[AUDIT.MD_OUTPUT][0], (root / AUDIT.MD_OUTPUT).read_bytes())
            (root / AUDIT.MD_OUTPUT).write_text('drift', encoding='utf-8')
            with self.assertRaisesRegex(ValueError, 'inventory differs'):
                AUDIT.update(root, check=True)
            self.assertEqual((root / AUDIT.MD_OUTPUT).read_text(), 'drift')

    def test_missing_cache_sha256_and_independent_git_blob_drift(self):
        with tempfile.TemporaryDirectory() as directory:
            root, index, _ = self.fixture(directory)
            cache = root / index['sources'][0]['cache_path']
            original = cache.read_bytes()
            cache.unlink()
            with self.assertRaisesRegex(ValueError, 'Missing pinned source cache'):
                AUDIT.inventory(root)
            cache.write_bytes(original + b'\n')
            with self.assertRaisesRegex(ValueError, 'SHA256 drift'):
                AUDIT.inventory(root)
            index['sources'][0]['sha256'] = AUDIT.hashlib.sha256(cache.read_bytes()).hexdigest()
            self.write_json(root / AUDIT.INDEX, index)
            with self.assertRaisesRegex(ValueError, 'Git blob drift'):
                AUDIT.inventory(root)

    def test_status_never_inferred_from_name_and_review_requires_references(self):
        with tempfile.TemporaryDirectory() as directory:
            root, _, parity = self.fixture(directory)
            data = AUDIT.inventory(root)
            self.assertTrue(all(item['status'] == 'unreviewed' for item in data['items']))
            item = next(item for item in data['items'] if item['name'] == 'font_id')
            mapping = {'id': item['id'], 'status': 'partial', 'reason': 'Checked C3 value mapping; full upstream facade remains.',
                       'implementation': [{'path': 'src/implementation.c3', 'detail': 'Fixture public service'}],
                       'evidence': [{'path': 'evidence.md', 'detail': 'Fixture ownership and value checks'}]}
            parity['mappings'] = [mapping]
            self.write_json(root / AUDIT.PARITY, parity)
            reviewed = AUDIT.inventory(root)
            self.assertEqual(reviewed['summary']['reviewed_items'], 1)
            self.assertEqual(next(row for row in reviewed['items'] if row['id'] == item['id'])['status'], 'partial')
            mapping['implementation'] = []
            self.write_json(root / AUDIT.PARITY, parity)
            with self.assertRaisesRegex(ValueError, 'implementation/evidence'):
                AUDIT.inventory(root)

    def test_rejects_unknown_duplicate_private_and_stale_map(self):
        with tempfile.TemporaryDirectory() as directory:
            root, _, parity = self.fixture(directory)
            data = AUDIT.inventory(root)
            item = next(item for item in data['items'] if item['name'] == 'hidden_owner')
            mapping = {'id': item['id'], 'status': 'partial', 'reason': 'Cannot claim private-owner API.',
                       'implementation': [{'path': 'src/implementation.c3', 'detail': 'Fixture'}],
                       'evidence': [{'path': 'evidence.md', 'detail': 'Fixture'}]}
            parity['mappings'] = [mapping]
            self.write_json(root / AUDIT.PARITY, parity)
            with self.assertRaisesRegex(ValueError, 'inaccessible/unresolved'):
                AUDIT.inventory(root)
            mapping['id'] = 'unknown'
            self.write_json(root / AUDIT.PARITY, parity)
            with self.assertRaisesRegex(ValueError, 'Unknown/stale'):
                AUDIT.inventory(root)
            mapping['id'] = next(item['id'] for item in data['items'] if item['name'] == 'font_id')
            parity['mappings'].append(dict(mapping))
            self.write_json(root / AUDIT.PARITY, parity)
            with self.assertRaisesRegex(ValueError, 'Duplicate parity'):
                AUDIT.inventory(root)
            parity['commit'] = '0' * 40
            self.write_json(root / AUDIT.PARITY, parity)
            with self.assertRaisesRegex(ValueError, 'commit does not match'):
                AUDIT.inventory(root)

    def test_source_line_numbers_and_named_type_reexport(self):
        source = '/* one\n /* nested */\n*/\npub struct A;\nimpl A { pub fn m() {} }\n'
        scan = AUDIT.Scanner('crates/gpui/src/gpui.rs', source)
        scan.scope(0, len(scan.tokens))
        self.assertEqual(next(item['source']['line'] for item in scan.items if item['name'] == 'A'), 4)
        self.assertEqual(next(item['source']['line'] for item in scan.items if item['name'] == 'm'), 5)
        routes = AUDIT.use_paths(AUDIT.lex('crate::private::{A as PublicA, inner::{B, C}, self}'))
        self.assertEqual(routes, [('crate', 'private', 'A'), ('crate', 'private', 'inner', 'B'), ('crate', 'private', 'inner', 'C'), ('crate', 'private')])

    def test_schema_versions_and_cache_path_escape(self):
        with tempfile.TemporaryDirectory() as directory:
            root, index, _ = self.fixture(directory)
            index['schema_version'] = index.pop('schema')
            self.write_json(root / AUDIT.INDEX, index)
            self.assertTrue(AUDIT.inventory(root)['items'])
            index['schema'] = 2
            self.write_json(root / AUDIT.INDEX, index)
            with self.assertRaisesRegex(ValueError, 'Unsupported pinned source-index'):
                AUDIT.inventory(root)
            index.pop('schema')
            index['sources'][0]['cache_path'] = '../outside.rs'
            self.write_json(root / AUDIT.INDEX, index)
            with self.assertRaisesRegex(ValueError, 'escapes repository root'):
                AUDIT.inventory(root)


if __name__ == '__main__':
    unittest.main()
