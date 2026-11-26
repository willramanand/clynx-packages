"""Keep the vendored stdx library byte-exact with its recorded provenance."""
import hashlib,json,re,shutil,subprocess,unittest
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
STDX=ROOT/'third_party/stdx'
STDX_SOURCE=Path('C:/repos/stdx')
def git_blob(data):return hashlib.sha1(b'blob %d\0'%len(data)+data).hexdigest()
class StdxVendor(unittest.TestCase):
    def setUp(self):
        self.provenance=json.loads((STDX/'provenance.json').read_text(encoding='utf-8'))
    def test_provenance_pins_commit_and_notes_missing_license(self):
        self.assertRegex(self.provenance['commit'],r'\A[0-9a-f]{40}\Z')
        self.assertEqual(self.provenance['source_repository'],'https://github.com/willramanand/c3-stdx')
        self.assertIn('no LICENSE file yet',self.provenance['note'])
        self.assertIn('D5',self.provenance['note'])
    def test_every_vendored_file_matches_recorded_hashes(self):
        recorded={entry['path']:entry for entry in self.provenance['files']}
        actual={p.relative_to(ROOT).as_posix() for p in (STDX/'stdx.c3l').rglob('*') if p.is_file()}
        self.assertEqual(set(recorded),actual)
        self.assertIn('third_party/stdx/stdx.c3l/manifest.json',actual)
        for path,entry in recorded.items():
            data=(ROOT/path).read_bytes()
            self.assertEqual(hashlib.sha256(data).hexdigest(),entry['sha256'],path)
            self.assertEqual(git_blob(data),entry['git_blob'],path)
    def test_blobs_match_pinned_commit_in_local_source(self):
        git=shutil.which('git')
        if not git or not (STDX_SOURCE/'.git').exists():self.skipTest('local stdx source checkout unavailable')
        commit=self.provenance['commit']
        listing=subprocess.run([git,'-C',str(STDX_SOURCE),'ls-tree','-r',commit,'stdx.c3l'],capture_output=True,text=True)
        if listing.returncode:self.skipTest('pinned stdx commit not present in local checkout')
        upstream={}
        for line in listing.stdout.splitlines():
            meta,path=line.split('	',1)
            upstream['third_party/stdx/'+path]=meta.split()[2]
        self.assertEqual(upstream,{entry['path']:entry['git_blob'] for entry in self.provenance['files']})
    def test_stdx_compiles_in_every_target_and_portable_check(self):
        config=json.loads((ROOT/'config/targets.json').read_text(encoding='utf-8'))
        self.assertIn('third_party/stdx/stdx.c3l',config['commonDirectories'])
        self.assertIn('third_party/stdx/stdx.c3l',config['portableCheckDirectories'])
    def test_os_specific_halves_stay_feature_gated(self):
        for path,feature in (('stdx.thread.sync.posix.c3','POSIX'),('stdx.thread.sync.win32.c3','WIN32')):
            source=(STDX/'stdx.c3l'/path).read_text(encoding='utf-8')
            self.assertRegex(source,r'(?m)^module stdx::thread::sync @feat\('+feature+r'\);',path)
    def test_profile_switch_passes_stdx_feature(self):
        for script in ('tools/build-prototype.ps1','tools/check-prototype-timing.ps1'):
            source=(ROOT/script).read_text(encoding='utf-8')
            self.assertRegex(source,r'\[switch\]\$Profile\b',script)
            self.assertIn("@('-D','STDX_PROFILE')",source,script)
            self.assertIn('@profileFlags',source,script)
            self.assertIn('profile=[bool]$Profile',source,script)
        self.assertIn('STDX_PROFILE',(STDX/'stdx.c3l/stdx.time.profile.c3').read_text(encoding='utf-8'))
if __name__=='__main__':unittest.main()
