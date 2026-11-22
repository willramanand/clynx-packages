"""Reflection -> declared pipeline layout (RQ-13 S3): layout schema, fit rules on canned reflection, real compiles.

Canned cases run without tools. Real-tool cases (off-layout binding, wrong kind, wrong shape, entry-level uniform,
loose global uniform) build a temp copy of fixtures/basic with one edit each and must be red with a message naming
the entry, the binding and the reason; they skip with a reason when the pinned tools are not fetched.
"""
from __future__ import annotations

import copy
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
FIXTURES = Path(__file__).resolve().parent / 'fixtures'
sys.path.insert(0, str(ROOT / 'tools' / 'shaders'))

from rhift_shaders import ShaderError, ToolchainError  # noqa: E402
from rhift_shaders import compile as cm  # noqa: E402
from rhift_shaders import layout as lay  # noqa: E402
from rhift_shaders import manifest as mf  # noqa: E402
from rhift_shaders import reflect as rf  # noqa: E402
from rhift_shaders import toolchain as tc  # noqa: E402


def fixture_manifest() -> dict:
    return json.loads((FIXTURES / 'basic' / 'shaders.json').read_text(encoding='utf-8'))


def raster(**changes) -> dict:
    layout = copy.deepcopy(fixture_manifest()['layouts']['raster'])
    layout.update(changes)
    return layout


def raster_bindings(*bindings) -> dict:
    return raster(sets=[{'set': 0, 'bindings': list(bindings)}])


TEX = {'binding': 1, 'name': 'albedo', 'kind': 'texture', 'shape': '2d', 'texel': 'float4'}


class LayoutSchema(unittest.TestCase):
    def test_fixture_layouts_normalized(self):
        layouts = mf.load(FIXTURES / 'basic' / 'shaders.json')['layouts']
        self.assertEqual(sorted(layouts), ['compute', 'raster'])
        frame = layouts['raster']['sets'][0]['bindings'][0]
        self.assertEqual(frame, {'binding': 0, 'name': 'frame', 'kind': 'uniform_buffer', 'dynamic_offset': True})
        self.assertIsNone(layouts['compute']['push_constants'])

    def test_defaults_filled(self):
        layouts = lay.parse_layouts({'l': {'sets': [{'set': 1, 'bindings': [
            {'binding': 0, 'name': 'u', 'kind': 'uniform_buffer'},
            {'binding': 1, 'name': 's', 'kind': 'sampler'}]}]}})
        self.assertEqual(layouts['l']['sets'][0]['bindings'][0]['dynamic_offset'], False)
        self.assertIsNone(layouts['l']['sets'][0]['bindings'][1]['static'])

    def test_bad_layouts_rejected(self):
        cases = {
            'no layouts': {},
            'layout name upper': {'Main': {}},
            'unknown layout key': {'l': {'tables': []}},
            'unknown kind': {'l': raster_bindings({**TEX, 'kind': 'image'})},
            'texture lacks shape': {'l': raster_bindings({k: v for k, v in TEX.items() if k != 'shape'})},
            'bad shape': {'l': raster_bindings({**TEX, 'shape': '2d_ms'})},
            'bad texel': {'l': raster_bindings({**TEX, 'texel': 'float5'})},
            'key of other kind': {'l': raster_bindings({**TEX, 'stride': 4})},
            'stride not 4-aligned': {'l': raster_bindings({'binding': 0, 'name': 'b', 'kind': 'storage_buffer',
                                                           'access': 'read', 'stride': 6})},
            'stride too big': {'l': raster_bindings({'binding': 0, 'name': 'b', 'kind': 'storage_buffer',
                                                     'access': 'read', 'stride': 4096})},
            'bad access': {'l': raster_bindings({'binding': 0, 'name': 'b', 'kind': 'storage_buffer',
                                                 'access': 'write', 'stride': 4})},
            'dynamic_offset not bool': {'l': raster_bindings({'binding': 0, 'name': 'u', 'kind': 'uniform_buffer',
                                                              'dynamic_offset': 1})},
            'static sampler bad filter': {'l': raster_bindings({'binding': 0, 'name': 's', 'kind': 'sampler',
                                                                'static': {'filter': 'cubic', 'address': 'clamp'}})},
            'static sampler missing key': {'l': raster_bindings({'binding': 0, 'name': 's', 'kind': 'sampler',
                                                                 'static': {'filter': 'linear'}})},
            'duplicate binding': {'l': raster_bindings(TEX, {**TEX, 'name': 'other'})},
            'duplicate name': {'l': raster_bindings(TEX, {**TEX, 'binding': 2})},
            'binding index bool': {'l': raster_bindings({**TEX, 'binding': True})},
            'binding index too big': {'l': raster_bindings({**TEX, 'binding': 64})},
            'set too big': {'l': raster(sets=[{'set': 8, 'bindings': []}])},
            'duplicate set': {'l': raster(sets=[{'set': 0, 'bindings': []}, {'set': 0, 'bindings': []}])},
            'push size too big': {'l': raster(push_constants={'name': 'p', 'size': 132, 'd3d_space': 7,
                                                              'd3d_register': 0})},
            'push size unaligned': {'l': raster(push_constants={'name': 'p', 'size': 10, 'd3d_space': 7,
                                                                'd3d_register': 0})},
            'push lacks d3d slot': {'l': raster(push_constants={'name': 'p', 'size': 16})},
            'push slot coincides': {'l': raster(push_constants={'name': 'p', 'size': 16, 'd3d_space': 0,
                                                                'd3d_register': 1})},
            'push name clash': {'l': raster(push_constants={'name': 'albedo', 'size': 16, 'd3d_space': 7,
                                                            'd3d_register': 0})},
        }
        for label, layouts in cases.items():
            with self.subTest(label):
                with self.assertRaises(ShaderError):
                    lay.parse_layouts(layouts)

    def test_manifest_entry_layout_required_and_declared(self):
        for label, change in {'missing': None, 'undeclared': 'nope', 'not string': ['raster']}.items():
            with self.subTest(label):
                data = fixture_manifest()
                if change is None:
                    del data['entries'][0]['layout']
                else:
                    data['entries'][0]['layout'] = change
                with self.assertRaisesRegex(ShaderError, 'layout'):
                    mf.parse(json.dumps(data).encode())
        data = fixture_manifest()
        del data['layouts']
        with self.assertRaisesRegex(ShaderError, 'lacks layouts'):
            mf.parse(json.dumps(data).encode())


# ---------------------------------------------------------------- canned reflection (shape of slang v2026.22)

def _vec(scalar: str, count: int) -> dict:
    return {'kind': 'vector', 'elementCount': count, 'elementType': {'kind': 'scalar', 'scalarType': scalar}}


def _cbuffer(name: str, binding: dict, size: int) -> dict:
    return {'name': name, 'binding': binding,
            'type': {'kind': 'constantBuffer', 'elementType': {'kind': 'struct', 'name': 'S', 'fields': [],
                                                               'sizes': [{'kind': 'uniform', 'value': size}]}}}


def _texture(name: str, binding: dict, **flags) -> dict:
    return {'name': name, 'binding': binding,
            'type': {'kind': 'resource', 'baseShape': 'texture2D', 'resultType': _vec('float32', 4),
                     'sizes': [{'kind': binding['kind'], 'value': 1}], **flags}}


def canned(target: str, *extra, entry_params=None, scope=None) -> dict:
    """tri_ps-like reflection: frame cbuffer, albedo texture, sampler, push constants."""
    spirv = target == 'spirv'
    slot = (lambda i: {'kind': 'descriptorTableSlot', 'index': i}) if spirv else None
    params = [
        _cbuffer('frame', slot(0) if spirv else {'kind': 'constantBuffer', 'index': 0}, 80),
        _texture('albedo', slot(1) if spirv else {'kind': 'shaderResource', 'index': 1}),
        {'name': 'linear_clamp', 'binding': slot(2) if spirv else {'kind': 'samplerState', 'index': 2},
         'type': {'kind': 'samplerState'}},
    ]
    push = _cbuffer('push', {}, 16 if spirv else 12)
    del push['binding']
    if spirv:
        push['bindings'] = [{'kind': 'pushConstantBuffer', 'index': 0},
                            {'kind': 'descriptorTableSlot', 'space': 7, 'index': 0}]
    else:
        push['binding'] = {'kind': 'constantBuffer', 'space': 7, 'index': 0}
    params.append(push)
    params.extend(extra)
    point = {'name': 'ps_main', 'stage': 'fragment', 'scope': scope or {'kind': 'none'},
             'parameters': entry_params if entry_params is not None else [
                 {'name': 'uv', 'binding': {'kind': 'varyingInput', 'index': 0}, 'semanticName': 'TEXCOORD',
                  'type': _vec('float32', 2)}],
             'result': {'binding': {'kind': 'varyingOutput', 'index': 0}, 'semanticName': 'SV_TARGET',
                        'type': _vec('float32', 4)}}
    return {'parameters': params, 'globalScope': {'kind': 'none'}, 'entryPoints': [point]}


def fit(reflection: dict, target: str, layout: dict | None = None) -> dict:
    layout = lay.parse_layouts({'raster': layout or raster()})['raster']
    return rf.fit(reflection, target, 'raster', layout, f'entry tri_ps [{target}]')


class CannedFit(unittest.TestCase):
    def test_happy_both_targets(self):
        for target in ('spirv', 'dxil'):
            with self.subTest(target):
                model = fit(canned(target), target)
                self.assertEqual([b['name'] for b in model['bindings']], ['frame', 'albedo', 'linear_clamp'])
                self.assertEqual(model['push_constants'], {'name': 'push', 'size': 16 if target == 'spirv' else 12})
                self.assertEqual(model['inputs'][0]['location'], 0)

    def red(self, pattern: str, reflection: dict, target: str = 'dxil', layout: dict | None = None):
        with self.assertRaisesRegex(ShaderError, pattern):
            fit(reflection, target, layout)

    def test_off_layout_binding(self):
        self.red(r'entry tri_ps \[dxil\]: binding extra \(set 0 binding 5\): off layout raster',
                 canned('dxil', _texture('extra', {'kind': 'shaderResource', 'index': 5})))
        self.red(r'binding extra \(set 3 binding 1\): off layout',
                 canned('spirv', _texture('extra', {'kind': 'descriptorTableSlot', 'space': 3, 'index': 1})), 'spirv')

    def test_wrong_kind(self):
        layout = raster_bindings({'binding': 0, 'name': 'frame', 'kind': 'uniform_buffer'},
                                 {'binding': 1, 'name': 'albedo', 'kind': 'storage_buffer', 'access': 'read',
                                  'stride': 16},
                                 {'binding': 2, 'name': 'linear_clamp', 'kind': 'sampler'})
        self.red(r'binding albedo \(set 0 binding 1\): kind texture != declared storage_buffer', canned('spirv'),
                 'spirv', layout)

    def test_rw_texture_is_not_a_texture(self):
        rw = canned('spirv')
        rw['parameters'][1]['type']['access'] = 'readWrite'
        self.red(r'binding albedo .*kind storage_texture != declared texture', rw, 'spirv')

    def test_wrong_shape_and_texel(self):
        self.red(r"binding albedo \(set 0 binding 1\): shape '2d' != declared '2d_array'", canned('dxil'), 'dxil',
                 raster_bindings({'binding': 0, 'name': 'frame', 'kind': 'uniform_buffer'},
                                 {**TEX, 'shape': '2d_array'},
                                 {'binding': 2, 'name': 'linear_clamp', 'kind': 'sampler'}))
        self.red(r"texel 'float4' != declared 'uint'", canned('dxil'), 'dxil',
                 raster_bindings({'binding': 0, 'name': 'frame', 'kind': 'uniform_buffer'},
                                 {**TEX, 'texel': 'uint'},
                                 {'binding': 2, 'name': 'linear_clamp', 'kind': 'sampler'}))

    def test_wrong_d3d_register_class(self):
        reflection = canned('dxil')
        reflection['parameters'][1]['binding']['kind'] = 'unorderedAccess'
        self.red(r'binding albedo .*reflected binding kind unorderedAccess != shaderResource', reflection)

    def test_name_mismatch(self):
        reflection = canned('dxil')
        reflection['parameters'][1]['name'] = 'diffuse'
        self.red(r"binding diffuse .*named 'diffuse'; layout raster names the slot 'albedo'", reflection)

    def test_two_parameters_on_one_slot(self):
        self.red(r'binding albedo2 \(set 0 binding 1\): slot already taken by albedo',
                 canned('spirv', _texture('albedo2', {'kind': 'descriptorTableSlot', 'index': 1})), 'spirv')

    def test_entry_level_uniform(self):
        for target, scope_binding in (('spirv', 'pushConstantBuffer'), ('dxil', 'constantBuffer')):
            with self.subTest(target):
                params = [{'name': 'bias', 'binding': {'kind': 'uniform', 'offset': 0, 'size': 4},
                           'type': {'kind': 'scalar', 'scalarType': 'float32'}}]
                self.red(r"entry tri_ps \[.*\]: entry-level uniform 'bias'",
                         canned(target, entry_params=params,
                                scope={'kind': 'constantBuffer', 'binding': {'kind': scope_binding, 'index': 0}}),
                         target)

    def test_entry_scope_alone_red(self):
        self.red(r'entry-level uniforms \(implicit constantBuffer\)',
                 canned('dxil', scope={'kind': 'constantBuffer', 'binding': {'kind': 'constantBuffer', 'index': 0}}))

    def test_loose_global_uniform(self):
        reflection = canned('spirv', {'name': 'loose', 'binding': {'kind': 'uniform', 'offset': 0, 'size': 4},
                                      'type': {'kind': 'scalar', 'scalarType': 'float32'}})
        reflection['globalScope'] = {'kind': 'constantBuffer', 'binding': {'kind': 'descriptorTableSlot', 'index': 0}}
        self.red(r"loose global uniforms \['loose'\]", reflection, 'spirv')

    def test_push_constant_rules(self):
        too_big = canned('spirv')
        too_big['parameters'][3]['type']['elementType']['sizes'][0]['value'] = 20
        self.red(r'push constants .push. reflect 20 bytes > declared size 16', too_big, 'spirv')
        renamed = canned('dxil')
        renamed['parameters'][3]['name'] = 'consts'
        self.red(r"push constants named 'consts'; layout names them 'push'", renamed)
        self.red(r'push constants .push. but the layout declares none', canned('spirv'), 'spirv',
                 raster(push_constants=None))
        moved = canned('spirv')
        moved['parameters'][3]['bindings'][1]['space'] = 6
        self.red(r'push constants .push. carry extra binding', moved, 'spirv')
        # DXIL: a constant buffer off the declared D3D push slot is an ordinary (off-layout) binding
        wrong_slot = canned('dxil')
        wrong_slot['parameters'][3]['binding']['space'] = 6
        self.red(r'binding push \(set 6 binding 0\): off layout raster', wrong_slot)

    def test_unsupported_resource_forms(self):
        cases = {
            'multisample flag': (_texture('albedo', {'kind': 'shaderResource', 'index': 1}, multisample=True),
                                 r'flags \[.multisample.\] unsupported'),
            'resource array': ({'name': 'albedo', 'binding': {'kind': 'shaderResource', 'index': 1},
                                'type': {'kind': 'array', 'elementCount': 4}}, 'resource arrays'),
            'parameter block': ({'name': 'albedo', 'binding': {'kind': 'shaderResource', 'index': 1},
                                 'type': {'kind': 'parameterBlock'}}, 'parameter blocks not supported'),
            'slot count': (_texture('albedo', {'kind': 'shaderResource', 'index': 1}), 'occupies 4'),
        }
        for label, (param, pattern) in cases.items():
            with self.subTest(label):
                reflection = canned('dxil')
                if label == 'slot count':
                    param['type']['sizes'] = [{'kind': 'shaderResource', 'value': 4}]
                reflection['parameters'][1] = param
                self.red(pattern, reflection)

    def test_malformed_reflection_red(self):
        for label, data in {'not json': b'{', 'not object': b'[]', 'deep': b'[' * 100000}.items():
            with self.subTest(label):
                with self.assertRaises(ShaderError):
                    rf.parse_json(data, 'w')
        broken = canned('dxil')
        broken['parameters'][1]['binding']['index'] = -1
        self.red('not a non-negative integer', broken)
        two = canned('dxil')
        two['entryPoints'].append(two['entryPoints'][0])
        self.red('exactly one entry point', two)


# ---------------------------------------------------------------- real compiles

def _toolchain():
    try:
        return tc.verify_tools(ROOT)
    except ToolchainError as error:
        if 'not fetched' in str(error):
            raise unittest.SkipTest(f'shader tools not fetched: {error}')
        raise


class RealLayout(unittest.TestCase):
    """Each case: temp copy of fixtures/basic, one edit, one entry built -> red naming entry + binding + reason."""

    @classmethod
    def setUpClass(cls):
        _toolchain()
        cls.temp = tempfile.TemporaryDirectory(prefix='rhift-layout-')
        cls.dir = Path(cls.temp.name)

    @classmethod
    def tearDownClass(cls):
        cls.temp.cleanup()

    def variant(self, label: str, entry: str, edit_manifest=None, edit_source=None) -> Path:
        dest = self.dir / label
        shutil.copytree(FIXTURES / 'basic', dest)
        shutil.rmtree(dest / 'out', ignore_errors=True)
        data = fixture_manifest()
        data['entries'] = [e for e in data['entries'] if e['name'] == entry]
        if edit_manifest:
            edit_manifest(data)
        (dest / 'shaders.json').write_text(json.dumps(data, indent=2), encoding='utf-8')
        if edit_source:
            name, old, new = edit_source
            text = (dest / name).read_text(encoding='utf-8')
            self.assertIn(old, text)
            (dest / name).write_text(text.replace(old, new), encoding='utf-8')
        return dest / 'shaders.json'

    def red(self, manifest: Path, *needles: str):
        with self.assertRaises(ShaderError) as caught:
            cm.build(manifest, ROOT)
        message = str(caught.exception)
        for needle in needles:
            self.assertIn(needle, message)

    @staticmethod
    def _albedo(data: dict) -> dict:
        return data['layouts']['raster']['sets'][0]['bindings'][1]

    def test_happy_single_entry(self):
        files = cm.build(self.variant('happy', 'tri_ps'), ROOT)
        lock = json.loads(files['shaders.lock.json'])
        self.assertEqual(lock['entries']['tri_ps']['reflection']['dxil']['bindings'][1]['name'], 'albedo')

    def test_off_layout_binding_red(self):
        def drop(data):
            data['layouts']['raster']['sets'][0]['bindings'].pop(1)
        self.red(self.variant('off', 'tri_ps', drop), 'entry tri_ps [dxil]', 'binding albedo (set 0 binding 1)',
                 'off layout raster')

    def test_wrong_kind_red(self):
        def as_buffer(data):
            data['layouts']['raster']['sets'][0]['bindings'][1] = {
                'binding': 1, 'name': 'albedo', 'kind': 'storage_buffer', 'access': 'read', 'stride': 16}
        self.red(self.variant('kind', 'tri_ps', as_buffer), 'entry tri_ps [dxil]', 'binding albedo',
                 'kind texture != declared storage_buffer')

    def test_wrong_shape_red(self):
        def as_array(data):
            self._albedo(data)['shape'] = '2d_array'
        self.red(self.variant('shape', 'tri_ps', as_array), 'entry tri_ps [dxil]', 'binding albedo',
                 "shape '2d' != declared '2d_array'")

    def test_entry_level_uniform_red(self):
        edit = ('fill.slang', 'void cs_main(uint3 id : SV_DispatchThreadID) {\n    data[id.x] = id.x * 2u',
                'void cs_main(uint3 id : SV_DispatchThreadID, uniform uint bias) {\n    data[id.x] = id.x * bias')
        self.red(self.variant('entry_uniform', 'fill_cs', edit_source=edit), 'entry fill_cs [dxil]',
                 "entry-level uniform 'bias'")

    def test_loose_global_uniform_red(self):
        # declared, never used: Slang still lists it for the entry -> red (all module globals are checked)
        edit = ('fill.slang', '[shader("compute")]\n[numthreads(64, 1, 1)]\nvoid cs_main(',
                'uniform uint loose_bias;\n\n[shader("compute")]\n[numthreads(64, 1, 1)]\nvoid cs_main(')
        self.red(self.variant('loose', 'fill_cs', edit_source=edit), 'entry fill_cs [dxil]',
                 "loose global uniforms ['loose_bias']")


if __name__ == '__main__':
    unittest.main()
