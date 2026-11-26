#!/usr/bin/env python3
"""Offline Slang shader build: DXIL + SPIR-V blobs, generated C3 layout, hash lock (E-RHI R1.1).

Stdlib only; run as `python -I tools/build-shaders.py --manifest DIR/shaders.json [--check | --verify-lock]`.
Design: docs/architecture/gpu-rhi.md §3 Shaders, §Format (lock schema 1), §Security review R1.1;
pins + hazards: docs/architecture/gpu-rhi-r1.1-pins.md.

Chain per entry x target: hash-check pinned tools -> slangc (argv list, clean env, explicit -dxc-path)
-> SPIR-V Index-0 patch (fix b) -> SPIR-V version assert + validator -> reflection fit to the manifest's
shared layout -> generated C3 layout -> lock. `--check` reruns the whole chain and byte-compares every committed
output; `--verify-lock` only re-hashes committed outputs against the lock (no tools needed).

Inputs read from tools (reflection JSON, depfiles, blobs) are size-bounded before parsing.
"""
from __future__ import annotations

import argparse
import ctypes
import hashlib
import json
import os
import re
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
LOCK_SCHEMA = 1
MANIFEST_SCHEMA = 1
MAX_MANIFEST_BYTES = 64 << 10
MAX_SOURCE_BYTES = 1 << 20
MAX_BLOB_BYTES = 16 << 20
MAX_REFLECTION_BYTES = 4 << 20
MAX_DEPFILE_BYTES = 1 << 20
MAX_TOOL_OUTPUT = 64 << 10
MAX_ENTRIES = 64
TOOL_TIMEOUT = 120

SLANG_FILES = ('slangc.exe', 'slang-compiler.dll', 'slang-glslang.dll', 'slang-glsl-module.dll')
DXC_FILES = ('dxcompiler.dll',)
TOOL_DIR_EXTRAS = ('pins.txt', 'licenses')

COMMON_FLAGS = ('-warnings-as-errors', 'all', '-fvk-use-entrypoint-name', '-matrix-layout-row-major')
TARGETS = {
    'spirv': {'ext': 'spv', 'profile': 'spirv_1_5', 'defines': {'PTAH_VERTEX_ID': 'SV_VulkanVertexID'}},
    'dxil': {'ext': 'dxil', 'profile': 'sm_6_0', 'defines': {'PTAH_VERTEX_ID': 'SV_VertexID'}},
}
STAGES = ('vertex', 'fragment')
NAME_RE = re.compile(r'^[a-z_][a-z0-9_]{0,63}$')
MODULE_RE = re.compile(r'^[a-z_][a-z0-9_]*(::[a-z_][a-z0-9_]*)*$')
STRUCT_RE = re.compile(r'^([a-z_][a-z0-9_]*::)*[A-Z][A-Za-z0-9_]*$')

SPIRV_MAGIC = 0x07230203
SPIRV_VERSION = 0x00010500
OP_DECORATE = 71
OP_VARIABLE = 59
DECORATION_LOCATION = 30
DECORATION_INDEX = 32
STORAGE_OUTPUT = 3

# Reflection binding kind per target for each shared-layout slot kind.
SLOT_KINDS = {
    'texture2D': {'spirv': 'descriptorTableSlot', 'dxil': 'shaderResource'},
}
# Vertex attribute formats: (scalarType, elementCount) -> (C3 enum name, bytes).
FORMATS = {
    ('float32', 1): ('FLOAT32', 4), ('float32', 2): ('FLOAT32X2', 8),
    ('float32', 3): ('FLOAT32X3', 12), ('float32', 4): ('FLOAT32X4', 16),
    ('uint32', 1): ('UINT32', 4), ('uint32', 2): ('UINT32X2', 8),
    ('uint32', 3): ('UINT32X3', 12), ('uint32', 4): ('UINT32X4', 16),
    ('int32', 1): ('SINT32', 4), ('int32', 2): ('SINT32X2', 8),
    ('int32', 3): ('SINT32X3', 12), ('int32', 4): ('SINT32X4', 16),
}
FORMAT_ENUM = [name for name, _ in FORMATS.values()]


class ShaderError(Exception):
    pass


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_bounded(path: Path, limit: int, what: str) -> bytes:
    try:
        size = path.stat().st_size
    except OSError as error:
        raise ShaderError(f'{what}: cannot stat {path}: {error}') from error
    if size > limit:
        raise ShaderError(f'{what}: {path.name} is {size} bytes (cap {limit})')
    with path.open('rb') as handle:
        data = handle.read(limit + 1)
    if len(data) > limit:
        raise ShaderError(f'{what}: {path.name} grew past cap {limit}')
    return data


def load_json_bounded(path: Path, limit: int, what: str):
    data = read_bounded(path, limit, what)
    try:
        return json.loads(data.decode('utf-8'))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise ShaderError(f'{what}: {path.name} is not JSON: {error}') from error


# ---------------------------------------------------------------- SPIR-V

def spirv_words(blob: bytes) -> list[int]:
    if len(blob) % 4 or len(blob) < 20:
        raise ShaderError('SPIR-V: module size is not a whole number of words or lacks a header')
    words = list(struct.unpack(f'<{len(blob) // 4}I', blob))
    if words[0] != SPIRV_MAGIC:
        raise ShaderError('SPIR-V: bad magic (little-endian module expected)')
    return words


def spirv_instructions(words: list[int]):
    """Yield (offset, opcode, operand words) after the 5-word header; reject wc==0 and overruns."""
    offset = 5
    while offset < len(words):
        count, opcode = words[offset] >> 16, words[offset] & 0xFFFF
        if count == 0:
            raise ShaderError(f'SPIR-V: zero word count at word {offset}')
        if offset + count > len(words):
            raise ShaderError(f'SPIR-V: instruction at word {offset} overruns the module')
        yield offset, opcode, words[offset + 1:offset + count]
        offset += count


def patch_index0(blob: bytes) -> tuple[bytes, str]:
    """Fix (b): add `OpDecorate <loc L output> Index 0` beside the Index 1 output at L. Returns (blob, note)."""
    words = spirv_words(blob)
    locations: dict[int, tuple[int, int]] = {}  # id -> (location, offset of its Location decoration)
    indices: dict[int, int] = {}
    outputs: set[int] = set()
    for offset, opcode, ops in spirv_instructions(words):
        if opcode == OP_DECORATE and len(ops) >= 3:
            if ops[1] == DECORATION_LOCATION:
                locations[ops[0]] = (ops[2], offset)
            elif ops[1] == DECORATION_INDEX:
                indices[ops[0]] = ops[2]
        elif opcode == OP_VARIABLE and len(ops) >= 3 and ops[2] == STORAGE_OUTPUT:
            outputs.add(ops[1])
    inserts: list[tuple[int, int]] = []
    notes: list[str] = []
    for var in sorted(outputs):
        if indices.get(var) != 1 or var not in locations:
            continue
        loc = locations[var][0]
        partners = [o for o in sorted(outputs) if o != var and o in locations and locations[o][0] == loc]
        if len(partners) != 1:
            raise ShaderError(f'SPIR-V: Index 1 output %{var} at location {loc} has {len(partners)} partners')
        partner = partners[0]
        if partner in indices:
            if indices[partner] == 0:
                notes.append(f'output %{partner} already has Index 0: upstream fixed, drop the Index-0 patch')
                continue
            raise ShaderError(f'SPIR-V: partner %{partner} at location {loc} has Index {indices[partner]}')
        decoration_offset = locations[partner][1]
        inserts.append((decoration_offset + (words[decoration_offset] >> 16), partner))
    for at, var in sorted(inserts, reverse=True):
        words[at:at] = [(4 << 16) | OP_DECORATE, var, DECORATION_INDEX, 0]
    note = '; '.join(notes) if notes else (f'inserted Index 0 x{len(inserts)}' if inserts else '')
    return struct.pack(f'<{len(words)}I', *words), note


def check_spirv_version(blob: bytes) -> None:
    words = spirv_words(blob)
    if words[1] != SPIRV_VERSION:
        raise ShaderError(f'SPIR-V: version word 0x{words[1]:08x}, pinned 0x{SPIRV_VERSION:08x} (1.5)')


class SpirvValidator:
    """Option A (pins doc): SPIRV-Tools inside the pinned, hash-checked slang-glslang.dll (vk1.4 env)."""

    def __init__(self, dll: Path):
        # Load only from the verified tool dir + System32; never from cwd/PATH.
        self.lib = ctypes.WinDLL(str(dll), winmode=0x00000100 | 0x00000800)
        self.fn = self.lib.glslang_validateSPIRV
        self.fn.restype = ctypes.c_bool
        self.fn.argtypes = [ctypes.POINTER(ctypes.c_uint32), ctypes.c_int]

    def validate(self, blob: bytes) -> bool:
        words = spirv_words(blob)
        array = (ctypes.c_uint32 * len(words))(*words)
        sys.stderr.flush()
        return bool(self.fn(array, len(words)))


# ---------------------------------------------------------------- tools

def tool_pins(root: Path) -> dict:
    deps = load_json_bounded(root / 'dependencies.json', 1 << 20, 'dependencies.json')
    pins = {}
    for name, files in (('slang', SLANG_FILES), ('dxc', DXC_FILES)):
        dep = deps.get(name)
        if not isinstance(dep, dict) or not isinstance(dep.get('files'), dict):
            raise ShaderError(f'dependencies.json lacks the {name} pin')
        flat = {Path(p).name: str(sha).lower() for p, sha in dep['files'].items()}
        if sorted(flat) != sorted(files):
            raise ShaderError(f'dependencies.json {name} files {sorted(flat)} != expected {sorted(files)}')
        pins[name] = {'version': dep['version'], 'sha256': dep['sha256'], 'files': dict(sorted(flat.items())),
                      'dir': root / '.local' / 'toolchain' / f'{name}-{dep["version"]}'}
    return pins


def verify_tool_dir(name: str, pin: dict) -> None:
    """Exact file set (no planted DLLs beside slangc) + per-file sha256 before every run."""
    directory = pin['dir']
    if not directory.is_dir():
        raise ShaderError(f'{name} {pin["version"]} missing at {directory}; run python -I tools/fetch-shader-tools.py')
    present = sorted(p.name for p in directory.iterdir())
    expected = sorted(list(pin['files']) + list(TOOL_DIR_EXTRAS))
    if present != expected:
        extra = sorted(set(present) - set(expected))
        missing = sorted(set(expected) - set(present))
        raise ShaderError(f'{name} tool dir {directory}: unexpected {extra}, missing {missing}')
    for file, sha in pin['files'].items():
        path = directory / file
        if not path.is_file() or path.is_symlink():
            raise ShaderError(f'{name}: {file} is not a regular file')
        digest = hashlib.sha256()
        with path.open('rb') as handle:
            for block in iter(lambda: handle.read(1 << 20), b''):
                digest.update(block)
        if digest.hexdigest() != sha:
            raise ShaderError(f'{name}: {file} sha256 {digest.hexdigest()} != pin {sha}')


def clean_env(tool_dir: Path) -> dict:
    system_root = os.environ.get('SystemRoot', r'C:\Windows')
    return {'SystemRoot': system_root, 'PATH': f'{tool_dir};{Path(system_root) / "System32"}'}


def run_slangc(pins: dict, args: list[str], cwd: Path) -> None:
    slang_dir = pins['slang']['dir']
    argv = [str(slang_dir / 'slangc.exe'), *args]
    try:
        proc = subprocess.run(argv, cwd=cwd, env=clean_env(slang_dir), stdin=subprocess.DEVNULL,
                              capture_output=True, timeout=TOOL_TIMEOUT, shell=False)
    except subprocess.TimeoutExpired as error:
        raise ShaderError(f'slangc timed out after {TOOL_TIMEOUT}s') from error
    output = (proc.stdout + proc.stderr)[:MAX_TOOL_OUTPUT].decode('utf-8', 'replace').strip()
    if proc.returncode != 0:
        raise ShaderError(f'slangc rc={proc.returncode}: {output}')
    if output:
        # -warnings-as-errors all: any diagnostic text on success is unexpected; surface it.
        raise ShaderError(f'slangc printed diagnostics: {output}')


# ---------------------------------------------------------------- manifest

def load_manifest(path: Path) -> dict:
    manifest = load_json_bounded(path, MAX_MANIFEST_BYTES, 'manifest')
    if not isinstance(manifest, dict) or manifest.get('schema') != MANIFEST_SCHEMA:
        raise ShaderError(f'manifest: schema {MANIFEST_SCHEMA} expected')
    for key in ('output_dir', 'lock', 'c3_module', 'instance', 'bindings', 'entries'):
        if key not in manifest:
            raise ShaderError(f'manifest lacks {key}')
    for key in ('output_dir', 'lock'):
        if not isinstance(manifest[key], str) or not re.fullmatch(r'[a-z0-9_.-]+', manifest[key]) or \
                manifest[key].startswith('.'):
            raise ShaderError(f'manifest {key} must be a plain name inside the manifest dir')
    if not MODULE_RE.match(str(manifest['c3_module'])):
        raise ShaderError('manifest c3_module is not a C3 module path')
    instance = manifest['instance']
    if not isinstance(instance, dict) or not isinstance(instance.get('stride'), int) or \
            not 0 < instance['stride'] <= 2048 or instance['stride'] % 4:
        raise ShaderError('manifest instance.stride must be a multiple of 4 in 4..2048')
    struct_name = instance.get('c3_struct')
    if struct_name is not None and (not isinstance(struct_name, str) or not STRUCT_RE.match(struct_name)):
        raise ShaderError('manifest instance.c3_struct must be [module::]TypeName')
    fields = instance.get('c3_fields', {})
    if not isinstance(fields, dict) or len(fields) > 64 or             not all(NAME_RE.match(str(k)) and NAME_RE.match(str(v)) for k, v in fields.items()):
        raise ShaderError('manifest instance.c3_fields must map attribute names to C3 field names')
    if fields and not struct_name:
        raise ShaderError('manifest instance.c3_fields needs instance.c3_struct')
    slots = set()
    names = set()
    for slot in manifest['bindings']:
        if not isinstance(slot, dict) or slot.get('kind') not in SLOT_KINDS or \
                not NAME_RE.match(str(slot.get('name'))) or \
                not all(isinstance(slot.get(k), int) and 0 <= slot[k] < 64 for k in ('space', 'binding')):
            raise ShaderError(f'manifest binding {slot!r} invalid')
        if (slot['space'], slot['binding']) in slots or slot['name'] in names:
            raise ShaderError(f'manifest binding {slot["name"]} duplicates a slot or name')
        slots.add((slot['space'], slot['binding']))
        names.add(slot['name'])
    entries = manifest['entries']
    if not isinstance(entries, list) or not 0 < len(entries) <= MAX_ENTRIES:
        raise ShaderError(f'manifest entries must be 1..{MAX_ENTRIES}')
    seen = set()
    for entry in entries:
        if not isinstance(entry, dict) or entry.get('stage') not in STAGES or \
                not NAME_RE.match(str(entry.get('entry'))) or \
                not re.fullmatch(r'[a-z0-9_]+\.slang', str(entry.get('source'))):
            raise ShaderError(f'manifest entry {entry!r} invalid')
        if entry['entry'] in seen:
            raise ShaderError(f'manifest entry {entry["entry"]} duplicated')
        seen.add(entry['entry'])
    return manifest


# ---------------------------------------------------------------- reflection

def _obj(value, where: str, what: str) -> dict:
    if not isinstance(value, dict):
        raise ShaderError(f'{where}: reflection {what} is not an object')
    return value


def _arr(value, where: str, what: str) -> list:
    if not isinstance(value, list):
        raise ShaderError(f'{where}: reflection {what} is not a list')
    return value


def _binding_list(param: dict, where: str) -> list[dict]:
    if 'binding' in param:
        return [_obj(param['binding'], where, 'binding')]
    if 'bindings' in param:
        return [_obj(b, where, 'binding') for b in _arr(param['bindings'], where, 'bindings')]
    return []


def fit_bindings(reflection: dict, target: str, manifest: dict, where: str) -> list[str]:
    """Every global parameter must sit on a shared-layout slot of the same kind and name. Returns slot names."""
    by_slot = {(s['space'], s['binding']): s for s in manifest['bindings']}
    used = []
    for param in _arr(reflection.get('parameters', []), where, 'parameters'):
        param = _obj(param, where, 'parameter')
        name = param.get('name', '?')
        bindings = _binding_list(param, where)
        if len(bindings) != 1:
            raise ShaderError(f'{where}: parameter {name} has {len(bindings)} bindings (shared layout needs 1)')
        binding = bindings[0]
        key = (binding.get('space', 0), binding.get('index'))
        if not all(isinstance(k, int) and not isinstance(k, bool) for k in key):
            raise ShaderError(f'{where}: parameter {name} space/index {key!r} are not integers')
        slot = by_slot.get(key)
        if slot is None:
            raise ShaderError(f'{where}: parameter {name} at space {key[0]} binding {key[1]} is off the shared layout')
        ptype = _obj(param.get('type', {}), where, 'type')
        if binding.get('kind') != SLOT_KINDS[slot['kind']][target] or ptype.get('kind') != 'resource' or \
                ptype.get('baseShape') != slot['kind']:
            raise ShaderError(f'{where}: parameter {name} kind {binding.get("kind")}/{ptype.get("baseShape")} '
                              f'does not fit slot {slot["name"]} ({slot["kind"]})')
        _check_slot_type(ptype, binding['kind'], f'{where}: parameter {name} on slot {slot["name"]}')
        if name != slot['name']:
            raise ShaderError(f'{where}: parameter {name} sits on slot {slot["name"]}; names must match')
        used.append(slot['name'])
    entry_point(reflection, where)
    return sorted(used)


SLOT_TYPE_KEYS = {'kind', 'baseShape', 'resultType', 'sizes', 'access'}


def _check_slot_type(ptype: dict, binding_kind: str, where: str) -> None:
    """Allowlist the resource type: a plain read-only, single-sample, non-array texture. Slang reflects
    Texture2DArray / Texture2DMS / RWTexture2D / Sampler2D with the same baseShape plus array / multisample /
    access / combined flags, so any key outside SLOT_TYPE_KEYS (including flags Slang adds later) is refused."""
    extra = sorted(set(ptype) - SLOT_TYPE_KEYS)
    if extra:
        raise ShaderError(f'{where}: resource type flags {extra} do not fit a plain read-only texture slot')
    if ptype.get('access', 'read') != 'read':
        raise ShaderError(f'{where}: resource access {ptype["access"]!r} does not fit a read-only texture slot')
    if 'resultType' in ptype:
        _obj(ptype['resultType'], where, 'resultType')
    if 'sizes' in ptype and ptype['sizes'] != [{'kind': binding_kind, 'value': 1}]:
        raise ShaderError(f'{where}: resource sizes {ptype["sizes"]!r} do not fit one {binding_kind} slot')


VARYING_KINDS = ('varyingInput', 'varyingOutput')


def _check_entry_node(node, where: str, depth: int = 0) -> None:
    """Entry-point params/results may carry only varying bindings (or none: SV values). An entry `uniform`
    resource or value lands here, outside the global parameter list, and would bypass the shared-layout fit."""
    node = _obj(node, where, 'entry parameter')
    if depth > 16:
        raise ShaderError(f'{where}: entry parameter nesting too deep')
    name = node.get('name', '?')
    if 'bindings' in node:
        raise ShaderError(f'{where}: entry parameter {name} has multiple bindings: off the shared layout')
    if 'binding' in node:
        kind = _obj(node['binding'], where, 'binding').get('kind')
        if kind not in VARYING_KINDS:
            raise ShaderError(f'{where}: entry parameter {name} binding kind {kind} is off the shared layout '
                              '(declare resources globally on a shared slot)')
    ptype = _obj(node.get('type', {}), where, 'type')
    if ptype.get('kind') == 'struct':
        for field in _arr(ptype.get('fields', []), where, 'fields'):
            _check_entry_node(field, where, depth + 1)


def entry_point(reflection: dict, where: str) -> dict:
    points = _arr(reflection.get('entryPoints', []), where, 'entryPoints')
    if len(points) != 1:
        raise ShaderError(f'{where}: reflection must hold exactly one entry point')
    point = _obj(points[0], where, 'entry point')
    for param in _arr(point.get('parameters', []), where, 'entry parameters'):
        _check_entry_node(param, where)
    if 'result' in point:
        _check_entry_node(point['result'], where)
    return point


def _varying_inputs(node: dict, out: list, where: str) -> None:
    binding = _obj(node.get('binding', {}), where, 'binding')
    ptype = _obj(node.get('type', {}), where, 'type')
    if ptype.get('kind') == 'struct':
        for field in _arr(ptype.get('fields', []), where, 'fields'):
            _varying_inputs(_obj(field, where, 'field'), out, where)
        return
    if binding.get('kind') != 'varyingInput':
        return  # system values (SV_*) carry no varyingInput binding
    if ptype.get('kind') == 'vector':
        scalar = _obj(ptype.get('elementType', {}), where, 'elementType').get('scalarType')
        count = ptype.get('elementCount')
    elif ptype.get('kind') == 'scalar':
        scalar, count = ptype.get('scalarType'), 1
    else:
        raise ShaderError(f'{where}: vertex input {node.get("name")} has unsupported type {ptype.get("kind")}')
    fmt = FORMATS.get((scalar, count)) if isinstance(scalar, str) and isinstance(count, int) else None
    if fmt is None:
        raise ShaderError(f'{where}: vertex input {node.get("name")} format {scalar}x{count} unsupported')
    location = binding.get('index')
    if not isinstance(location, int) or isinstance(location, bool):
        raise ShaderError(f'{where}: vertex input {node.get("name")} location {location!r} is not an integer')
    out.append({'location': location, 'name': str(node.get('name')), 'format': fmt[0], 'size': fmt[1]})


def vertex_inputs(reflection: dict, where: str) -> list[dict]:
    point = entry_point(reflection, where)
    found: list[dict] = []
    for param in _arr(point.get('parameters', []), where, 'entry parameters'):
        _varying_inputs(_obj(param, where, 'entry parameter'), found, where)
    found.sort(key=lambda a: a['location'])
    if [a['location'] for a in found] != list(range(len(found))):
        raise ShaderError(f'{where}: vertex input locations {[a["location"] for a in found]} not contiguous from 0')
    return found


def pack_instance(inputs: list[dict], stride: int, where: str) -> list[dict]:
    """Packing rule (reflection gives location + type only): sequential, location order, 4-byte units."""
    offset = 0
    packed = []
    for attr in inputs:
        packed.append({**attr, 'offset': offset})
        offset += attr['size']
    if offset > stride:
        raise ShaderError(f'{where}: packed instance attributes need {offset} bytes > manifest stride {stride}')
    return packed


# ---------------------------------------------------------------- generation

def c3_identifier(name: str) -> str:
    return re.sub(r'[^A-Z0-9_]', '_', name.upper())


def unique_identifiers(names: list[str], what: str) -> list[str]:
    idents = [c3_identifier(n) for n in names]
    seen: dict[str, str] = {}
    for name, ident in zip(names, idents):
        if ident in seen:
            raise ShaderError(f'{what} {seen[ident]!r} and {name!r} both map to C3 identifier {ident}')
        seen[ident] = name
    return idents


def generate_layout(manifest: dict, manifest_rel: str, attributes: list[dict], used_slots: list[str]) -> bytes:
    stride = manifest['instance']['stride']
    struct_name = manifest['instance'].get('c3_struct')
    lines = [
        f'// Generated by tools/build-shaders.py from ../{manifest_rel}; do not edit.',
        f'// Regenerate: python -I tools/build-shaders.py --manifest <dir>/{manifest_rel}',
        f'module {manifest["c3_module"]};',
    ]
    if struct_name and '::' in struct_name:
        lines.append(f'import {struct_name.rsplit("::", 1)[0]};')
    lines += ['', 'enum AttributeFormat : char', '{']
    lines += [f'    {name},' for name in FORMAT_ENUM]
    lines += ['}', '', '// Instance vertex buffer (step mode instance); offsets packed in location order.',
              f'const uint INSTANCE_STRIDE = {stride};',
              f'const uint INSTANCE_ATTRIBUTE_COUNT = {len(attributes)};']
    if attributes:
        count = len(attributes)
        lines.append(f'const uint[{count}] INSTANCE_OFFSETS = {{ {", ".join(str(a["offset"]) for a in attributes)} }};')
        lines.append(f'const AttributeFormat[{count}] INSTANCE_FORMATS = {{ '
                     f'{", ".join(a["format"] for a in attributes)} }};')
        for attr, ident in zip(attributes, unique_identifiers([a['name'] for a in attributes], 'vertex inputs')):
            lines.append(f'const uint LOCATION_{ident} = {attr["location"]};')
        last = attributes[-1]
        lines.append(f'$assert INSTANCE_OFFSETS[{count - 1}] + {last["size"]} <= INSTANCE_STRIDE : '
                     '"instance attributes fit the stride";')
    if struct_name:
        short = struct_name.rsplit('::', 1)[-1]
        fields = manifest['instance'].get('c3_fields', {})
        lines.append(f'$assert {short}::size == INSTANCE_STRIDE : "{struct_name} matches the shader instance stride";')
        unmapped = sorted(set(a['name'] for a in attributes) - set(fields))
        if unmapped:
            raise ShaderError(f'manifest instance.c3_fields lacks attributes {unmapped} of {struct_name}')
        stale = sorted(set(fields) - set(a['name'] for a in attributes))
        if stale:
            raise ShaderError(f'manifest instance.c3_fields names unknown attributes {stale}')
        for attr in attributes:
            field = fields[attr['name']]
            lines.append(f'$assert $reflect({short}.{field}).offset == {attr["offset"]} : '
                         f'"{short}.{field} sits at shader attribute {attr["name"]} offset";')
    lines += ['', '// Shared layout slots (space, binding) used by at least one entry point.']
    used = [slot for slot in manifest['bindings'] if slot['name'] in used_slots]
    for slot, ident in zip(used, unique_identifiers([slot['name'] for slot in used], 'binding slots')):
        lines.append(f'const uint SPACE_{ident} = {slot["space"]};')
        lines.append(f'const uint BINDING_{ident} = {slot["binding"]};')
    return ('\n'.join(lines) + '\n').encode('utf-8')


def generate_lock(pins: dict, inputs: dict, outputs: dict, patched: bool) -> bytes:
    lock = {
        'schema': LOCK_SCHEMA,
        'tools': {name: {'version': pin['version'], 'archive_sha256': pin['sha256'], 'files': pin['files']}
                  for name, pin in pins.items()},
        'flags': list(COMMON_FLAGS),
        'targets': {name: {'profile': t['profile'], 'defines': t['defines']} for name, t in TARGETS.items()},
        'spirv': {'index0_patch': patched, 'version': '1.5',
                  'validator': 'slang-glslang.dll glslang_validateSPIRV (SPIRV-Tools, vulkan1.4 env)'},
        'inputs': dict(sorted(inputs.items())),
        'outputs': dict(sorted(outputs.items())),
    }
    return (json.dumps(lock, indent=2) + '\n').encode('utf-8')


# ---------------------------------------------------------------- build

def parse_depfile(data: bytes, manifest_dir: Path, where: str) -> list[str]:
    text = data.decode('utf-8', 'replace')
    _, sep, deps = text.partition(': ')
    if not sep:
        raise ShaderError(f'{where}: depfile malformed')
    paths = re.split(r'(?<!\\) ', deps.replace('\\\n', ' ').strip())
    rels = []
    base = manifest_dir.resolve()
    for raw in paths:
        if not raw:
            continue
        path = Path(raw.replace('\\ ', ' ').replace('\\:', ':').replace('\\\\', '\\')).resolve()
        try:
            rels.append(path.relative_to(base).as_posix())
        except ValueError as error:
            raise ShaderError(f'{where}: shader input {path} lies outside {base}') from error
    return rels


def build(manifest_path: Path, root: Path, patch: bool = True, validator_factory=SpirvValidator) -> dict:
    """Run the whole chain into memory. Returns {relative output path: bytes} incl. layout + lock."""
    manifest_path = manifest_path.resolve()
    manifest_dir = manifest_path.parent
    manifest = load_manifest(manifest_path)
    manifest_rel = manifest_path.name  # no absolute/repo path in outputs: same bytes wherever the tree lives
    pins = tool_pins(root)
    for name, pin in pins.items():
        verify_tool_dir(name, pin)
    validator = validator_factory(pins['slang']['dir'] / 'slang-glslang.dll')
    out_dir = manifest['output_dir']
    files: dict[str, bytes] = {}
    inputs: dict[str, str] = {}
    attributes = None
    used_slots: set[str] = set()
    with tempfile.TemporaryDirectory(prefix='ptah-shaders-') as temp:
        work = Path(temp)
        cwd = work / 'cwd'
        cwd.mkdir()  # empty cwd: nothing for the loader to find there
        for entry in manifest['entries']:
            source = manifest_dir / entry['source']
            read_bounded(source, MAX_SOURCE_BYTES, 'source')
            per_target = {}
            for target, spec in TARGETS.items():
                name = f'{entry["entry"]}.{spec["ext"]}'
                where = f'{entry["source"]}:{entry["entry"]} [{target}]'
                blob_path, refl_path, dep_path = work / name, work / f'{name}.json', work / f'{name}.d'
                args = [str(source), '-entry', entry['entry'], '-stage', entry['stage'], '-target', target,
                        '-profile', spec['profile'], *COMMON_FLAGS]
                for key, value in spec['defines'].items():
                    args.append(f'-D{key}={value}')
                if target == 'dxil':
                    args += ['-dxc-path', str(pins['dxc']['dir'])]  # a dir: slang appends .dll itself
                args += ['-o', str(blob_path), '-reflection-json', str(refl_path), '-depfile', str(dep_path)]
                run_slangc(pins, args, cwd)
                blob = read_bounded(blob_path, MAX_BLOB_BYTES, where)
                if not blob:
                    raise ShaderError(f'{where}: empty blob')
                if target == 'spirv':
                    if patch:
                        blob, note = patch_index0(blob)
                        if note.startswith('output'):
                            print(f'build-shaders: {where}: {note}', file=sys.stderr)
                    check_spirv_version(blob)
                    if not validator.validate(blob):
                        raise ShaderError(f'{where}: SPIR-V validation failed')
                reflection = load_json_bounded(refl_path, MAX_REFLECTION_BYTES, where)
                if not isinstance(reflection, dict):
                    raise ShaderError(f'{where}: reflection is not an object')
                per_target[target] = fit_bindings(reflection, target, manifest, where)
                if entry['stage'] == 'vertex':
                    packed = pack_instance(vertex_inputs(reflection, where), manifest['instance']['stride'], where)
                    if attributes is None:
                        attributes = packed
                    elif packed != attributes:
                        raise ShaderError(f'{where}: instance attributes differ from earlier vertex entries')
                for rel in parse_depfile(read_bounded(dep_path, MAX_DEPFILE_BYTES, where), manifest_dir, where):
                    inputs[rel] = sha256_bytes(read_bounded(manifest_dir / rel, MAX_SOURCE_BYTES, 'source'))
                files[f'{out_dir}/{name}'] = blob
            if per_target['spirv'] != per_target['dxil']:
                raise ShaderError(f'{entry["entry"]}: SPIR-V and DXIL bind different slots')
            used_slots.update(per_target['spirv'])
    files[f'{out_dir}/shader_layout.c3'] = generate_layout(manifest, manifest_rel, attributes or [],
                                                           sorted(used_slots))
    outputs = {rel.split('/', 1)[1]: sha256_bytes(data) for rel, data in files.items()}
    files[manifest['lock']] = generate_lock(pins, inputs, outputs, patch)
    return files


def expected_outputs(manifest: dict) -> set[str]:
    out = {f'{manifest["output_dir"]}/{e["entry"]}.{t["ext"]}' for e in manifest['entries'] for t in TARGETS.values()}
    return out | {f'{manifest["output_dir"]}/shader_layout.c3', manifest['lock']}


def committed_extras(manifest_dir: Path, manifest: dict) -> list[str]:
    out = manifest_dir / manifest['output_dir']
    if not out.is_dir():
        return []
    expected = expected_outputs(manifest)
    return sorted(f'{manifest["output_dir"]}/{p.name}' for p in out.iterdir()
                  if f'{manifest["output_dir"]}/{p.name}' not in expected)


def verify_lock(manifest_path: Path) -> list[str]:
    """Re-hash committed outputs against the committed lock (no tools)."""
    manifest_dir = manifest_path.resolve().parent
    manifest = load_manifest(manifest_path)
    lock = load_json_bounded(manifest_dir / manifest['lock'], MAX_MANIFEST_BYTES * 4, 'lock')
    problems = []
    if not isinstance(lock, dict) or lock.get('schema') != LOCK_SCHEMA or not isinstance(lock.get('outputs'), dict):
        return [f'{manifest["lock"]}: schema {LOCK_SCHEMA} lock expected']
    listed = {f'{manifest["output_dir"]}/{name}' for name in lock['outputs']}
    want = expected_outputs(manifest) - {manifest['lock']}
    if listed != want:
        problems.append(f'lock outputs {sorted(listed)} != manifest outputs {sorted(want)}')
    for name, sha in sorted(lock['outputs'].items()):
        path = manifest_dir / manifest['output_dir'] / name
        if not path.is_file():
            problems.append(f'{manifest["output_dir"]}/{name}: missing')
            continue
        actual = sha256_bytes(read_bounded(path, MAX_BLOB_BYTES, 'output'))
        if actual != sha:
            problems.append(f'{manifest["output_dir"]}/{name}: sha256 {actual} != lock {sha}')
    problems += [f'{rel}: not a build output' for rel in committed_extras(manifest_dir, manifest)]
    return problems


def check(manifest_path: Path, root: Path) -> list[str]:
    problems = verify_lock(manifest_path)
    manifest_dir = manifest_path.resolve().parent
    for rel, data in sorted(build(manifest_path, root).items()):
        path = manifest_dir / rel
        if not path.is_file():
            problems.append(f'{rel}: missing (rebuild produces it)')
        elif read_bounded(path, MAX_BLOB_BYTES, 'output') != data:
            problems.append(f'{rel}: differs from a fresh build')
    return problems


def write_outputs(files: dict, target_dir: Path, manifest: dict) -> None:
    out = target_dir / manifest['output_dir']
    out.mkdir(parents=True, exist_ok=True)
    expected = expected_outputs(manifest)
    for path in out.iterdir():
        rel = f'{manifest["output_dir"]}/{path.name}'
        if rel not in expected and path.suffix in ('.spv', '.dxil', '.c3') and path.is_file():
            path.unlink()  # stale output of an entry dropped from the manifest
    for rel, data in files.items():
        (target_dir / rel).write_bytes(data)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--manifest', type=Path, required=True)
    parser.add_argument('--root', type=Path, default=ROOT, help='repo root holding dependencies.json + .local')
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument('--check', action='store_true', help='rebuild and byte-compare committed outputs')
    mode.add_argument('--verify-lock', action='store_true', help='hash committed outputs against the lock only')
    parser.add_argument('--out', type=Path, help='write outputs here instead of beside the manifest')
    parser.add_argument('--no-index0-patch', action='store_true',
                        help='debug/red proof only: skip fix (b); requires --out')
    args = parser.parse_args(argv)
    if args.no_index0_patch and (not args.out or args.check or args.verify_lock):
        parser.error('--no-index0-patch needs --out and a plain build')
    if args.no_index0_patch and args.out.resolve() == args.manifest.resolve().parent:
        parser.error('--no-index0-patch must not write beside the manifest (committed outputs)')
    try:
        if args.verify_lock or args.check:
            problems = verify_lock(args.manifest) if args.verify_lock else check(args.manifest, args.root)
            for problem in problems:
                print(f'build-shaders: {problem}', file=sys.stderr)
            if problems:
                return 1
            print(f'build-shaders: {args.manifest} {"lock" if args.verify_lock else "check"} ok')
            return 0
        files = build(args.manifest, args.root, patch=not args.no_index0_patch)
        target = args.out if args.out else args.manifest.resolve().parent
        write_outputs(files, target, load_manifest(args.manifest))
        print(f'build-shaders: wrote {len(files)} files to {target}')
        return 0
    except (ShaderError, OSError) as error:
        print(f'build-shaders: {error}', file=sys.stderr)
        return 1


if __name__ == '__main__':
    sys.exit(main())
