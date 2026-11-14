"""tools/build-shaders.py (E-RHI R1.1): Index-0 patch, SPIR-V parsing, reflection fit, lock, determinism.

Pure-Python cases always run. Cases marked TOOLS need the pinned slangc + dxc
(`python -I tools/fetch-shader-tools.py`); they are skipped, with that reason, when the tools are absent.
The wgpu (naga) half of the "drop patch (b) -> red" proof lives in tools/check-shaders.ps1 (needs a GPU).
"""
import contextlib
import importlib.util
import io
import json
import shutil
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SCRIPT = ROOT / 'tools' / 'build-shaders.py'
_spec = importlib.util.spec_from_file_location('build_shaders', SCRIPT)
bs = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(bs)

FIXTURES = ROOT / 'tests' / 'tools' / 'shaders'
MANIFEST = FIXTURES / 'shaders.json'
C3C = ROOT / '.local' / 'toolchain' / 'c3' / 'c3c.exe'


def tools_ready() -> bool:
    try:
        for name, pin in bs.tool_pins(ROOT).items():
            bs.verify_tool_dir(name, pin)
        return True
    except bs.ShaderError:
        return False


TOOLS = unittest.skipUnless(tools_ready(), 'pinned slangc/dxc absent: run python -I tools/fetch-shader-tools.py')


def module(*instructions, version=bs.SPIRV_VERSION) -> bytes:
    words = [bs.SPIRV_MAGIC, version, 0, 100, 0]
    for inst in instructions:
        words += [(len(inst) << 16) | inst[0], *inst[1:]]
    return struct.pack(f'<{len(words)}I', *words)


def deco(target, decoration, value):
    return [bs.OP_DECORATE, target, decoration, value]


def var(result, storage):
    return [bs.OP_VARIABLE, 1, result, storage]


INPUT = 1


def dual_module(color_index=None):
    insts = [deco(10, bs.DECORATION_LOCATION, 0), deco(11, bs.DECORATION_LOCATION, 0), deco(11, bs.DECORATION_INDEX, 1),
             deco(12, bs.DECORATION_LOCATION, 0)]
    if color_index is not None:
        insts.append(deco(10, bs.DECORATION_INDEX, color_index))
    insts += [var(10, bs.STORAGE_OUTPUT), var(11, bs.STORAGE_OUTPUT), var(12, INPUT)]  # %12 = input at loc 0
    return module(*insts)


def decorations(blob):
    words = bs.spirv_words(blob)
    return [tuple(ops[:3]) for _, op, ops in bs.spirv_instructions(words) if op == bs.OP_DECORATE]


class SpirvPatch(unittest.TestCase):
    def test_inserts_index0_on_output_partner_only(self):
        patched, note = bs.patch_index0(dual_module())
        self.assertIn('inserted Index 0 x1', note)
        decos = decorations(patched)
        self.assertIn((10, bs.DECORATION_INDEX, 0), decos)
        self.assertNotIn((12, bs.DECORATION_INDEX, 0), decos)  # the input at location 0 is not a partner
        # placed right after the partner's Location decoration; header (bound) unchanged
        self.assertEqual(decos[decos.index((10, bs.DECORATION_LOCATION, 0)) + 1], (10, bs.DECORATION_INDEX, 0))
        self.assertEqual(bs.spirv_words(patched)[:5], bs.spirv_words(dual_module())[:5])
        self.assertEqual(len(patched), len(dual_module()) + 16)

    def test_no_dual_source_is_untouched(self):
        blob = module(deco(10, bs.DECORATION_LOCATION, 0), var(10, bs.STORAGE_OUTPUT))
        self.assertEqual(bs.patch_index0(blob), (blob, ''))

    def test_upstream_fixed_is_noop_with_notice(self):
        blob = dual_module(color_index=0)
        patched, note = bs.patch_index0(blob)
        self.assertEqual(patched, blob)
        self.assertIn('upstream fixed', note)

    def test_partner_count_must_be_one(self):
        none = module(deco(11, bs.DECORATION_LOCATION, 0), deco(11, bs.DECORATION_INDEX, 1), var(11, bs.STORAGE_OUTPUT))
        with self.assertRaisesRegex(bs.ShaderError, '0 partners'):
            bs.patch_index0(none)
        two = module(deco(10, bs.DECORATION_LOCATION, 0), deco(13, bs.DECORATION_LOCATION, 0),
                     deco(11, bs.DECORATION_LOCATION, 0), deco(11, bs.DECORATION_INDEX, 1),
                     var(10, bs.STORAGE_OUTPUT), var(11, bs.STORAGE_OUTPUT), var(13, bs.STORAGE_OUTPUT))
        with self.assertRaisesRegex(bs.ShaderError, '2 partners'):
            bs.patch_index0(two)

    def test_malformed_modules_rejected(self):
        good = dual_module()
        cases = {
            'misaligned': good + b'\0',
            'short': good[:16],
            'bad magic': b'\x00\x00\x00\x00' + good[4:],
            'zero word count': good + struct.pack('<I', 0),
            'overrun': good + struct.pack('<I', (9 << 16) | bs.OP_DECORATE),
        }
        for name, blob in cases.items():
            with self.subTest(name), self.assertRaises(bs.ShaderError):
                bs.patch_index0(blob)

    def test_version_pinned_to_1_5(self):
        bs.check_spirv_version(dual_module())
        with self.assertRaisesRegex(bs.ShaderError, 'version'):
            bs.check_spirv_version(module(version=0x00010600))


def tex(name, index, space=None, kind='descriptorTableSlot'):
    binding = {'kind': kind, 'index': index}
    if space is not None:
        binding['space'] = space
    float4 = {'kind': 'vector', 'elementCount': 4, 'elementType': {'kind': 'scalar', 'scalarType': 'float32'}}
    return {'name': name, 'binding': binding, 'type': {'kind': 'resource', 'baseShape': 'texture2D',
                                                       'resultType': float4, 'sizes': [{'kind': kind, 'value': 1}]}}


def vec(name, location, count=4, scalar='float32'):
    return {'name': name, 'binding': {'kind': 'varyingInput', 'index': location},
            'type': {'kind': 'vector', 'elementCount': count, 'elementType': {'kind': 'scalar', 'scalarType': scalar}}}


LAYOUT = {'bindings': [{'name': 'atlas', 'space': 0, 'binding': 0, 'kind': 'texture2D'},
                       {'name': 'images', 'space': 0, 'binding': 1, 'kind': 'texture2D'}],
          'instance': {'stride': 36}}


class Reflection(unittest.TestCase):
    def test_fit_accepts_shared_slots_both_targets(self):
        self.assertEqual(bs.fit_bindings({'parameters': [tex('atlas', 0)], 'entryPoints': [{}]}, 'spirv', LAYOUT, 'w'),
                         ['atlas'])
        self.assertEqual(bs.fit_bindings({'parameters': [tex('images', 1, kind='shaderResource')], 'entryPoints': [{}]}, 'dxil',
                                         LAYOUT, 'w'), ['images'])

    def test_off_layout_binding_rejected(self):
        for refl in ({'parameters': [tex('atlas', 5)]}, {'parameters': [tex('atlas', 0, space=1)]}):
            with self.subTest(refl=refl), self.assertRaisesRegex(bs.ShaderError, 'off the shared layout'):
                bs.fit_bindings(refl, 'spirv', LAYOUT, 'w')

    def test_wrong_kind_or_name_rejected(self):
        cbuffer = {'name': 'atlas', 'binding': {'kind': 'constantBuffer', 'index': 0},
                   'type': {'kind': 'constantBuffer'}}
        with self.assertRaisesRegex(bs.ShaderError, 'does not fit'):
            bs.fit_bindings({'parameters': [cbuffer]}, 'dxil', LAYOUT, 'w')
        with self.assertRaisesRegex(bs.ShaderError, 'names must match'):
            bs.fit_bindings({'parameters': [tex('other', 0)]}, 'spirv', LAYOUT, 'w')
        multi = dict(tex('atlas', 0), bindings=[{}, {}])
        del multi['binding']
        with self.assertRaisesRegex(bs.ShaderError, '2 bindings'):
            bs.fit_bindings({'parameters': [multi]}, 'spirv', LAYOUT, 'w')

    def test_resource_type_flags_rejected(self):
        # Texture2DArray / Texture2DMS / RWTexture2D / Sampler2D share baseShape texture2D (real reflection).
        cases = {
            'array': ({'array': True}, 'flags'),
            'multisample': ({'multisample': True}, 'flags'),
            'combined': ({'combined': True}, 'flags'),
            'unknown flag': ({'feedback': True}, 'flags'),
            'readWrite': ({'access': 'readWrite'}, 'access'),
            'write': ({'access': 'write'}, 'access'),
            'two sizes': ({'sizes': [{'kind': 'descriptorTableSlot', 'value': 1},
                                     {'kind': 'samplerState', 'value': 1}]}, 'sizes'),
            'count 4': ({'sizes': [{'kind': 'descriptorTableSlot', 'value': 4}]}, 'sizes'),
            'resultType': ({'resultType': 'float4'}, 'resultType'),
        }
        for label, (extra, message) in cases.items():
            param = tex('atlas', 0)
            param['type'].update(extra)
            with self.subTest(label), self.assertRaisesRegex(bs.ShaderError, message):
                bs.fit_bindings({'parameters': [param], 'entryPoints': [{}]}, 'spirv', LAYOUT, 'w')
        read = tex('atlas', 0)
        read['type']['access'] = 'read'
        bare = tex('atlas', 0)
        bare['type'] = {'kind': 'resource', 'baseShape': 'texture2D'}
        for param in (read, bare):
            self.assertEqual(bs.fit_bindings({'parameters': [param], 'entryPoints': [{}]}, 'spirv', LAYOUT, 'w'),
                             ['atlas'])

    def test_vertex_inputs_packed_in_location_order(self):
        refl = {'entryPoints': [{'parameters': [
            {'name': 'index', 'semanticName': 'SV_VULKANVERTEXID', 'type': {'kind': 'scalar', 'scalarType': 'uint32'}},
            vec('color', 1), vec('rect', 0), vec('page', 2, count=1, scalar='uint32')]}]}
        packed = bs.pack_instance(bs.vertex_inputs(refl, 'w'), 36, 'w')
        self.assertEqual([(a['name'], a['offset'], a['format']) for a in packed],
                         [('rect', 0, 'FLOAT32X4'), ('color', 16, 'FLOAT32X4'), ('page', 32, 'UINT32')])
        with self.assertRaisesRegex(bs.ShaderError, 'stride'):
            bs.pack_instance(bs.vertex_inputs(refl, 'w'), 32, 'w')

    def test_vertex_inputs_must_be_contiguous_and_supported(self):
        gap = {'entryPoints': [{'parameters': [vec('a', 0), vec('b', 2)]}]}
        with self.assertRaisesRegex(bs.ShaderError, 'contiguous'):
            bs.vertex_inputs(gap, 'w')
        half = {'entryPoints': [{'parameters': [vec('a', 0, scalar='float16')]}]}
        with self.assertRaisesRegex(bs.ShaderError, 'unsupported'):
            bs.vertex_inputs(half, 'w')

    def test_bounded_reads(self):
        with tempfile.TemporaryDirectory() as temp:
            path = Path(temp) / 'big.json'
            path.write_bytes(b' ' * 65)
            with self.assertRaisesRegex(bs.ShaderError, 'cap 64'):
                bs.load_json_bounded(path, 64, 'reflection')
            path.write_bytes(b'{"a": ')
            with self.assertRaisesRegex(bs.ShaderError, 'not JSON'):
                bs.load_json_bounded(path, 64, 'reflection')

    def entry_refl(self, *params, result=None):
        point = {'name': 'ps_main', 'parameters': list(params)}
        if result is not None:
            point['result'] = result
        return {'parameters': [tex('atlas', 0)], 'entryPoints': [point]}

    def test_entry_uniform_params_rejected(self):
        resource = tex('sneaky', 0)
        value = {'name': 'tint', 'binding': {'kind': 'uniform', 'offset': 0, 'size': 16},
                 'type': {'kind': 'vector', 'elementCount': 4}}
        multi = {'name': 'pair', 'bindings': [{'kind': 'descriptorTableSlot', 'index': 3}],
                 'type': {'kind': 'resource'}}
        nested = {'name': 'inputs', 'type': {'kind': 'struct', 'fields': [vec('rect', 0), resource]}}
        bad_result = {'binding': {'kind': 'shaderResource', 'index': 0}, 'type': {'kind': 'resource'}}
        cases = {'resource': self.entry_refl(resource), 'value': self.entry_refl(value),
                 'bindings list': self.entry_refl(multi), 'struct field': self.entry_refl(nested),
                 'result': self.entry_refl(result=bad_result)}
        for name, refl in cases.items():
            with self.subTest(name), self.assertRaisesRegex(bs.ShaderError, 'off the shared layout'):
                bs.fit_bindings(refl, 'spirv', LAYOUT, 'w')

    def test_entry_varyings_and_system_values_accepted(self):
        position = {'name': 'position', 'semanticName': 'SV_POSITION', 'type': {'kind': 'vector', 'elementCount': 4}}
        out = {'binding': {'kind': 'varyingOutput', 'index': 0}, 'type': {'kind': 'vector', 'elementCount': 4}}
        refl = self.entry_refl(position, vec('color', 0), result=out)
        self.assertEqual(bs.fit_bindings(refl, 'spirv', LAYOUT, 'w'), ['atlas'])

    def test_malformed_reflection_is_shader_error(self):
        bs.vertex_inputs({'entryPoints': [{'parameters': [vec('rect', 0)]}]}, 'w')
        bad = [
            {'parameters': 'x'},
            {'parameters': [5]},
            {'parameters': [dict(tex('atlas', 0), type=[1])]},
            {'parameters': [dict(tex('atlas', 0), binding={'kind': 'descriptorTableSlot', 'index': [0]})]},
            {'parameters': [{'name': 'atlas', 'bindings': 'x'}]},
            {'parameters': [], 'entryPoints': {'a': 1}},
            {'parameters': [], 'entryPoints': [[]]},
            {'parameters': [], 'entryPoints': [{'parameters': {'x': 1}}]},
            {'parameters': [], 'entryPoints': [{'parameters': [{'name': 's', 'type': {'kind': 'struct', 'fields': 'x'}}]}]},
        ]
        for refl in bad:
            with self.subTest(refl=refl), self.assertRaises(bs.ShaderError):
                bs.fit_bindings(refl, 'spirv', LAYOUT, 'w')
        bad_vs = [
            dict(vec('a', 0), type={'kind': 'vector', 'elementCount': 4, 'elementType': 'float'}),
            dict(vec('a', 0), type='vector'),
            dict(vec('a', 0), binding={'kind': 'varyingInput', 'index': [0]}),
            dict(vec('a', 0), type={'kind': 'vector', 'elementCount': [4], 'elementType': {'scalarType': 'float32'}}),
        ]
        for param in bad_vs:
            with self.subTest(param=param), self.assertRaises(bs.ShaderError):
                bs.vertex_inputs({'entryPoints': [{'parameters': [param]}]}, 'w')

    def test_c3_identifier_collisions_rejected(self):
        manifest = json.loads(MANIFEST.read_text(encoding='utf-8'))
        attrs = [{'name': 'rect', 'location': 0, 'format': 'FLOAT32X4', 'size': 16, 'offset': 0},
                 {'name': 'RECT', 'location': 1, 'format': 'FLOAT32X4', 'size': 16, 'offset': 16}]
        with self.assertRaisesRegex(bs.ShaderError, 'both map to C3 identifier RECT'):
            bs.generate_layout(manifest, 'm.json', attrs, ['atlas'])
        manifest['bindings'] = [{'name': 'a_b', 'space': 0, 'binding': 0, 'kind': 'texture2D'},
                                {'name': 'a__b', 'space': 0, 'binding': 1, 'kind': 'texture2D'}]
        bs.generate_layout(manifest, 'm.json', attrs[:1], ['a_b', 'a__b'])  # distinct identifiers
        manifest['bindings'][1]['name'] = 'a_b'
        with self.assertRaisesRegex(bs.ShaderError, 'both map'):
            bs.generate_layout(manifest, 'm.json', attrs[:1], ['a_b'])
        attrs[1]['name'] = 'r-e-c-t'
        attrs[0]['name'] = 'r_e_c_t'
        with self.assertRaisesRegex(bs.ShaderError, 'both map to C3 identifier R_E_C_T'):
            bs.generate_layout(manifest, 'm.json', attrs, [])

    def test_c3_fields_must_cover_attributes(self):
        manifest = json.loads(MANIFEST.read_text(encoding='utf-8'))
        manifest['instance'].update(c3_struct='Probe', c3_fields={'rect': 'x'})
        attrs = [{'name': 'rect', 'location': 0, 'format': 'FLOAT32X4', 'size': 16, 'offset': 0},
                 {'name': 'color', 'location': 1, 'format': 'FLOAT32X4', 'size': 16, 'offset': 16}]
        with self.assertRaisesRegex(bs.ShaderError, 'lacks attributes'):
            bs.generate_layout(manifest, 'm.json', attrs, [])
        manifest['instance']['c3_fields'] = {'rect': 'x', 'color': 'r', 'gone': 'g'}
        with self.assertRaisesRegex(bs.ShaderError, 'unknown attributes'):
            bs.generate_layout(manifest, 'm.json', attrs, [])

    def test_unpatched_build_refuses_manifest_dir(self):
        for out in (str(FIXTURES), str(FIXTURES / '.')):
            with self.subTest(out=out), self.assertRaises(SystemExit) as ctx, \
                    contextlib.redirect_stderr(io.StringIO()):
                bs.main(['--manifest', str(MANIFEST), '--out', out, '--no-index0-patch'])
            self.assertEqual(ctx.exception.code, 2)

    def test_manifest_rejects_escaping_paths(self):
        base = json.loads(MANIFEST.read_text(encoding='utf-8'))
        with tempfile.TemporaryDirectory() as temp:
            for key, value in (('output_dir', '../out'), ('lock', '..'), ('c3_module', 'Bad Module')):
                path = Path(temp) / 'shaders.json'
                path.write_text(json.dumps(dict(base, **{key: value})), encoding='utf-8')
                with self.subTest(key=key), self.assertRaises(bs.ShaderError):
                    bs.load_manifest(path)
            entry = dict(base['entries'][0], source='../x.slang')
            path.write_text(json.dumps(dict(base, entries=[entry])), encoding='utf-8')
            with self.assertRaises(bs.ShaderError):
                bs.load_manifest(path)


class ToolDir(unittest.TestCase):
    def make(self, temp, extra=()):
        directory = Path(temp) / 'slang-v1'
        (directory / 'licenses').mkdir(parents=True)
        (directory / 'pins.txt').write_text('x', encoding='utf-8')
        files = {}
        for name in bs.SLANG_FILES:
            (directory / name).write_bytes(name.encode())
            files[name] = bs.sha256_bytes(name.encode())
        for name in extra:
            (directory / name).write_bytes(b'planted')
        return {'version': 'v1', 'dir': directory, 'files': files}

    def test_exact_file_set_and_hashes(self):
        with tempfile.TemporaryDirectory() as temp:
            pin = self.make(temp)
            bs.verify_tool_dir('slang', pin)
            (pin['dir'] / 'slangc.exe').write_bytes(b'tampered')
            with self.assertRaisesRegex(bs.ShaderError, 'sha256'):
                bs.verify_tool_dir('slang', pin)

    def test_planted_dll_rejected(self):
        with tempfile.TemporaryDirectory() as temp:
            pin = self.make(temp, extra=('version.dll',))
            with self.assertRaisesRegex(bs.ShaderError, r"unexpected \['version.dll'\]"):
                bs.verify_tool_dir('slang', pin)

    def test_clean_env_has_no_inherited_path(self):
        env = bs.clean_env(Path('C:/tools/slang'))
        self.assertEqual(sorted(env), ['PATH', 'SystemRoot'])
        self.assertNotIn('VulkanSDK', env['PATH'])
        self.assertTrue(env['PATH'].startswith(str(Path('C:/tools/slang'))))


def copy_fixture(temp: Path) -> Path:
    target = temp / 'shaders'
    shutil.copytree(FIXTURES, target, ignore=shutil.ignore_patterns('off_layout', '*.c'))
    return target / 'shaders.json'


def quiet(fn, *args, **kwargs):
    with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()) as err:
        return fn(*args, **kwargs), err.getvalue()


class ToolchainBuild(unittest.TestCase):
    @TOOLS
    def test_committed_fixture_matches_lock_and_fresh_build(self):
        self.assertEqual(bs.verify_lock(MANIFEST), [])
        self.assertEqual(bs.check(MANIFEST, ROOT), [])

    @TOOLS
    def test_two_runs_byte_identical(self):
        first = bs.build(MANIFEST, ROOT)
        second = bs.build(MANIFEST, ROOT)
        self.assertEqual(sorted(first), sorted(second))
        for rel in first:
            self.assertEqual(first[rel], second[rel], rel)

    @TOOLS
    def test_flipped_blob_byte_turns_check_red(self):
        with tempfile.TemporaryDirectory() as temp:
            manifest = copy_fixture(Path(temp))
            self.assertEqual(bs.check(manifest, ROOT), [])
            blob = manifest.parent / 'generated' / 'dual_fs.dxil'
            data = bytearray(blob.read_bytes())
            data[len(data) // 2] ^= 0x01
            blob.write_bytes(bytes(data))
            problems = bs.check(manifest, ROOT)
            self.assertTrue(any('dual_fs.dxil: sha256' in p for p in problems), problems)
            self.assertTrue(any('dual_fs.dxil: differs' in p for p in problems), problems)
            self.assertNotEqual(bs.verify_lock(manifest), [])
            rc, err = quiet(bs.main, ['--manifest', str(manifest), '--check'])
            self.assertEqual(rc, 1)

    @TOOLS
    def test_stray_committed_file_turns_check_red(self):
        with tempfile.TemporaryDirectory() as temp:
            manifest = copy_fixture(Path(temp))
            (manifest.parent / 'generated' / 'old.spv').write_bytes(b'\0' * 4)
            self.assertIn('generated/old.spv: not a build output', bs.verify_lock(manifest))

    @TOOLS
    def test_off_layout_fixture_build_red(self):
        with tempfile.TemporaryDirectory() as temp:
            rc, err = quiet(bs.main, ['--manifest', str(FIXTURES / 'off_layout' / 'shaders.json'), '--out', temp])
            self.assertEqual(rc, 1)
            self.assertIn('stray at space 0 binding 5 is off the shared layout', err)
            self.assertEqual(list(Path(temp).iterdir()), [])

    @TOOLS
    def test_resource_shape_fixture_build_red(self):
        with tempfile.TemporaryDirectory() as temp:
            manifest = FIXTURES / 'off_layout' / 'resource_shape.json'
            rc, err = quiet(bs.main, ['--manifest', str(manifest), '--out', temp])
            self.assertEqual(rc, 1)
            self.assertIn("parameter atlas on slot atlas: resource type flags ['array'] do not fit", err)
            self.assertEqual(list(Path(temp).iterdir()), [])
        # Same fixture with a plain atlas: the Texture2DMS slot alone must still fail.
        with tempfile.TemporaryDirectory() as temp:
            work = Path(temp)
            source = (FIXTURES / 'off_layout' / 'resource_shape.slang').read_text(encoding='utf-8')
            source = source.replace('Texture2DArray<float4> atlas', 'Texture2D<float4> atlas')
            (work / 'resource_shape.slang').write_text(source.replace('int4(p, 0, 0)', 'int3(p, 0)'),
                                                       encoding='utf-8')
            shutil.copy(FIXTURES / 'off_layout' / 'resource_shape.json', work / 'resource_shape.json')
            rc, err = quiet(bs.main, ['--manifest', str(work / 'resource_shape.json'), '--out', str(work / 'out')])
            self.assertEqual(rc, 1)
            self.assertIn("parameter images on slot images: resource type flags ['multisample'] do not fit", err)

    @TOOLS
    def test_entry_uniform_fixture_build_red(self):
        with tempfile.TemporaryDirectory() as temp:
            manifest = FIXTURES / 'off_layout' / 'entry_uniform.json'
            rc, err = quiet(bs.main, ['--manifest', str(manifest), '--out', temp])
            self.assertEqual(rc, 1)
            self.assertIn('entry parameter sneaky binding kind descriptorTableSlot is off the shared layout', err)
            self.assertEqual(list(Path(temp).iterdir()), [])

    @TOOLS
    def test_unpatched_build_lacks_index0_and_marks_lock(self):
        files = bs.build(MANIFEST, ROOT, patch=False)
        patched = bs.build(MANIFEST, ROOT)
        rel = 'generated/dual_fs.spv'
        self.assertEqual(len(patched[rel]), len(files[rel]) + 16)
        self.assertEqual(bs.patch_index0(files[rel])[0], patched[rel])
        self.assertFalse(json.loads(files['shaders.lock.json'])['spirv']['index0_patch'])

    @TOOLS
    def test_validator_rejects_corrupt_module(self):
        pins = bs.tool_pins(ROOT)
        validator = bs.SpirvValidator(pins['slang']['dir'] / 'slang-glslang.dll')
        blob = (FIXTURES / 'generated' / 'dual_fs.spv').read_bytes()
        self.assertTrue(validator.validate(blob))
        words = bytearray(blob)
        words[12:16] = struct.pack('<I', 1)  # id bound 1: every result id is out of range
        self.assertFalse(validator.validate(bytes(words)))

    @unittest.skipUnless(C3C.is_file(), 'pinned c3c absent: run tools/bootstrap.ps1')
    def test_generated_layout_compiles_and_asserts_stride(self):
        with tempfile.TemporaryDirectory() as temp:
            work = Path(temp)
            layout = (FIXTURES / 'generated' / 'shader_layout.c3').read_bytes()
            ok = subprocess.run([str(C3C), 'compile-only', '--no-obj', str(FIXTURES / 'generated' / 'shader_layout.c3')],
                                cwd=work, capture_output=True, timeout=120)
            self.assertEqual(ok.returncode, 0, ok.stdout + ok.stderr)
            manifest = json.loads(MANIFEST.read_text(encoding='utf-8'))
            manifest['instance'].update(c3_struct='probe::Probe', c3_fields={'rect': 'x', 'color': 'r'})
            attrs = [{'name': 'rect', 'location': 0, 'format': 'FLOAT32X4', 'size': 16, 'offset': 0},
                     {'name': 'color', 'location': 1, 'format': 'FLOAT32X4', 'size': 16, 'offset': 16}]
            (work / 'layout.c3').write_bytes(bs.generate_layout(manifest, 'm.json', attrs, ['atlas']))
            probes = (('float x, y, w, h, r, g, b, a; uint page;', 0),  # 36 B, fields at 0/16: green
                      ('float x, y, w, h, r, g, b, a;', 1),  # 32 B: stride assert red
                      ('float x, y, w, r, h, g, b, a; uint page;', 1))  # r at 12: field offset assert red
            for body, expect in probes:
                (work / 'probe.c3').write_text(f'module probe;\nstruct Probe {{ {body} }}\n', encoding='utf-8')
                run = subprocess.run([str(C3C), 'compile-only', '--no-obj', 'layout.c3', 'probe.c3'],
                                     cwd=work, capture_output=True, timeout=120)
                with self.subTest(body=body):
                    self.assertEqual(run.returncode != 0, bool(expect), run.stdout + run.stderr)
            self.assertIn(b'module tests::shader_fixture_layout;', layout)


if __name__ == '__main__':
    unittest.main()
