"""Slang `-reflection-json` -> normalized layout model, fitted to the declared pipeline layout (RQ-13 S3).

Reflection is tool output read capped (4 MiB) and parsed defensively: every node is type-checked, resource types
are allowlisted key by key (Slang flags it adds later -> red, never silently accepted). Seed: Ptah
`build-shaders.py` fit_bindings / _check_slot_type / _check_entry_node (same author, Apache-2.0), generalized from
one texture slot kind to the RQ-6 kinds in `layout.py`.

Rules (each violation -> ShaderError naming the entry, target and binding):
- Every module-global parameter (Slang lists all of them for every entry, used or not) must sit on a declared
  slot with the same name and exact kind + properties (shape, texel, access, stride); at most one per slot.
- No loose global uniforms (`uniform float x;` -> implicit `$Globals` buffer) and no entry-level uniforms
  (`void main(uniform float x)` -> implicit entry constant buffer): both bypass the declared layout.
- Push constants: SPIR-V `pushConstantBuffer` (plus Slang's shadow slot equal to the declared D3D slot), DXIL
  constant buffer at `register(b<d3d_register>, space<d3d_space>)`; name equal, reflected size <= declared.
- Model per target (sizes differ: SPIR-V push uses scalar layout, DXIL cbuffer packing):
  {"bindings": [...sorted by set, binding], "push_constants": {name, size} | null, "inputs": [...],
   "outputs": [...], "thread_group_size": [x, y, z] (compute only)}.
"""
from __future__ import annotations

import json

from . import ShaderError
from . import layout as lay

MAX_REFLECTION_BYTES = 4 << 20
MAX_DEPTH = 16
VARYING_KINDS = ('varyingInput', 'varyingOutput')
# D3D register class (DXIL binding kind) per declared kind; SPIR-V uses descriptorTableSlot for all.
DXIL_CLASS = {'uniform_buffer': 'constantBuffer', 'texture': 'shaderResource', 'storage_texture': 'unorderedAccess',
              'sampler': 'samplerState'}
SCALARS = {'float32': 'float', 'float16': 'half', 'int32': 'int', 'uint32': 'uint'}
TEXTURE_SHAPES = {'texture1D': '1d', 'texture2D': '2d', 'texture3D': '3d', 'textureCube': 'cube'}
RESOURCE_KEYS = {'kind', 'baseShape', 'resultType', 'sizes', 'access', 'array'}
CBUFFER_KEYS = {'kind', 'elementType', 'containerVarLayout', 'elementVarLayout', 'sizes'}
SAMPLER_KEYS = {'kind', 'sizes'}


def parse_json(data: bytes, where: str) -> dict:
    try:
        value = json.loads(data.decode('utf-8'))
    except (UnicodeDecodeError, ValueError, RecursionError) as error:
        raise ShaderError(f'{where}: reflection is not UTF-8 JSON: {error}') from None
    return _obj(value, where, 'root')


def _obj(value, where: str, what: str) -> dict:
    if not isinstance(value, dict):
        raise ShaderError(f'{where}: reflection {what} is not an object')
    return value


def _arr(value, where: str, what: str) -> list:
    if not isinstance(value, list):
        raise ShaderError(f'{where}: reflection {what} is not a list')
    return value


def _int(value, where: str, what: str) -> int:
    if type(value) is not int or value < 0:
        raise ShaderError(f'{where}: reflection {what} {value!r} is not a non-negative integer')
    return value


def _uniform_size(sizes, where: str, what: str) -> int:
    for item in _arr(sizes, where, f'{what} sizes'):
        item = _obj(item, where, f'{what} size')
        if item.get('kind') == 'uniform':
            return _int(item.get('value'), where, f'{what} size')
    raise ShaderError(f'{where}: reflection {what} has no uniform size')


def _value_type(ptype, where: str, what: str) -> str:
    """scalar / vector -> `float`, `uint3`, ...; anything else red."""
    ptype = _obj(ptype, where, what)
    if ptype.get('kind') == 'scalar':
        scalar, count = ptype.get('scalarType'), 1
    elif ptype.get('kind') == 'vector':
        scalar = _obj(ptype.get('elementType'), where, what).get('scalarType')
        count = ptype.get('elementCount')
    else:
        raise ShaderError(f'{where}: {what} type {ptype.get("kind")!r} unsupported (scalar or vector only)')
    if scalar not in SCALARS or type(count) is not int or not 1 <= count <= 4:
        raise ShaderError(f'{where}: {what} element {scalar}x{count} unsupported')
    return SCALARS[scalar] + (str(count) if count > 1 else '')


def _check_single(ptype: dict, where: str) -> None:
    for item in _arr(ptype.get('sizes', []), where, 'sizes'):
        item = _obj(item, where, 'size')
        if item.get('kind') != 'uniform' and item.get('value') != 1:
            raise ShaderError(f'{where}: occupies {item.get("value")!r} {item.get("kind")} slots '
                              '(resource arrays not yet: bindless tier later)')


def _describe(ptype, where: str) -> dict:
    """Reflected parameter type -> {kind, ...properties} in layout.py vocabulary."""
    ptype = _obj(ptype, where, 'type')
    kind = ptype.get('kind')
    if kind == 'constantBuffer':
        extra = sorted(set(ptype) - CBUFFER_KEYS)
        if extra:
            raise ShaderError(f'{where}: constant buffer type flags {extra} unsupported')
        _check_single(ptype, where)
        element = _obj(ptype.get('elementType'), where, 'elementType')
        return {'kind': 'uniform_buffer', 'size': _uniform_size(element.get('sizes', []), where, 'constant buffer')}
    if kind == 'samplerState':
        extra = sorted(set(ptype) - SAMPLER_KEYS)
        if extra:
            raise ShaderError(f'{where}: sampler type flags {extra} unsupported')
        # SamplerComparisonState reflects exactly like SamplerState (slang v2026.22): it fits a `sampler` slot.
        _check_single(ptype, where)
        return {'kind': 'sampler'}
    if kind != 'resource':
        what = {'array': 'resource arrays (bindless tier later)', 'parameterBlock': 'parameter blocks'}.get(
            kind, f'type kind {kind!r}')
        raise ShaderError(f'{where}: {what} not supported yet')
    extra = sorted(set(ptype) - RESOURCE_KEYS)
    if extra:
        raise ShaderError(f'{where}: resource type flags {extra} unsupported (multisample / combined not yet)')
    _check_single(ptype, where)
    access = ptype.get('access', 'read')
    if access not in ('read', 'readWrite'):
        raise ShaderError(f'{where}: resource access {access!r} unsupported')
    base = ptype.get('baseShape')
    array = ptype.get('array', False)
    if array not in (True, False):
        raise ShaderError(f'{where}: resource array flag {array!r} is not a bool')
    if base in TEXTURE_SHAPES:
        shape = TEXTURE_SHAPES[base] + ('_array' if array else '')
        if shape not in lay.SHAPES:
            raise ShaderError(f'{where}: texture shape {shape} unsupported')
        return {'kind': 'texture' if access == 'read' else 'storage_texture', 'shape': shape,
                'texel': _value_type(ptype.get('resultType'), where, 'texel')}
    if array:
        raise ShaderError(f'{where}: {base} with array flag unsupported')
    rw = 'read' if access == 'read' else 'read_write'
    if base == 'structuredBuffer':
        result = _obj(ptype.get('resultType'), where, 'resultType')
        return {'kind': 'storage_buffer', 'access': rw,
                'stride': _uniform_size(result.get('sizes', []), where, 'structured buffer element')}
    if base == 'byteAddressBuffer':
        return {'kind': 'storage_buffer', 'access': rw, 'stride': 0}
    raise ShaderError(f'{where}: resource shape {base!r} unsupported')


def _dxil_class(desc: dict) -> str:
    if desc['kind'] == 'storage_buffer':
        return 'shaderResource' if desc['access'] == 'read' else 'unorderedAccess'
    return DXIL_CLASS[desc['kind']]


def _location(binding: dict, where: str, name: str) -> tuple[int, int]:
    space = binding.get('space', 0)
    index = binding.get('index')
    return _int(space, where, f'{name} space'), _int(index, where, f'{name} index')


def _push_param(param: dict, bindings: list, target: str, layout: dict, where: str) -> dict | None:
    """Return the push-constant model if `param` is the push-constant block on `target`, else None."""
    push = layout['push_constants']
    kinds = [b.get('kind') for b in bindings]
    if target == 'spirv':
        if 'pushConstantBuffer' not in kinds:
            return None
        if push is None:
            raise ShaderError(f'{where}: push constants {param.get("name")!r} but the layout declares none')
        for b in bindings:
            if b.get('kind') == 'pushConstantBuffer':
                continue
            if b.get('kind') != 'descriptorTableSlot' or \
                    _location(b, where, 'push shadow') != (push['d3d_space'], push['d3d_register']):
                raise ShaderError(f'{where}: push constants {param.get("name")!r} carry extra binding {b!r}')
    else:
        if push is None or len(bindings) != 1 or kinds[0] != 'constantBuffer' or \
                _location(bindings[0], where, 'push') != (push['d3d_space'], push['d3d_register']):
            return None
    name = param.get('name')
    if name != push['name']:
        raise ShaderError(f'{where}: push constants named {name!r}; layout names them {push["name"]!r}')
    desc = _describe(param.get('type'), where)
    if desc['kind'] != 'uniform_buffer':
        raise ShaderError(f'{where}: push constants {name!r} are not a constant buffer')
    if desc['size'] > push['size']:
        raise ShaderError(f'{where}: push constants {name!r} reflect {desc["size"]} bytes > declared size '
                          f'{push["size"]}')
    return {'name': name, 'size': desc['size']}


def _check_entry_node(node, where: str, depth: int = 0) -> None:
    """Entry parameters / results carry only varying bindings (or none: system values). An entry-level `uniform`
    lands here, outside the global parameter list, and would bypass the layout fit."""
    node = _obj(node, where, 'entry parameter')
    if depth > MAX_DEPTH:
        raise ShaderError(f'{where}: entry parameter nesting too deep')
    name = node.get('name', 'result')
    if 'bindings' in node:
        raise ShaderError(f'{where}: entry-level parameter {name!r} has multiple bindings: off the layout')
    if 'binding' in node:
        kind = _obj(node['binding'], where, 'binding').get('kind')
        if kind not in VARYING_KINDS:
            raise ShaderError(f'{where}: entry-level uniform {name!r} (binding kind {kind}) is off the layout; '
                              'declare it globally on a layout slot or in push constants')
    ptype = _obj(node.get('type', {}), where, 'type')
    if ptype.get('kind') == 'struct':
        for field in _arr(ptype.get('fields', []), where, 'fields'):
            _check_entry_node(field, where, depth + 1)


def _varyings(node: dict, kind: str, out: list, where: str, sv: bool = True, depth: int = 0) -> None:
    if depth > MAX_DEPTH:
        raise ShaderError(f'{where}: varying nesting too deep')
    ptype = _obj(node.get('type', {}), where, 'type')
    if ptype.get('kind') == 'struct':
        for field in _arr(ptype.get('fields', []), where, 'fields'):
            _varyings(_obj(field, where, 'field'), kind, out, where, sv, depth + 1)
        return
    binding = _obj(node.get('binding', {}), where, 'binding')
    semantic = node.get('semanticName')
    if binding.get('kind') == kind:
        location = _int(binding.get('index'), where, 'varying location')
    elif sv and binding.get('kind') is None and isinstance(semantic, str) and semantic.upper().startswith('SV_'):
        location = None
    else:
        return  # other direction (an `out` parameter is listed with varyingOutput)
    name = node.get('name', 'result')
    index = node.get('semanticIndex', 0)
    out.append({'name': str(name), 'semantic': semantic if isinstance(semantic, str) else None,
                'semantic_index': _int(index, where, 'semantic index'), 'location': location,
                'type': _value_type(ptype, where, f'varying {name}')})


def _entry_point(reflection: dict, where: str) -> dict:
    points = _arr(reflection.get('entryPoints', []), where, 'entryPoints')
    if len(points) != 1:
        raise ShaderError(f'{where}: reflection must hold exactly one entry point')
    point = _obj(points[0], where, 'entry point')
    scope = _obj(point.get('scope', {'kind': 'none'}), where, 'entry scope')
    params = _arr(point.get('parameters', []), where, 'entry parameters')
    for param in params:
        _check_entry_node(param, where)
    if scope.get('kind', 'none') != 'none':
        raise ShaderError(f'{where}: entry-level uniforms (implicit {scope.get("kind")}) are off the layout')
    if 'result' in point:
        _check_entry_node(point['result'], where)
    inputs: list = []
    outputs: list = []
    for param in params:
        _varyings(_obj(param, where, 'entry parameter'), 'varyingInput', inputs, where)
        _varyings(param, 'varyingOutput', outputs, where, sv=False)  # `out` params
    if 'result' in point:
        _varyings(_obj(point['result'], where, 'result'), 'varyingOutput', outputs, where)
    model = {'inputs': inputs, 'outputs': outputs}
    if 'threadGroupSize' in point:
        size = _arr(point['threadGroupSize'], where, 'threadGroupSize')
        model['thread_group_size'] = [_int(v, where, 'thread group size') for v in size]
    return model


def fit(reflection: dict, target: str, layout_name: str, layout: dict, where: str) -> dict:
    """Normalize one entry x target reflection and check it is a subset of the declared layout. Returns the model."""
    scope = _obj(reflection.get('globalScope', {'kind': 'none'}), where, 'globalScope')
    params = _arr(reflection.get('parameters', []), where, 'parameters')
    loose = [p.get('name') for p in params if isinstance(p, dict) and
             isinstance(p.get('binding'), dict) and p['binding'].get('kind') == 'uniform']
    if loose or scope.get('kind', 'none') != 'none':
        raise ShaderError(f'{where}: loose global uniforms {loose} (implicit {scope.get("kind")}) are off layout '
                          f'{layout_name}; wrap them in a declared uniform buffer or push constants')
    bindings, taken, push = [], {}, None
    for param in params:
        param = _obj(param, where, 'parameter')
        name = param.get('name')
        if not isinstance(name, str):
            raise ShaderError(f'{where}: reflection parameter name {name!r} is not a string')
        here = f'{where}: binding {name}'
        if 'binding' in param:
            raw = [_obj(param['binding'], here, 'binding')]
        else:
            raw = [_obj(b, here, 'binding') for b in _arr(param.get('bindings', []), here, 'bindings')]
        model = _push_param(param, raw, target, layout, here)
        if model is not None:
            if push is not None:
                raise ShaderError(f'{here}: second push-constant block')
            push = model
            continue
        if len(raw) != 1:
            raise ShaderError(f'{here}: has {len(raw)} bindings (layout slots take one)')
        set_number, binding_number = _location(raw[0], here, 'binding')
        here = f'{where}: binding {name} (set {set_number} binding {binding_number})'
        declared = lay.slot(layout, set_number, binding_number)
        if declared is None:
            raise ShaderError(f'{here}: off layout {layout_name} (no such slot declared)')
        if (set_number, binding_number) in taken:
            raise ShaderError(f'{here}: slot already taken by {taken[(set_number, binding_number)]}')
        taken[(set_number, binding_number)] = name
        desc = _describe(param.get('type'), here)
        want_class = 'descriptorTableSlot' if target == 'spirv' else _dxil_class(desc)
        if raw[0].get('kind') != want_class:
            raise ShaderError(f'{here}: reflected binding kind {raw[0].get("kind")} != {want_class} for '
                              f'{desc["kind"]}')
        if desc['kind'] != declared['kind']:
            raise ShaderError(f'{here}: kind {desc["kind"]} != declared {declared["kind"]} in layout {layout_name}')
        for key in ('shape', 'texel', 'access', 'stride'):
            if key in desc and desc[key] != declared[key]:
                raise ShaderError(f'{here}: {key} {desc[key]!r} != declared {declared[key]!r} in layout '
                                  f'{layout_name}')
        if name != declared['name']:
            raise ShaderError(f'{here}: named {name!r}; layout {layout_name} names the slot {declared["name"]!r}')
        bindings.append({'set': set_number, 'binding': binding_number, **desc, 'name': name})
    model = {'bindings': sorted(bindings, key=lambda b: (b['set'], b['binding'])), 'push_constants': push}
    model.update(_entry_point(reflection, where))
    return model
