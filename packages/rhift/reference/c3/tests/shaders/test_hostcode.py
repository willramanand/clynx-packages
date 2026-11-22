"""RQ-13 S4 generated host code: model rules (canned reflection), real build of fixtures/host, generated C / C++ / C3
compiled by the real compilers with every sizeof / offset assert, a hand-flipped offset red in each language.

Real-build cases skip with a reason when the shader tools are not fetched; compiler cases skip when MSVC / pwsh /
the pinned c3c are missing (tools/check-shaders.ps1 reports the skip count).
"""
from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FIXTURES = Path(__file__).resolve().parent / 'fixtures'
sys.path.insert(0, str(ROOT / 'tools' / 'shaders'))

from rhift_shaders import ShaderError, ToolchainError  # noqa: E402
from rhift_shaders import compile as cm  # noqa: E402
from rhift_shaders import gen_c, gen_c3  # noqa: E402
from rhift_shaders import hostgen as hg  # noqa: E402
from rhift_shaders import manifest as mf  # noqa: E402
from rhift_shaders import toolchain as tc  # noqa: E402

PWSH = shutil.which('pwsh')


def host_manifest(**changes) -> dict:
    data = json.loads((FIXTURES / 'host' / 'shaders.json').read_text(encoding='utf-8'))
    data.update(changes)
    return data


def scalar(name='float32') -> dict:
    return {'kind': 'scalar', 'scalarType': name, 'sizes': [{'kind': 'uniform', 'value': 4}]}


def vector(count: int) -> dict:
    return {'kind': 'vector', 'elementCount': count, 'elementType': scalar()}


def field(name: str, ftype: dict, offset: int, size: int) -> dict:
    return {'name': name, 'type': ftype, 'binding': {'kind': 'uniform', 'offset': offset, 'size': size}}


def struct(name: str, size: int, *fields) -> dict:
    return {'kind': 'struct', 'name': name, 'fields': list(fields), 'sizes': [{'kind': 'uniform', 'value': size}]}


def cbuffer(name: str, element: dict) -> dict:
    return {'name': name, 'binding': {'kind': 'descriptorTableSlot', 'index': 0},
            'type': {'kind': 'constantBuffer', 'elementType': element}}


def entries(*targets) -> list:
    return [{'name': 'e', 'targets': list(targets), 'stage': 'fragment'}]


def raw_of(**per_target) -> dict:
    return {'e': {target: {'parameters': params} for target, params in per_target.items()}}


class Model(unittest.TestCase):
    def test_tail_padding_takes_larger_size(self):
        dxil = struct('Block', 12, field('a', vector(2), 0, 8), field('b', scalar('uint32'), 8, 4))
        spirv = struct('Block', 16, field('a', vector(2), 0, 8), field('b', scalar('uint32'), 8, 4))
        out = hg.structs(raw_of(dxil=[cbuffer('c', dxil)], spirv=[cbuffer('c', spirv)]), entries('dxil', 'spirv'),
                         [])
        self.assertEqual(out[0]['size'], 16)
        self.assertEqual([f['name'] for f in out[0]['fields']], ['a', 'b', '_pad0'])

    def test_offset_mismatch_names_struct_and_field(self):
        dxil = struct('Tight', 16, field('a', scalar(), 0, 4), field('b', vector(2), 4, 8))
        spirv = struct('Tight', 16, field('a', scalar(), 0, 4), field('b', vector(2), 8, 8))
        raw = raw_of(dxil=[cbuffer('c', dxil)], spirv=[cbuffer('c', spirv)])
        with self.assertRaisesRegex(ShaderError, r'struct Tight field b: offset 4 \[dxil .*\] != 8 \[spirv'):
            hg.structs(raw, entries('dxil', 'spirv'), [])
        out = hg.structs(raw, entries('dxil', 'spirv'), ['Tight'])
        self.assertEqual([(s['host'], s['target']) for s in out], [('TightDxil', 'dxil'), ('TightSpirv', 'spirv')])
        self.assertEqual([f['offset'] for f in out[1]['fields']], [0, 4, 8])  # a, _pad0, b

    def test_exact_size_for_nested(self):
        inner_d = struct('Inner', 12, field('x', vector(3), 0, 12))
        inner_s = struct('Inner', 16, field('x', vector(3), 0, 12))
        outer = lambda inner: struct('Outer', 32, field('i', inner, 0, inner['sizes'][0]['value']),  # noqa: E731
                                     field('y', scalar(), 16, 4))
        raw = raw_of(dxil=[cbuffer('c', outer(inner_d))], spirv=[cbuffer('c', outer(inner_s))])
        with self.assertRaisesRegex(ShaderError, r'struct (Inner|Outer)'):
            hg.structs(raw, entries('dxil', 'spirv'), [])

    def test_unexpressible_layouts_red(self):
        cases = {
            'overlap': (struct('S', 8, field('a', vector(2), 0, 8), field('b', scalar(), 4, 4)), 'overlaps'),
            'array stride': (struct('S', 32, field('a', {'kind': 'array', 'elementCount': 2, 'uniformStride': 16,
                                                         'elementType': scalar()}, 0, 20)), 'array stride 16'),
            'half': (struct('S', 4, field('a', scalar('float16'), 0, 2)), "scalar 'float16'"),
            'padded matrix': (struct('S', 48, field('m', {'kind': 'matrix', 'rowCount': 3, 'columnCount': 3,
                                                          'elementType': scalar(),
                                                          'sizes': [{'kind': 'uniform', 'value': 44}]}, 0, 44)),
                              'padded rows'),
            'pad name': (struct('S', 4, field('_pad0', scalar(), 0, 4)), 'generated padding'),
            'empty': (struct('S', 0), 'no fields'),
        }
        for label, (node, message) in cases.items():
            with self.subTest(label), self.assertRaisesRegex(ShaderError, message):
                hg.structs(raw_of(dxil=[cbuffer('c', node)]), entries('dxil'), [])

    def test_unknown_target_specific_red(self):
        node = struct('S', 4, field('a', scalar(), 0, 4))
        with self.assertRaisesRegex(ShaderError, 'not a reflected host struct'):
            hg.structs(raw_of(dxil=[cbuffer('c', node)]), entries('dxil'), ['Typo'])

    def test_c3_names(self):
        model = {'structs': [{'name': 'ALLCAPS', 'host': 'ALLCAPS', 'fields': []}], 'vertex': []}
        with self.assertRaisesRegex(ShaderError, 'C3 type names'):
            hg.check_names(model, ['c3'])
        hg.check_names(model, ['c'])
        model = {'structs': [{'name': 'S', 'host': 'Sx', 'fields': [{'name': 'Upper'}]}], 'vertex': []}
        with self.assertRaisesRegex(ShaderError, 'C3 member'):
            hg.check_names(model, ['c3'])
        model = {'structs': [{'name': 'S', 'host': 'Sx', 'fields': [{'name': 'class'}]}], 'vertex': []}
        with self.assertRaisesRegex(ShaderError, 'C / C\\+\\+ member'):
            hg.check_names(model, ['c'])

    def test_reflection_names_not_identifiers_red(self):
        # H.1 D8: a reflected semantic is emitted as a C / C3 string literal; newline / quote / non-ASCII text must be
        # a ShaderError (was: broken literal, or a UnicodeEncodeError traceback from .encode('ascii')).
        for semantic in ('TEX\nCOORD', 'TEX"COORD', 'TEXCOORDé', 'TEX COORD', 'TEXCOORD\\'):
            attribute = {'name': 'uv', 'semantic': semantic}
            model = {'structs': [], 'vertex': [{'entry': 'v', 'attributes': [attribute]}]}
            with self.subTest(semantic), self.assertRaisesRegex(ShaderError, 'not an identifier'):
                hg.check_names(model, ['c', 'c3'])
        hg.check_names({'structs': [], 'vertex': [{'entry': 'v', 'attributes': [
            {'name': 'uv', 'semantic': 'TEXCOORD'}, {'name': 'p', 'semantic': None}]}]}, ['c', 'c3'])
        for value in ('a\nb', 'café', 'tab\there'):
            with self.subTest(value), self.assertRaisesRegex(ShaderError, 'not printable ASCII'):
                gen_c._str(value)
        self.assertEqual(gen_c._str('a"b\\c'), '"a\\"b\\\\c"')

    def test_matrix_memory_order(self):
        matrix = {'kind': 'matrix', 'scalar': 'float', 'rows': 4, 'cols': 3}
        for layout, c_dims, c3_dims in (('row_major', b'm[4][3]', b'float[3][4] m'),
                                        ('column_major', b'm[3][4]', b'float[4][3] m')):
            with self.subTest(layout):
                model = {'prefix': 'p', 'matrix_layout': layout, 'vertex': [], 'constants': [], 'blobs': [],
                         'structs': [{'name': 'Mat', 'host': 'Mat', 'target': None, 'size': 48,
                                      'fields': [{'name': 'm', 'offset': 0, 'size': 48,
                                                  'type': hg._major(matrix, layout.split('_')[0])}]}]}
                self.assertIn(b'float ' + c_dims + b';', gen_c.emit(model))
                self.assertIn(c3_dims + b';', gen_c3.emit(model))

    def test_generated_name_collisions_red(self):
        node = lambda name: struct(name, 4, field('a', scalar(), 0, 4))  # noqa: E731
        manifest = mf.parse(json.dumps(host_manifest()).encode())
        cases = {
            'entry count': ({**manifest, 'entries': [{**manifest['entries'][1], 'name': 'count'}]}, node('S'),
                            'BLOB_COUNT'),
            'struct Blob': (manifest, node('Blob'), r"type names collide .*\['blob'\]"),
        }
        for label, (man, element, message) in cases.items():
            with self.subTest(label), self.assertRaisesRegex(ShaderError, message):
                raw = {e['name']: {t: {'parameters': [cbuffer('c', element)]} for t in e['targets']}
                       for e in man['entries']}
                models = {e['name']: {t: {'inputs': []} for t in e['targets']} for e in man['entries']}
                outputs = {mf.output_name(man, e, t): '0' * 64 for e in man['entries'] for t in e['targets']}
                hg.build(man, raw, models, outputs)

    def test_manifest_host_keys(self):
        base = host_manifest()
        self.assertEqual(mf.parse(json.dumps(base).encode())['host_prefix'], 'hostfix')
        bad = {
            'prefix missing': {k: v for k, v in base.items() if k != 'host_prefix'},
            'prefix bad': host_manifest(host_prefix='Bad-Name'),
            'prefix without host_code': host_manifest(host_code=[]),
            'specific not list': host_manifest(host_target_specific='Scene'),
            'specific bad name': host_manifest(host_target_specific=['a b']),
            'specific dup': host_manifest(host_target_specific=['A', 'A']),
        }
        for label, data in bad.items():
            with self.subTest(label), self.assertRaises(ShaderError):
                mf.parse(json.dumps(data).encode())


def _toolchain():
    try:
        return tc.verify_tools(ROOT)
    except ToolchainError as error:
        if 'not fetched' in str(error):
            raise unittest.SkipTest(f'shader tools not fetched: {error}')
        raise


def copy_fixture(parent: Path, name: str = 'host') -> Path:
    dest = parent / name
    shutil.copytree(FIXTURES / 'host', dest)
    shutil.rmtree(dest / 'out', ignore_errors=True)
    return dest / 'shaders.json'


C_USE = '''#include "hostfix.h"
int probe(void);
int probe(void) {
    static hostfix_Scene scene;
    static hostfix_mesh_vs_vertex vertex;
    return (int)sizeof(scene) + (int)sizeof(vertex) + (int)hostfix_blobs[HOSTFIX_BLOB_MESH_PS].stage +
           HOSTFIX_MESH_SCENE_D3D_CLASS + (int)HOSTFIX_MESH_PUSH_SIZE;
}
'''
C3_USE = '''module use_hostfix;
import hostfix;
fn uint probe() @export("probe") {
    return Scene::size + MeshVsVertex::size + hostfix::BLOBS[hostfix::BLOB_MESH_PS].stage + hostfix::MESH_PUSH_SIZE;
}
'''


class RealHostCode(unittest.TestCase):
    """One build of fixtures/host; compiler cases work on copies of the generated files."""

    @classmethod
    def setUpClass(cls):
        _toolchain()
        cls.temp = tempfile.TemporaryDirectory()
        cls.dir = Path(cls.temp.name).resolve()
        cls.manifest = copy_fixture(cls.dir / 'one')
        cls.files = cm.build(cls.manifest, ROOT)
        cm.write(cls.manifest, cls.files)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def test_outputs_lock_and_determinism(self):
        self.assertIn('out/hostfix.h', self.files)
        self.assertIn('out/hostfix.c3', self.files)
        lock = json.loads(self.files['shaders.lock.json'])
        self.assertEqual(lock['outputs']['out/hostfix.h'], cm.sha256_bytes(self.files['out/hostfix.h']))
        self.assertEqual(lock['outputs']['out/hostfix.c3'], cm.sha256_bytes(self.files['out/hostfix.c3']))
        host = lock['host']
        self.assertEqual([s['host'] for s in host['structs']], ['Draw', 'Light', 'Particle', 'Scene'])
        scene = host['structs'][-1]
        self.assertEqual(scene['size'], 144)  # DXIL cbuffer 136, SPIR-V std140 144: tail only
        self.assertEqual([(f['name'], f['offset']) for f in scene['fields']],
                         [('view_proj', 0), ('tints', 64), ('sun', 96), ('light_count', 128), ('exposure', 132),
                          ('_pad0', 136)])
        self.assertEqual(host['vertex'][0]['stride'], 32)
        self.assertEqual([a['semantic'] for a in host['vertex'][0]['attributes']], ['POSITION', 'NORMAL', 'TEXCOORD'])
        blob = host['blobs'][0]
        self.assertEqual((blob['dxil'], blob['dxil_sha256']), ('mesh_vs.dxil', lock['outputs']['out/mesh_vs.dxil']))
        for data in (self.files['out/hostfix.h'], self.files['out/hostfix.c3']):
            self.assertNotIn(b'\r', data)
            self.assertNotIn(str(self.dir).encode(), data)
        other = copy_fixture(self.dir / 'two' / 'nested')
        self.assertEqual(cm.build(other, ROOT), self.files)

    def test_check_covers_host_files(self):
        self.assertEqual(cm.check(self.manifest, ROOT), [])
        copy = self.dir / 'flip'
        shutil.copytree(self.manifest.parent, copy)
        header = copy / 'out' / 'hostfix.h'
        header.write_bytes(header.read_bytes().replace(b'== 64,', b'== 68,', 1))
        problems = cm.check(copy / 'shaders.json', ROOT)
        self.assertEqual(problems, ['out/hostfix.h: differs from a fresh build'])

    def test_dropping_language_removes_stale_file(self):
        copy = self.dir / 'drop'
        shutil.copytree(self.manifest.parent, copy)
        data = host_manifest(host_code=['c'])
        (copy / 'shaders.json').write_text(json.dumps(data), encoding='utf-8')
        files = cm.build(copy / 'shaders.json', ROOT)
        self.assertNotIn('out/hostfix.c3', files)
        cm.write(copy / 'shaders.json', files)
        self.assertFalse((copy / 'out' / 'hostfix.c3').exists())
        self.assertEqual(cm.check(copy / 'shaders.json', ROOT), [])
        foreign = copy / 'out' / 'mine.h'  # hand-written header: never deleted, --check flags it
        foreign.write_bytes(b'/* mine */')
        cm.write(copy / 'shaders.json', files)
        self.assertTrue(foreign.exists())
        self.assertEqual(cm.check(copy / 'shaders.json', ROOT), ['out/mine.h: not a build output'])

    def test_target_mismatch_red_then_target_specific(self):
        copy = self.dir / 'mismatch'
        shutil.copytree(FIXTURES / 'host', copy)
        shutil.rmtree(copy / 'out', ignore_errors=True)
        source = copy / 'mesh.slang'
        text = source.read_text(encoding='utf-8')
        text = text.replace('struct Draw { float2 offset; uint material; };',
                            'struct Tight { float a; float2 b; };\nstruct Draw { float2 offset; uint material; };')
        text = text.replace('[[vk::push_constant]]',
                            '[[vk::binding(2, 0)]] ConstantBuffer<Tight> tight : register(b2, space0);\n'
                            '[[vk::push_constant]]')
        text = text.replace('* scene.exposure', '* scene.exposure * tight.b.x')
        source.write_text(text, encoding='utf-8')
        data = host_manifest()
        data['layouts']['mesh']['sets'][0]['bindings'].append(
            {'binding': 2, 'name': 'tight', 'kind': 'uniform_buffer'})
        (copy / 'shaders.json').write_text(json.dumps(data), encoding='utf-8')
        with self.assertRaisesRegex(ShaderError, r'struct Tight field b: offset 4 \[dxil .*\] != 8 \[spirv'):
            cm.build(copy / 'shaders.json', ROOT)
        data['host_target_specific'] = ['Tight']
        (copy / 'shaders.json').write_text(json.dumps(data), encoding='utf-8')
        files = cm.build(copy / 'shaders.json', ROOT)
        header = files['out/hostfix.h']
        self.assertIn(b'typedef struct hostfix_TightDxil', header)
        self.assertIn(b'offsetof(hostfix_TightSpirv, b) == 8', header)
        self.assertIn(b'offsetof(hostfix_TightDxil, b) == 4', header)

    # --- real compilers -------------------------------------------------------------------------------------

    def _work(self, label: str, flip: tuple[bytes, bytes] | None = None, name: str = 'hostfix.h') -> Path:
        work = self.dir / f'cc-{label}'
        work.mkdir()
        for rel in ('out/hostfix.h', 'out/hostfix.c3'):
            (work / rel.split('/')[-1]).write_bytes(self.files[rel])
        if flip:
            path = work / name
            data = path.read_bytes()
            self.assertIn(flip[0], data)
            path.write_bytes(data.replace(flip[0], flip[1], 1))
        (work / 'use.c').write_text(C_USE, encoding='ascii', newline='\n')
        (work / 'use.cpp').write_text(C_USE, encoding='ascii', newline='\n')
        (work / 'use.c3').write_text(C3_USE, encoding='ascii', newline='\n')
        return work

    def _cl(self, work: Path, *args: str) -> subprocess.CompletedProcess:
        if PWSH is None:
            self.skipTest('pwsh not found (needed for tools/lib/msvc.ps1)')
        proc = subprocess.run([PWSH, '-NoProfile', '-File', str(ROOT / 'tests' / 'shaders' / 'run_cl.ps1'),
                               '/nologo', '/c', *args], cwd=work, capture_output=True, text=True, timeout=300)
        if 'Visual Studio' in proc.stderr + proc.stdout and 'required' in proc.stderr + proc.stdout:
            self.skipTest(f'MSVC not available: {proc.stdout + proc.stderr}')
        return proc

    def _c3(self, work: Path) -> subprocess.CompletedProcess:
        if PWSH is None:
            self.skipTest('pwsh not found (needed for tools/c3c.ps1)')
        proc = subprocess.run([PWSH, '-NoProfile', '-File', str(ROOT / 'tools' / 'c3c.ps1'), 'compile-only',
                               'hostfix.c3', 'use.c3', '--use-stdlib=no', '--no-entry'], cwd=work,
                              capture_output=True, text=True, timeout=300)
        if 'C3 compiler not found' in proc.stdout + proc.stderr:
            self.skipTest(f'pinned c3c not available: {proc.stdout + proc.stderr}')
        return proc

    C_FLAGS = ('/std:c11', '/W4', '/WX', 'use.c')
    CPP_FLAGS = ('/std:c++20', '/W4', '/WX', '/EHsc', 'use.cpp')

    def test_c_compiles(self):
        proc = self._cl(self._work('c'), *self.C_FLAGS)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_cpp_compiles(self):
        proc = self._cl(self._work('cpp'), *self.CPP_FLAGS)
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_c3_compiles(self):
        proc = self._c3(self._work('c3'))
        self.assertEqual(proc.returncode, 0, proc.stdout + proc.stderr)

    def test_flipped_offset_red_in_each_language(self):
        flip_h = (b'offsetof(hostfix_Scene, tints) == 64', b'offsetof(hostfix_Scene, tints) == 68')
        for label, flags in (('c', self.C_FLAGS), ('cpp', self.CPP_FLAGS)):
            with self.subTest(label):
                proc = self._cl(self._work(f'flip-{label}', flip_h), *flags)
                self.assertNotEqual(proc.returncode, 0)
                self.assertIn('hostfix_Scene.tints offset', proc.stdout + proc.stderr)
        with self.subTest('c3'):
            proc = self._c3(self._work('flip-c3', (b'$reflect(Scene.tints).offset == 64',
                                                   b'$reflect(Scene.tints).offset == 68'), 'hostfix.c3'))
            self.assertNotEqual(proc.returncode, 0)
            self.assertIn('Scene.tints offset', proc.stdout + proc.stderr)


if __name__ == '__main__':
    unittest.main()
