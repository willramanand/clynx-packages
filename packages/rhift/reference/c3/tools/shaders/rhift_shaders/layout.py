"""Declared pipeline layouts (manifest `layouts`, tool-side schema 1; RQ-13 S3, RQ-6 general binding model).

This schema is the contract M1 step 1.7 maps to `RhiftPipelineLayoutDesc`; keep it plain.

  "layouts": {
    "<layout name>": {
      "push_constants": {"name": "push", "size": 16, "d3d_space": 7, "d3d_register": 0},   # optional
      "sets": [                                                                            # optional, may be []
        {"set": 0, "bindings": [
          {"binding": 0, "name": "frame",  "kind": "uniform_buffer", "dynamic_offset": true},
          {"binding": 1, "name": "albedo", "kind": "texture", "shape": "2d", "texel": "float4"},
          {"binding": 2, "name": "img",    "kind": "storage_texture", "shape": "2d", "texel": "float4"},
          {"binding": 3, "name": "curves", "kind": "storage_buffer", "access": "read", "stride": 48},
          {"binding": 4, "name": "linear", "kind": "sampler", "static": {"filter": "linear", "address": "clamp"}}
        ]}
      ]
    }
  }

Slot identity is target-neutral (set, binding):
  - Vulkan / SPIR-V: descriptor set `set`, binding `binding`.
  - D3D12 / DXIL:    register space `set`, register `<class><binding>`; class by kind: uniform_buffer = b,
                     texture + storage_buffer read = t, storage_texture + storage_buffer read_write = u, sampler = s.
  Shaders therefore declare both forms with the same numbers:
    `[[vk::binding(1, 0)]] Texture2D<float4> albedo : register(t1, space0);`
  Push constants: Vulkan push-constant range [0, size); D3D12 root constants at `register(b<d3d_register>,
  space<d3d_space>)`, which must not coincide with any declared (set, binding). Shader:
    `[[vk::push_constant]] ConstantBuffer<Push> push : register(b0, space7);`

Kinds and their keys (all required unless marked):
  uniform_buffer   dynamic_offset (bool, optional, default false): bound with a per-draw dynamic offset.
  texture          shape (1d | 2d | 2d_array | 3d | cube | cube_array), texel (float|half|int|uint + optional 2..4).
  storage_texture  shape, texel (as texture; read-write).
  storage_buffer   access (read | read_write), stride (bytes, multiple of 4, <= 2048; 0 = raw byte-address buffer).
  sampler          static (optional, null = dynamic sampler): {"filter": linear | nearest,
                   "address": clamp | wrap | mirror}; D3D12 static sampler / Vulkan immutable sampler.
push_constants: name, size (4..128, multiple of 4; reflected size per target must be <= size), d3d_space,
d3d_register (0..63).
Names are identifiers, unique within a layout (push constants included); reflection names must equal them.
Not yet (red): resource arrays / bindless, multisampled textures, parameter blocks. Comparison samplers reflect
like plain samplers (undetectable) -> they fit a `sampler` slot; a static comparison sampler is not expressible yet.
"""
from __future__ import annotations

import re

from . import ShaderError

MAX_LAYOUTS = 32
MAX_SETS = 8
MAX_BINDINGS = 64
MAX_INDEX = 63
MAX_PUSH_BYTES = 128
MAX_STRIDE = 2048

KINDS = ('uniform_buffer', 'texture', 'storage_texture', 'storage_buffer', 'sampler')
SHAPES = ('1d', '2d', '2d_array', '3d', 'cube', 'cube_array')
TEXEL = re.compile(r'(float|half|int|uint)([234])?')
ACCESS = ('read', 'read_write')
FILTERS = ('linear', 'nearest')
ADDRESS = ('clamp', 'wrap', 'mirror')
NAME = re.compile(r'[A-Za-z_][A-Za-z0-9_]{0,63}')
LAYOUT_NAME = re.compile(r'[a-z_][a-z0-9_]{0,63}')

BASE_KEYS = {'binding', 'name', 'kind'}
KIND_KEYS = {
    'uniform_buffer': {'dynamic_offset'},
    'texture': {'shape', 'texel'},
    'storage_texture': {'shape', 'texel'},
    'storage_buffer': {'access', 'stride'},
    'sampler': {'static'},
}
LAYOUT_KEYS = {'push_constants', 'sets'}
SET_KEYS = {'set', 'bindings'}
PUSH_KEYS = {'name', 'size', 'd3d_space', 'd3d_register'}
STATIC_KEYS = {'filter', 'address'}


def _fail(message: str):
    raise ShaderError(f'manifest: {message}')


def _keys(obj, allowed: set, where: str, required: set = frozenset()) -> dict:
    if not isinstance(obj, dict):
        _fail(f'{where} must be an object')
    unknown = sorted(set(obj) - allowed)
    if unknown:
        _fail(f'{where}: unknown keys {unknown}')
    missing = sorted(required - set(obj))
    if missing:
        _fail(f'{where} lacks {missing}')
    return obj


def _int(value, low: int, high: int, where: str) -> int:
    if type(value) is not int or not low <= value <= high:
        _fail(f'{where} {value!r} must be an integer {low}..{high}')
    return value


def _choice(value, options: tuple, where: str) -> str:
    if not isinstance(value, str) or value not in options:
        _fail(f'{where} {value!r} must be one of {list(options)}')
    return value


def _binding(obj, where: str) -> dict:
    if not isinstance(obj, dict):
        _fail(f'{where} must be an object')
    kind = _choice(obj.get('kind'), KINDS, f'{where}.kind')
    required = BASE_KEYS | (KIND_KEYS[kind] - {'dynamic_offset', 'static'})
    obj = _keys(obj, BASE_KEYS | KIND_KEYS[kind], where, required)
    name = obj['name']
    if not isinstance(name, str) or not NAME.fullmatch(name):
        _fail(f'{where}.name {name!r} must be an identifier')
    out = {'binding': _int(obj['binding'], 0, MAX_INDEX, f'{where}.binding'), 'name': name, 'kind': kind}
    if kind == 'uniform_buffer':
        dynamic = obj.get('dynamic_offset', False)
        if not isinstance(dynamic, bool):
            _fail(f'{where}.dynamic_offset must be a bool')
        out['dynamic_offset'] = dynamic
    elif kind in ('texture', 'storage_texture'):
        out['shape'] = _choice(obj['shape'], SHAPES, f'{where}.shape')
        texel = obj['texel']
        if not isinstance(texel, str) or not TEXEL.fullmatch(texel):
            _fail(f'{where}.texel {texel!r} must be float|half|int|uint with optional 2..4')
        out['texel'] = texel
    elif kind == 'storage_buffer':
        out['access'] = _choice(obj['access'], ACCESS, f'{where}.access')
        stride = _int(obj['stride'], 0, MAX_STRIDE, f'{where}.stride')
        if stride % 4:
            _fail(f'{where}.stride {stride} must be a multiple of 4 (0 = byte-address buffer)')
        out['stride'] = stride
    else:
        static = obj.get('static')
        if static is not None:
            static = _keys(static, STATIC_KEYS, f'{where}.static', STATIC_KEYS)
            static = {'filter': _choice(static['filter'], FILTERS, f'{where}.static.filter'),
                      'address': _choice(static['address'], ADDRESS, f'{where}.static.address')}
        out['static'] = static
    return out


def _push(obj, where: str) -> dict:
    obj = _keys(obj, PUSH_KEYS, where, PUSH_KEYS)
    if not isinstance(obj['name'], str) or not NAME.fullmatch(obj['name']):
        _fail(f'{where}.name {obj["name"]!r} must be an identifier')
    size = _int(obj['size'], 4, MAX_PUSH_BYTES, f'{where}.size')
    if size % 4:
        _fail(f'{where}.size {size} must be a multiple of 4')
    return {'name': obj['name'], 'size': size, 'd3d_space': _int(obj['d3d_space'], 0, MAX_INDEX, f'{where}.d3d_space'),
            'd3d_register': _int(obj['d3d_register'], 0, MAX_INDEX, f'{where}.d3d_register')}


def _layout(obj, where: str) -> dict:
    obj = _keys(obj, LAYOUT_KEYS, where)
    raw_sets = obj.get('sets', [])
    if not isinstance(raw_sets, list) or len(raw_sets) > MAX_SETS:
        _fail(f'{where}.sets must be a list of at most {MAX_SETS}')
    sets, names = [], set()
    for set_index, raw in enumerate(raw_sets):
        set_where = f'{where}.sets[{set_index}]'
        raw = _keys(raw, SET_KEYS, set_where, SET_KEYS)
        number = _int(raw['set'], 0, MAX_SETS - 1, f'{set_where}.set')
        if any(s['set'] == number for s in sets):
            _fail(f'{set_where}.set {number} duplicated')
        if not isinstance(raw['bindings'], list) or len(raw['bindings']) > MAX_BINDINGS:
            _fail(f'{set_where}.bindings must be a list of at most {MAX_BINDINGS}')
        bindings = []
        for b_index, b_raw in enumerate(raw['bindings']):
            binding = _binding(b_raw, f'{set_where}.bindings[{b_index}]')
            if any(b['binding'] == binding['binding'] for b in bindings):
                _fail(f'{set_where}: binding {binding["binding"]} duplicated')
            if binding['name'] in names:
                _fail(f'{where}: name {binding["name"]!r} duplicated')
            names.add(binding['name'])
            bindings.append(binding)
        sets.append({'set': number, 'bindings': sorted(bindings, key=lambda b: b['binding'])})
    push = None
    if obj.get('push_constants') is not None:
        push = _push(obj['push_constants'], f'{where}.push_constants')
        if push['name'] in names:
            _fail(f'{where}: name {push["name"]!r} duplicated')
        for s in sets:
            if s['set'] == push['d3d_space'] and any(b['binding'] == push['d3d_register'] for b in s['bindings']):
                _fail(f'{where}.push_constants: D3D slot space {push["d3d_space"]} register {push["d3d_register"]} '
                      f'coincides with declared set {s["set"]} binding {push["d3d_register"]}')
    return {'push_constants': push, 'sets': sorted(sets, key=lambda s: s['set'])}


def parse_layouts(obj) -> dict:
    if not isinstance(obj, dict) or not 0 < len(obj) <= MAX_LAYOUTS:
        _fail(f'layouts must be an object of 1..{MAX_LAYOUTS} named layouts')
    out = {}
    for name in sorted(obj):
        if not isinstance(name, str) or not LAYOUT_NAME.fullmatch(name):
            _fail(f'layout name {name!r} must match {LAYOUT_NAME.pattern}')
        out[name] = _layout(obj[name], f'layouts.{name}')
    return out


def slot(layout: dict, set_number: int, binding_number: int) -> dict | None:
    for s in layout['sets']:
        if s['set'] == set_number:
            for b in s['bindings']:
                if b['binding'] == binding_number:
                    return b
    return None
