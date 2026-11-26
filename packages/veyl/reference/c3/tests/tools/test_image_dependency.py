"""Keep the bounded codec dependency and notice graph reproducible."""
import hashlib,json,tomllib,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
class ImageDependency(unittest.TestCase):
    def test_exact_locked_codec_graph_and_preserved_notices(self):
        pin=json.loads((ROOT/'native/image/pin.json').read_text())
        manifest=tomllib.loads((ROOT/'native/image/Cargo.toml').read_text())
        locked=tomllib.loads((ROOT/'native/image/Cargo.lock').read_text())['package']
        expected={'gif':'0.14.2','image-webp':'0.2.4','weezl':'0.1.12','byteorder-lite':'0.1.0','quick-error':'2.0.1'}
        self.assertEqual({p['name']:p['version'] for p in pin['compiled_registry_packages']},expected)
        self.assertEqual({p['name']:p['version'] for p in locked if 'source' in p},expected)
        for package in pin['compiled_registry_packages']:
            match=next(p for p in locked if p['name']==package['name'])
            self.assertEqual(match['checksum'],package['checksum'])
            version=manifest['dependencies'][package['name']]
            self.assertEqual(version['version'] if isinstance(version,dict) else version,'='+package['version'])
            self.assertTrue(package['notices'])
            for notice in package['notices']:
                self.assertEqual(hashlib.sha256((ROOT/notice['path']).read_bytes()).hexdigest(),notice['sha256'])
        self.assertFalse(manifest['dependencies']['gif']['default-features'])
    def test_codec_abi_stays_private(self):
        source=(ROOT/'src/assets/codec.c3').read_text()
        self.assertIn('module image::codec @private;',source)
        public=(ROOT/'src/assets/animation.c3').read_text()
        self.assertNotIn('extern fn',public)
        self.assertNotIn('void*',public)
if __name__=='__main__':unittest.main()
