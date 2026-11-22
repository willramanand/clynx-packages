"""Manifest compile (RQ-13 S2): manifest validation, fix-ups, diagnostics, depfile, lock, and real compiles.

Real-tool cases skip with a reason when the pinned tools are not fetched
(`python -I tools/shaders/rhift-shaders.py fetch`). Fixtures: tests/shaders/fixtures/{basic,bad}; every build runs
on a temp copy, never in tree.
"""
from __future__ import annotations

import dataclasses
import io
import json
import os
import shutil
import struct
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FIXTURES = Path(__file__).resolve().parent / 'fixtures'
sys.path.insert(0, str(ROOT / 'tools' / 'shaders'))

from rhift_shaders import ShaderError, ToolchainError  # noqa: E402
from rhift_shaders import compile as cm  # noqa: E402
from rhift_shaders import fixups as fx  # noqa: E402
from rhift_shaders import lock as lk  # noqa: E402
from rhift_shaders import manifest as mf  # noqa: E402
from rhift_shaders import privdir  # noqa: E402
from rhift_shaders import snapshot  # noqa: E402
from rhift_shaders import toolchain as tc  # noqa: E402


def base_manifest(**changes) -> dict:
    data = json.loads((FIXTURES / 'basic' / 'shaders.json').read_text(encoding='utf-8'))
    data.update(changes)
    return data


def encode(data) -> bytes:
    return json.dumps(data).encode('utf-8')


class Manifest(unittest.TestCase):
    def test_fixture_parses_with_defaults(self):
        manifest = mf.load(FIXTURES / 'basic' / 'shaders.json')
        self.assertEqual([e['name'] for e in manifest['entries']], ['tri_vs', 'tri_ps', 'fill_cs'])
        self.assertEqual(manifest['entries'][2]['targets'], ['dxil', 'spirv'])
        self.assertEqual(manifest['matrix_layout'], 'row_major')
        self.assertEqual(manifest['targets']['spirv']['env'], 'vulkan1.3')

    def entry(self, **changes) -> dict:
        entry = {'name': 'a_ps', 'source': 'a.slang', 'entry': 'ps_main', 'stage': 'fragment', 'layout': 'raster'}
        entry.update(changes)
        return entry

    def test_bad_manifests_rejected(self):
        cases = {
            'unknown top key': base_manifest(extra=1),
            'schema 2': base_manifest(schema=2),
            'schema true': base_manifest(schema=True),
            'missing entries': {k: v for k, v in base_manifest().items() if k != 'entries'},
            'wgsl target': base_manifest(targets={'wgsl': {'profile': 'x'}}),
            'empty targets': base_manifest(targets={}),
            'bad dxil profile': base_manifest(targets={'dxil': {'profile': 'sm_5_0'}}),
            'option in profile': base_manifest(targets={'dxil': {'profile': '-o'}}),
            'bad spirv env': base_manifest(targets={'spirv': {'profile': 'spirv_1_6', 'env': 'vulkan1.1'}}),
            'unknown target key': base_manifest(targets={'dxil': {'profile': 'sm_6_0', 'flags': ['-x']}}),
            'define value space': base_manifest(defines={'A': 'x -o y'}),
            'define key dash': base_manifest(defines={'-A': '1'}),
            'output_dir dotdot': base_manifest(output_dir='../out'),
            'output_dir absolute': base_manifest(output_dir='C:/out'),
            'lock in output_dir': base_manifest(lock='out/shaders.lock.json'),
            'device name': base_manifest(output_dir='nul'),
            'tier': base_manifest(tier='X1'),
            'host_code': base_manifest(host_code=['rust']),
            'matrix layout': base_manifest(matrix_layout='diagonal'),
            'fixup unknown': base_manifest(fixups={'nope': True}),
            'fixup not bool': base_manifest(fixups={'index0_dual_source': 'yes'}),
            'fixup clash name': base_manifest(fixups={'vertex_id_semantic': 'A B'}),
            'source dotdot': base_manifest(entries=[self.entry(source='../a.slang')]),
            'source dash': base_manifest(entries=[self.entry(source='-o.slang')]),
            'source not slang': base_manifest(entries=[self.entry(source='a.hlsl')]),
            'entry option': base_manifest(entries=[self.entry(entry='-o')]),
            'stage': base_manifest(entries=[self.entry(stage='geometry')]),
            'dup name': base_manifest(entries=[self.entry(), self.entry()]),
            'upper-case name': base_manifest(entries=[self.entry(name='a_Ps')]),
            'lock is manifest': base_manifest(lock='shaders.json'),
            'lock is source': base_manifest(lock='tri.slang'),
            'matrix layout list': base_manifest(matrix_layout=[]),
            'entry targets nested': base_manifest(entries=[self.entry(targets=[[]])]),
            'stage list': base_manifest(entries=[self.entry(stage=[])]),
            'host_code nested': base_manifest(host_code=[[]]),
            'spirv env list': base_manifest(targets={'spirv': {'profile': 'spirv_1_6', 'env': []}}),
            'entry target not declared': base_manifest(targets={'dxil': {'profile': 'sm_6_0'}},
                                                       entries=[self.entry(targets=['spirv'])]),
            'unknown entry key': base_manifest(entries=[self.entry(args='-x')]),
            'no entries': base_manifest(entries=[]),
        }
        for label, data in cases.items():
            with self.subTest(label):
                with self.assertRaises(ShaderError):
                    mf.parse(encode(data))

    def test_not_json_rejected(self):
        with self.assertRaises(ShaderError):
            mf.parse(b'\xff{')

    def test_read_capped(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / 'shaders.json'
            path.write_bytes(b' ' * (mf.MAX_MANIFEST_BYTES + 1))
            with self.assertRaises(ShaderError):
                mf.load(path)

    def test_lock_naming_the_manifest_rejected(self):
        # H.1 D9: a manifest named *.lock.json whose lock is itself would be overwritten by `write`.
        with tempfile.TemporaryDirectory() as temp:
            for name, lock in (('m.lock.json', 'm.lock.json'), ('m.lock.json', 'M.lock.json')):
                with self.subTest(lock):
                    path = Path(temp) / name
                    path.write_bytes(encode(base_manifest(lock=lock)))
                    with self.assertRaisesRegex(ShaderError, 'is the manifest file itself'):
                        mf.load(path)
            path = Path(temp) / 'shaders.json'
            path.write_bytes(encode(base_manifest(lock='m.lock.json')))
            self.assertEqual(mf.load(path)['lock'], 'm.lock.json')

    def test_manifest_read_once_per_build_and_check(self):
        # H.1 D6: the lock's manifest hash must cover the bytes parsed: one read, not parse-read + hash-read.
        class Stop(Exception):
            pass

        with tempfile.TemporaryDirectory() as temp:
            path = (Path(temp) / 'shaders.json').resolve()
            path.write_bytes(encode(base_manifest()))
            reads = []
            real_read, real_verify = tc.read_capped, tc.verify_tools

            def counting(target, limit):
                if Path(target).resolve() == path:
                    reads.append(target)
                return real_read(target, limit)

            def stop(*_):
                raise Stop

            tc.read_capped, tc.verify_tools = counting, stop
            try:
                for label, call in (('build', cm.build), ('check', cm.check)):
                    reads.clear()
                    with self.subTest(label), self.assertRaises(Stop):
                        call(path, ROOT)
                    self.assertEqual(len(reads), 1, label)
            finally:
                tc.read_capped, tc.verify_tools = real_read, real_verify

    def test_fixup_define_clash_red(self):
        manifest = mf.parse(encode(base_manifest(defines={'FIXTURE_VERTEX_ID': 'x'})))
        with self.assertRaises(ShaderError):
            cm.target_defines(manifest, 'spirv')

    def test_vertex_id_defines_per_target(self):
        manifest = mf.parse(encode(base_manifest()))
        self.assertEqual(cm.target_defines(manifest, 'spirv')['FIXTURE_VERTEX_ID'], 'SV_VertexID')  # B6
        self.assertEqual(cm.target_defines(manifest, 'dxil')['FIXTURE_VERTEX_ID'], 'SV_VertexID')


def _instr(opcode: int, *words: int) -> list[int]:
    return [(len(words) + 1) << 16 | opcode, *words]


def dual_source_module(partner_index: int | None = None) -> bytes:
    """Decorations of two Output vars at Location 0; %2 has Index 1, %1 (partner) has none / partner_index."""
    body = [
        *_instr(71, 1, fx.DECORATION_LOCATION, 0),
        *([] if partner_index is None else _instr(71, 1, fx.DECORATION_INDEX, partner_index)),
        *_instr(71, 2, fx.DECORATION_LOCATION, 0),
        *_instr(71, 2, fx.DECORATION_INDEX, 1),
        *_instr(59, 9, 1, fx.STORAGE_OUTPUT),
        *_instr(59, 9, 2, fx.STORAGE_OUTPUT),
    ]
    header = [fx.SPIRV_MAGIC, 0x00010600, 0, 10, 0]
    return struct.pack(f'<{len(header) + len(body)}I', *header, *body)


def decorations(blob: bytes) -> list[tuple[int, ...]]:
    return [tuple(ops) for _, op, ops in fx.spirv_instructions(fx.spirv_words(blob)) if op == fx.OP_DECORATE]


class Fixups(unittest.TestCase):
    def test_index0_inserted_after_partner_location(self):
        patched, note = fx.patch_index0(dual_source_module())
        self.assertEqual(note, 'inserted Index 0 x1')
        self.assertEqual(decorations(patched)[:2], [(1, fx.DECORATION_LOCATION, 0), (1, fx.DECORATION_INDEX, 0)])

    def test_index0_already_present_is_noted_not_duplicated(self):
        blob = dual_source_module(partner_index=0)
        patched, note = fx.patch_index0(blob)
        self.assertEqual(patched, blob)
        self.assertIn('upstream fixed', note)

    def test_partner_with_other_index_red(self):
        with self.assertRaises(ShaderError):
            fx.patch_index0(dual_source_module(partner_index=2))

    def test_no_dual_source_untouched(self):
        blob = struct.pack('<5I', fx.SPIRV_MAGIC, 0x00010600, 0, 1, 0)
        self.assertEqual(fx.patch_index0(blob), (blob, ''))

    def test_malformed_spirv_red(self):
        for label, blob in {'short': b'\x03\x02\x23\x07', 'bad magic': b'\0' * 20,
                            'zero wc': struct.pack('<6I', fx.SPIRV_MAGIC, 0x10600, 0, 1, 0, 0),
                            'overrun': struct.pack('<6I', fx.SPIRV_MAGIC, 0x10600, 0, 1, 0, 9 << 16 | 71)}.items():
            with self.subTest(label), self.assertRaises(ShaderError):
                fx.patch_index0(blob)


def builtin_module(*builtins: int) -> bytes:
    """OpDecorate %n BuiltIn b for each b (decorations only: check_draw_ids reads nothing else)."""
    body = [w for n, b in enumerate(builtins, 1) for w in _instr(71, n, fx.DECORATION_BUILTIN, b)]
    header = [fx.SPIRV_MAGIC, 0x00010600, 0, len(builtins) + 1, 0]
    return struct.pack(f'<{len(header) + len(body)}I', *header, *body)


class DrawIds(unittest.TestCase):
    """2.4h B6: ids must exclude first_vertex / first_instance on SPIR-V as on DXIL."""

    def test_ids_with_base_ok(self):
        for builtins in ((), (fx.BUILTIN_VERTEX_INDEX, fx.BUILTIN_BASE_VERTEX),
                         (fx.BUILTIN_INSTANCE_INDEX, fx.BUILTIN_BASE_INSTANCE),
                         (fx.BUILTIN_BASE_VERTEX, fx.BUILTIN_VERTEX_INDEX, fx.BUILTIN_BASE_INSTANCE,
                          fx.BUILTIN_INSTANCE_INDEX)):
            with self.subTest(builtins):
                fx.check_draw_ids(builtin_module(*builtins))

    def test_raw_index_red(self):
        for builtins, what in (((fx.BUILTIN_VERTEX_INDEX,), 'vertex'), ((fx.BUILTIN_INSTANCE_INDEX,), 'instance'),
                               ((fx.BUILTIN_VERTEX_INDEX, fx.BUILTIN_BASE_INSTANCE, fx.BUILTIN_INSTANCE_INDEX),
                                'vertex'),
                               ((fx.BUILTIN_INSTANCE_INDEX, fx.BUILTIN_BASE_VERTEX), 'instance')):
            with self.subTest(builtins), self.assertRaisesRegex(ShaderError, f'{what} id read without its base'):
                fx.check_draw_ids(builtin_module(*builtins))

    # H.1 D4: data flow, not builtin presence. %1 VertexIndex, %2 BaseVertex, %3 InstanceIndex, %4 BaseInstance;
    # %9 int type; %30 = load base vertex, %31 = load vertex index, %32 = %31 - %30 (the lowered read).
    LOWERED = [_instr(61, 9, 30, 2), _instr(61, 9, 31, 1), _instr(130, 9, 32, 31, 30), _instr(124, 9, 33, 32)]

    def flow_module(self, *body: list[int]) -> bytes:
        decorations = [w for n, b in ((1, fx.BUILTIN_VERTEX_INDEX), (2, fx.BUILTIN_BASE_VERTEX),
                                      (3, fx.BUILTIN_INSTANCE_INDEX), (4, fx.BUILTIN_BASE_INSTANCE))
                       for w in _instr(71, n, fx.DECORATION_BUILTIN, b)]
        function = [*_instr(54, 9, 20, 0, 21), *_instr(248, 22), *[w for i in body for w in i], *_instr(253),
                    *_instr(56)]
        words = [fx.SPIRV_MAGIC, 0x00010600, 0, 100, 0, *decorations, *function]
        return struct.pack(f'<{len(words)}I', *words)

    def test_lowered_reads_ok(self):
        fx.check_draw_ids(self.flow_module(*self.LOWERED))
        fx.check_draw_ids(self.flow_module())  # declared, never read
        # literal operands equal to the id load (%31) are not uses: extract index, shuffle component
        fx.check_draw_ids(self.flow_module(*self.LOWERED, _instr(81, 9, 40, 33, 31), _instr(79, 9, 41, 33, 33, 31)))
        instance = [_instr(61, 9, 50, 4), _instr(61, 9, 51, 3), _instr(130, 9, 52, 51, 50)]
        fx.check_draw_ids(self.flow_module(*self.LOWERED, *instance))

    def test_mixed_raw_and_lowered_read_red(self):
        cases = {
            'second raw load': [*self.LOWERED, _instr(61, 9, 34, 1), _instr(124, 9, 35, 34)],
            'lowered load reused raw': [*self.LOWERED, _instr(128, 9, 36, 31, 33)],  # OpIAdd
            'wrong base': [_instr(61, 9, 30, 4), _instr(61, 9, 31, 1), _instr(130, 9, 32, 31, 30)],
            'reversed operands': [_instr(61, 9, 30, 2), _instr(61, 9, 31, 1), _instr(130, 9, 32, 30, 31)],
            'pointer copied': [*self.LOWERED, _instr(83, 9, 37, 1)],  # OpCopyObject of the variable
            'raw instance': [*self.LOWERED, _instr(61, 9, 50, 4), _instr(61, 9, 51, 3), _instr(124, 9, 52, 51)],
        }
        for label, body in cases.items():
            what = 'instance' if 'instance' in label else 'vertex'
            with self.subTest(label), self.assertRaisesRegex(ShaderError, f'{what} id read without its base'):
                fx.check_draw_ids(self.flow_module(*body))


class Helpers(unittest.TestCase):
    def test_diagnostic_mapped_to_relative_file_line(self):
        base = Path(tempfile.gettempdir()).resolve() / 'proj'
        output = (f'error[E30015]: undefined identifier\n --> {base / "sub" / "x.slang"}:3:12\n  |\n'
                  f'3 | return y;\n')
        text = cm.map_diagnostics(output, base)
        self.assertTrue(text.startswith('sub/x.slang:3:12: error[E30015]: undefined identifier'), text)
        self.assertNotIn(str(base), text)

    def test_gnu_style_diagnostic_mapped(self):
        base = Path(tempfile.gettempdir()).resolve() / 'proj'
        text = cm.map_diagnostics(f'{base / "x.slang"}(7): error 30015: nope', base)
        self.assertTrue(text.startswith('x.slang:7: error: nope'), text)

    def test_depfile_relative_and_escaped(self):
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp).resolve()
            (base / 'a b').mkdir()
            one = str(base / 'x.slang').replace('\\', '\\\\').replace(':', '\\:')
            two = str(base / 'a b' / 'y.slang').replace('\\', '\\\\').replace(':', '\\:').replace(' ', '\\ ')
            data = f'out.spv: {one} {two}\n'.encode()
            self.assertEqual(cm.parse_depfile(data, base, 'w'), ['a b/y.slang', 'x.slang'])

    def test_depfile_input_outside_manifest_dir_red(self):
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp).resolve() / 'm'
            outside = str(Path(temp).resolve() / 'evil.slang').replace('\\', '\\\\').replace(':', '\\:')
            with self.assertRaises(ShaderError):
                cm.parse_depfile(f'o: {outside}\n'.encode(), base, 'w')
            with self.assertRaises(ShaderError):
                cm.parse_depfile(b'no separator', base, 'w')

    def test_depfile_relative_input_red(self):
        # H.1 D7: slangc runs in a temp cwd, so a relative depfile path must never resolve against Python's cwd
        # (here the manifest dir, where the old code accepted it).
        with tempfile.TemporaryDirectory() as temp:
            base = Path(temp).resolve()
            old = os.getcwd()
            os.chdir(base)
            try:
                for data in (b'o: x.slang\n', b'o: sub/y.slang\n'):
                    with self.subTest(data), self.assertRaisesRegex(ShaderError, 'not an absolute path'):
                        cm.parse_depfile(data, base, 'w')
            finally:
                os.chdir(old)

    def test_dxil_container_checks(self):
        cm.check_dxil(b'DXBC' + b'\1' * 16 + b'\0' * 16, 'w')
        for blob in (b'DXBC' + b'\0' * 28, b'SPV!' + b'\1' * 28, b'DXBC'):
            with self.subTest(blob[:8]), self.assertRaises(ShaderError):
                cm.check_dxil(blob, 'w')

    def test_lock_is_canonical(self):
        manifest = mf.parse(encode(base_manifest()))
        args = (manifest, 'shaders.json', '0' * 64, {}, ['-x'], {'dxil': {}, 'spirv': {}},
                {'b.slang': '1', 'a.slang': '2'}, {'out/z.spv': '3', 'out/a.spv': '4'}, {},
                {e['name']: {} for e in manifest['entries']})
        data = lk.make(*args)
        self.assertEqual(data, lk.make(*args))
        self.assertNotIn(b'\r', data)
        self.assertTrue(data.endswith(b'}\n'))
        lock = json.loads(data)
        self.assertEqual(list(lock['inputs']), ['a.slang', 'b.slang'])
        self.assertEqual(lock['schema'], lk.SCHEMA)
        self.assertEqual(lock['layouts'], manifest['layouts'])
        self.assertEqual(lock['entries']['tri_ps']['layout'], 'raster')


def _toolchain():
    try:
        return tc.verify_tools(ROOT)
    except ToolchainError as error:
        if 'not fetched' in str(error):
            raise unittest.SkipTest(f'shader tools not fetched: {error}')
        raise


def copy_fixture(name: str, parent: Path) -> Path:
    dest = parent / name
    shutil.copytree(FIXTURES / name, dest)
    shutil.rmtree(dest / 'out', ignore_errors=True)
    return dest / 'shaders.json'


def run_cli(*args: str) -> tuple[int, str]:
    sys.path.insert(0, str(ROOT / 'tools' / 'shaders'))
    import importlib.util
    spec = importlib.util.spec_from_file_location('rhift_shaders_cli', ROOT / 'tools' / 'shaders' / 'rhift-shaders.py')
    cli = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(cli)
    out, err = io.StringIO(), io.StringIO()
    with redirect_stdout(out), redirect_stderr(err):
        rc = cli.main(['--root', str(ROOT), *args])
    return rc, out.getvalue() + err.getvalue()


class RealCompile(unittest.TestCase):
    """One build of the fixture shared by the cases (slangc is slow); each case works on its own copy."""

    @classmethod
    def setUpClass(cls):
        cls.chain = _toolchain()
        cls.temp = tempfile.TemporaryDirectory()
        cls.dir = Path(cls.temp.name).resolve()
        cls.first = copy_fixture('basic', cls.dir / 'one')
        cls.files = cm.build(cls.first, ROOT)
        cm.write(cls.first, cls.files)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def fresh_copy(self, label: str) -> Path:
        dest = self.dir / label
        shutil.copytree(self.first.parent, dest)
        return dest / 'shaders.json'

    def test_outputs_and_lock(self):
        names = {f'out/{e}.{x}' for e in ('tri_vs', 'tri_ps', 'fill_cs') for x in ('dxil', 'spv')}
        self.assertEqual(set(self.files), names | {'shaders.lock.json'})
        lock = json.loads(self.files['shaders.lock.json'])
        self.assertEqual(set(lock['outputs']), names)
        self.assertEqual(set(lock['inputs']), {'tri.slang', 'common.slang', 'fill.slang'})
        self.assertEqual(lock['tools'], self.chain.lock_entry())
        for rel, data in self.files.items():
            if rel.endswith('.spv'):
                self.assertEqual(fx.spirv_words(data)[:2], [fx.SPIRV_MAGIC, 0x00010600])
            elif rel.endswith('.dxil'):
                cm.check_dxil(data, rel)

    def test_vertex_ids_exclude_base_on_spirv(self):
        # B6 (spirv-dis equivalent): SV_VertexID / SV_InstanceID = VertexIndex - BaseVertex / InstanceIndex -
        # BaseInstance, DrawParameters capability (Rhift's Vulkan T0 floor enables shaderDrawParameters).
        words = fx.spirv_words(self.files['out/tri_vs.spv'])
        builtins = {ops[2] for _, op, ops in fx.spirv_instructions(words)
                    if op == fx.OP_DECORATE and ops[1] == fx.DECORATION_BUILTIN}
        self.assertTrue({fx.BUILTIN_VERTEX_INDEX, fx.BUILTIN_BASE_VERTEX, fx.BUILTIN_INSTANCE_INDEX,
                         fx.BUILTIN_BASE_INSTANCE} <= builtins, builtins)
        ops = [op for _, op, _ in fx.spirv_instructions(words)]
        self.assertIn((17, 4427), {(op, o[0]) for _, op, o in fx.spirv_instructions(words) if op == 17})  # DrawParameters
        self.assertGreaterEqual(ops.count(130), 2)  # OpISub x2 (id - base)

    def test_raw_vulkan_instance_id_red(self):
        manifest = self.fresh_copy('rawid')
        data = json.loads(manifest.read_text(encoding='utf-8'))
        del data['targets']['dxil']  # dxc rejects SV_Vulkan*; the SPIR-V check is under test
        manifest.write_text(json.dumps(data), encoding='utf-8')
        src = manifest.parent / 'tri.slang'
        src.write_text(src.read_text(encoding='utf-8').replace('iid : SV_InstanceID', 'iid : SV_VulkanInstanceID'),
                       encoding='utf-8')
        with self.assertRaisesRegex(ShaderError, r'tri\.slang:vs_main \[spirv\]: SPIR-V: instance id read without'):
            cm.build(manifest, ROOT)

    def test_mixed_raw_and_lowered_instance_id_red(self):
        # H.1 D4: SV_InstanceID (lowered: InstanceIndex - BaseInstance) beside SV_VulkanInstanceID (raw) in one entry:
        # both builtins are declared, so a presence check passes; the data-flow check sees the raw read.
        manifest = self.fresh_copy('mixedid')
        data = json.loads(manifest.read_text(encoding='utf-8'))
        del data['targets']['dxil']
        manifest.write_text(json.dumps(data), encoding='utf-8')
        src = manifest.parent / 'tri.slang'
        text = src.read_text(encoding='utf-8')
        text = text.replace('uint iid : SV_InstanceID)', 'uint iid : SV_InstanceID, uint riid : SV_VulkanInstanceID)')
        text = text.replace('float(iid) * 0.25', 'float(iid + riid) * 0.25')
        src.write_text(text, encoding='utf-8')
        with self.assertRaisesRegex(ShaderError, r'tri\.slang:vs_main \[spirv\]: SPIR-V: instance id read without'):
            cm.build(manifest, ROOT)

    def test_layout_and_reflection_model_in_lock(self):
        lock = json.loads(self.files['shaders.lock.json'])
        manifest = mf.load(self.first)
        self.assertEqual(lock['layouts'], manifest['layouts'])
        self.assertEqual(lock['layouts']['raster']['sets'][0]['bindings'][2]['static'],
                         {'filter': 'linear', 'address': 'clamp'})
        ps = lock['entries']['tri_ps']
        self.assertEqual(ps['layout'], 'raster')
        for target in ('dxil', 'spirv'):
            model = ps['reflection'][target]
            self.assertEqual([(b['set'], b['binding'], b['name'], b['kind']) for b in model['bindings']],
                             [(0, 0, 'frame', 'uniform_buffer'), (0, 1, 'albedo', 'texture'),
                              (0, 2, 'linear_clamp', 'sampler')])
            self.assertEqual(model['bindings'][0]['size'], 80)
            self.assertEqual((model['bindings'][1]['shape'], model['bindings'][1]['texel']), ('2d', 'float4'))
            self.assertEqual(model['outputs'], [{'location': 0, 'name': 'result', 'semantic': 'SV_TARGET',
                                                 'semantic_index': 0, 'type': 'float4'}])
        # push constants: scalar layout on SPIR-V (16 B), cbuffer packing on DXIL (12 B); both <= declared 16
        self.assertEqual(ps['reflection']['spirv']['push_constants'], {'name': 'push', 'size': 16})
        self.assertEqual(ps['reflection']['dxil']['push_constants'], {'name': 'push', 'size': 12})
        vs_out = lock['entries']['tri_vs']['reflection']['spirv']['outputs']
        self.assertEqual([(o['name'], o['location']) for o in vs_out], [('pos', None), ('color', 0), ('uv', 1)])
        cs = lock['entries']['fill_cs']['reflection']['dxil']
        self.assertEqual(cs['thread_group_size'], [64, 1, 1])
        self.assertEqual([(b['name'], b['access'], b['stride']) for b in cs['bindings']],
                         [('data', 'read_write', 4), ('items', 'read', 32)])

    def test_spirv_val_accepts_every_spirv_output(self):
        for rel in sorted(r for r in self.files if r.endswith('.spv')):
            with self.subTest(rel):
                rc, output = cm.run_tool(self.chain.spirv_val, ['--target-env', 'vulkan1.3',
                                                                str(self.first.parent / rel)])
                self.assertEqual(rc, 0, output)

    def test_two_runs_from_different_dirs_byte_identical(self):
        second = copy_fixture('basic', self.dir / 'two' / 'deeper path')
        files = cm.build(second, ROOT)
        self.assertEqual(files, self.files)
        lock = files['shaders.lock.json'].decode('ascii')
        for path in (self.dir, second.parent, ROOT):
            for form in (str(path), str(path).replace('\\', '/'), str(path).replace('\\', '\\\\')):
                self.assertNotIn(form, lock)

    def test_check_green_on_fresh_tree(self):
        self.assertEqual(cm.check(self.first, ROOT), [])
        rc, output = run_cli('compile', '--check', str(self.first))
        self.assertEqual(rc, 0, output)

    def test_check_red_on_flipped_output_byte(self):
        manifest = self.fresh_copy('flip')
        blob = manifest.parent / 'out' / 'tri_ps.spv'
        data = bytearray(blob.read_bytes())
        data[len(data) // 2] ^= 0x01
        blob.write_bytes(bytes(data))
        self.assertEqual(cm.check(manifest, ROOT), ['out/tri_ps.spv: differs from a fresh build'])
        rc, output = run_cli('compile', '--check', str(manifest))
        self.assertEqual(rc, 1)
        self.assertIn('out/tri_ps.spv: differs', output)

    def test_check_red_on_lock_edit_missing_and_extra(self):
        manifest = self.fresh_copy('drift')
        lock = manifest.parent / 'shaders.lock.json'
        lock.write_bytes(lock.read_bytes().replace(b'"T0"', b'"T1"'))
        (manifest.parent / 'out' / 'fill_cs.dxil').unlink()
        (manifest.parent / 'out' / 'stale.spv').write_bytes(b'x')
        self.assertEqual(cm.check(manifest, ROOT), [
            'out/fill_cs.dxil: missing (a fresh build produces it)',
            'shaders.lock.json: differs from a fresh build',
            'out/stale.spv: not a build output',
        ])

    def test_write_drops_stale_blobs(self):
        manifest = self.fresh_copy('stale')
        (manifest.parent / 'out' / 'old.dxil').write_bytes(b'x')
        cm.write(manifest, self.files)
        self.assertFalse((manifest.parent / 'out' / 'old.dxil').exists())
        self.assertEqual(cm.check(manifest, ROOT), [])

    def test_write_refuses_manifest_edited_since_build(self):
        # H.2c (R135): write placed outputs by a re-read of the manifest, so an edit between build and write moved
        # them (here: output_dir 'out' -> 'moved') under a lock hashing the old bytes. Now refused, nothing written.
        manifest = self.fresh_copy('edited')
        before = {p.relative_to(manifest.parent).as_posix(): p.read_bytes()
                  for p in manifest.parent.rglob('*') if p.is_file()}
        edited = manifest.read_bytes().replace(b'"output_dir": "out"', b'"output_dir": "moved"')
        self.assertNotEqual(edited, manifest.read_bytes())
        manifest.write_bytes(edited)
        before['shaders.json'] = edited
        with self.assertRaisesRegex(ShaderError, 'changed since build'):
            cm.write(manifest, self.files)
        after = {p.relative_to(manifest.parent).as_posix(): p.read_bytes()
                 for p in manifest.parent.rglob('*') if p.is_file()}
        self.assertEqual(after, before)
        self.assertFalse((manifest.parent / 'moved').exists())
        with self.assertRaisesRegex(ShaderError, 'must come from build'):
            cm.write(manifest, dict(self.files))

    def test_source_edit_changes_lock_input(self):
        manifest = self.fresh_copy('edit')
        common = manifest.parent / 'common.slang'
        common.write_bytes(common.read_bytes() + b'\n// edited\n')
        problems = cm.check(manifest, ROOT)
        self.assertIn('shaders.lock.json: differs from a fresh build', problems)

    def test_bad_shader_error_maps_to_file_line(self):
        manifest = copy_fixture('bad', self.dir / 'bad')
        with self.assertRaises(ShaderError) as caught:
            cm.build(manifest, ROOT)
        message = str(caught.exception)
        self.assertIn('bad.slang:4:12: error[E30015]: undefined identifier', message)
        self.assertNotIn(str(manifest.parent), message)
        self.assertFalse((manifest.parent / 'out').exists())
        rc, output = run_cli('compile', str(manifest))
        self.assertEqual(rc, 1)
        self.assertIn('bad.slang:4:12:', output)

    def test_unfetched_tool_root_red_before_compile(self):
        manifest = self.fresh_copy('nofetch')
        empty = self.dir / 'empty-root'
        empty.mkdir()
        shutil.copy(ROOT / 'dependencies.json', empty / 'dependencies.json')
        with self.assertRaisesRegex(ToolchainError, 'not fetched'):
            cm.build(manifest, empty)

    def test_source_link_refused(self):
        manifest = self.fresh_copy('link')
        target = self.dir / 'outside.slang'
        shutil.copy(manifest.parent / 'fill.slang', target)
        (manifest.parent / 'fill.slang').unlink()
        try:
            (manifest.parent / 'fill.slang').symlink_to(target)
        except OSError as error:
            self.skipTest(f'cannot create symlink: {error}')
        with self.assertRaises(ShaderError):
            cm.build(manifest, ROOT)


class ToolSnapshot(unittest.TestCase):
    """H.3h DK1 snapshot.tools on a fake verified tool (no real tools needed): pinned binaries only, hashed on the
    copy, private dir, removed on success and on error."""

    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.base = Path(self.tmp.name).resolve()
        self.parent = self.base / 'snaps'
        self.parent.mkdir()
        src = self.base / 'install'
        (src / 'licenses' / 'fake').mkdir(parents=True)
        blobs = {'fake.exe': b'MZ fake exe', 'fake.dll': b'MZ fake dll', 'licenses/fake/LICENSE': b'notice'}
        for rel, data in blobs.items():
            (src / rel).write_bytes(data)
        (src / tc.STAMP).write_bytes(b'{}')
        self.tool = tc.Tool('fake', '1', '0' * 64, src, {rel: cm.sha256_bytes(d) for rel, d in blobs.items()})
        self.chain = tc.Toolchain({'fake': self.tool})

    def tearDown(self):
        self.tmp.cleanup()

    def test_copies_exactly_the_pinned_binaries_then_removes_them(self):
        with snapshot.tools(self.chain, self.parent) as run:
            tool = run.tools['fake']
            self.assertTrue(tool.dir.is_relative_to(self.parent))
            self.assertEqual(sorted(p.name for p in tool.dir.iterdir()), ['fake.dll', 'fake.exe'])
            self.assertEqual(tool.path('fake.exe').read_bytes(), b'MZ fake exe')
            self.assertEqual(tool.files, self.tool.files)
            self.assertEqual(privdir.acl_problems(tool.dir.parent), [])  # read back: DACL (Windows) / mode
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_source_changed_after_verify_red_and_cleaned(self):
        (self.tool.dir / 'fake.dll').write_bytes(b'MZ planted')
        with self.assertRaisesRegex(ToolchainError, r'fake\.dll sha256 .* \(changed after verify\)'):
            with snapshot.tools(self.chain, self.parent):
                self.fail('body must not run')
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_error_in_body_cleans_up(self):
        with self.assertRaisesRegex(RuntimeError, 'boom'):
            with snapshot.tools(self.chain, self.parent):
                raise RuntimeError('boom')
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_snapshot_dir_others_may_write_refused(self):
        from test_privdir import LoosenedMkdtemp
        with LoosenedMkdtemp(), self.assertRaisesRegex(ToolchainError, 'is not private'):
            with snapshot.tools(self.chain, self.parent):
                self.fail('body must not run')
        self.assertEqual(list(self.parent.iterdir()), [])

    def test_unsafe_names_and_oversize_red(self):
        for bad in ('..', 'sub/x.exe', 'sub\\x.exe', 'NUL', 'x.exe.'):
            with self.subTest(bad):
                files = {**self.tool.files, bad: '0' * 64}
                chain = tc.Toolchain({'fake': dataclasses.replace(self.tool, files=files)})
                with self.assertRaisesRegex(ToolchainError, 'not a flat file name'):
                    with snapshot.tools(chain, self.parent):
                        pass
        real = snapshot.MAX_TOOL_FILE_BYTES
        snapshot.MAX_TOOL_FILE_BYTES = 4
        try:
            with self.assertRaisesRegex(ToolchainError, 'larger than 4 bytes'):
                with snapshot.tools(self.chain, self.parent):
                    pass
        finally:
            snapshot.MAX_TOOL_FILE_BYTES = real
        self.assertEqual(list(self.parent.iterdir()), [])


def _swap_binary(path: Path) -> None:
    """Replace a tool binary in place with another runnable exe (System32 whoami: prints, exits 0)."""
    stand_in = Path(os.environ.get('SystemRoot', r'C:\Windows')) / 'System32' / 'whoami.exe'
    path.unlink()
    shutil.copyfile(stand_in, path)


class SnapshotExec(unittest.TestCase):
    """H.3h DK1: tools run from a per-build snapshot of the verified bytes, never from the install dir in place.
    Each case works on its own copy of the tool root (never the checkout's .local); the swap is real."""

    @classmethod
    def setUpClass(cls):
        cls.chain = _toolchain()
        cls.temp = tempfile.TemporaryDirectory()
        cls.dir = Path(cls.temp.name).resolve()
        cls.reference = cm.build(copy_fixture('basic', cls.dir / 'ref'), ROOT)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def setUp(self):
        self.root = self.dir / f'root-{self._testMethodName}'
        for tool in self.chain.tools.values():
            shutil.copytree(tool.dir, self.root / tool.dir.relative_to(ROOT))
        shutil.copy(ROOT / 'dependencies.json', self.root / 'dependencies.json')
        self.manifest = copy_fixture('basic', self.dir / f'm-{self._testMethodName}')
        self.slangc = tc.verify_tools(self.root).slangc
        self.pinned = tc.sha256_file(self.slangc)
        self.executed: list[Path] = []
        self.dxc_dirs: list[Path] = []
        self.real_run, self.real_verify = cm.run_tool, tc.verify_tools

    def tearDown(self):
        cm.run_tool, tc.verify_tools = self.real_run, self.real_verify
        shutil.rmtree(self.root, ignore_errors=True)

    def recording(self, exe, args):
        self.executed.append(Path(exe))
        if '-dxc-path' in args:
            self.dxc_dirs.append(Path(args[args.index('-dxc-path') + 1]))
        return self.real_run(exe, args)

    def test_swap_after_verify_before_exec_runs_verified_copy(self):
        def swap_then_run(exe, args):
            if not self.executed:
                _swap_binary(self.slangc)  # the window: verified, not yet executed
            return self.recording(exe, args)

        cm.run_tool = swap_then_run
        files = cm.build(self.manifest, self.root)
        self.assertNotEqual(tc.sha256_file(self.slangc), self.pinned)  # the swap really landed
        self.assertEqual(dict(files), dict(self.reference))
        self.assertTrue(self.executed)
        for exe in self.executed:
            self.assertFalse(exe.is_relative_to(self.root), f'{exe} ran from the install dir')
            self.assertFalse(exe.exists(), f'{exe}: snapshot not cleaned up')
        self.assertTrue(self.dxc_dirs)  # slangc loads dxcompiler.dll from -dxc-path: the snapshot too
        for dxc in self.dxc_dirs:
            self.assertFalse(dxc.is_relative_to(self.root), f'-dxc-path {dxc} is the install dir')
            self.assertEqual(dxc.parent, self.executed[0].parent.parent)

    def test_swap_between_verify_and_snapshot_red_nothing_runs(self):
        def verify_then_swap(*args, **kwargs):
            chain = self.real_verify(*args, **kwargs)
            _swap_binary(chain.slangc)
            return chain

        tc.verify_tools, cm.run_tool = verify_then_swap, self.recording
        with self.assertRaisesRegex(ToolchainError, r'slangc\.exe.*sha256'):
            cm.build(self.manifest, self.root)
        self.assertEqual(self.executed, [])

    def test_snapshot_dir_renamed_and_replaced_before_exec_is_impossible_or_red(self):
        # Verifier probe_substitute: a holder of FILE_DELETE_CHILD on %TEMP% renames the private snapshot away and
        # plants its own dir (slangc.exe -> whoami.exe) under the same name. Here we do it ourselves (we hold every
        # right a foreign user could): the held handle makes the rename fail, else the identity check must go red.
        planted = []

        def substitute_then_run(exe, args):
            if not self.executed:
                snap = Path(exe).parent.parent
                moved = snap.with_name(snap.name + '-moved')
                try:
                    os.rename(snap, moved)
                except OSError:
                    planted.append('rename refused')
                else:
                    shutil.copytree(moved, snap)
                    target = snap / Path(exe).parent.name / Path(exe).name
                    target.unlink()
                    shutil.copyfile(Path(os.environ.get('SystemRoot', r'C:\Windows')) / 'System32' / 'whoami.exe',
                                    target)
                    planted.append(moved)
            return self.recording(exe, args)

        cm.run_tool = substitute_then_run
        try:
            try:
                files = cm.build(self.manifest, self.root)
            except ToolchainError as error:
                self.assertIn('replaced while in use', str(error))  # POSIX: rename allowed, identity check red
            else:
                self.assertEqual(planted, ['rename refused'], 'substituted snapshot ran')
                self.assertEqual(dict(files), dict(self.reference))
        finally:
            for path in planted:
                if isinstance(path, Path):
                    shutil.rmtree(path, ignore_errors=True)
                    shutil.rmtree(path.with_name(path.name[:-len('-moved')]), ignore_errors=True)


if __name__ == '__main__':
    unittest.main()
