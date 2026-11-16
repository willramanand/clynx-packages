"""Shader manifest (`shaders.json`, schema 1) load + validation (RQ-13 S2).

The manifest is untrusted input: read capped at 64 KiB, unknown keys red, every string that reaches a slangc argv
matches a strict allowlist (no leading `-`, no spaces), every path stays inside the manifest dir.

Schema 1:
{
  "schema": 1,
  "output_dir": "out",                    # relative dir inside the manifest dir (blobs land here)
  "lock": "shaders.lock.json",            # relative file inside the manifest dir
  "tier": "T0",                           # optional, T0..T9 (recorded in the lock; S3+ uses it)
  "host_code": ["c", "cpp", "c3"],        # optional, S4 generators: c / cpp -> <output_dir>/<prefix>.h, c3 -> .c3
  "host_prefix": "my_shaders",            # required with host_code: C prefix, C3 module name, file stem
  "host_target_specific": ["Struct"],     # optional: structs whose DXIL / SPIR-V packing may differ (one per target)
  "matrix_layout": "row_major",           # optional, row_major (default) | column_major
  "defines": {"NAME": "value"},           # optional, global defines
  "targets": {                            # which targets to build; each optional, at least one
    "dxil":  {"profile": "sm_6_0", "defines": {...}},
    "spirv": {"profile": "spirv_1_6", "env": "vulkan1.3", "defines": {...}}
  },
  "fixups": {"index0_dual_source": false, "vertex_id_semantic": "MY_VERTEX_ID"},   # optional
  "layouts": {"main": {...}},             # declared pipeline layouts (S3; schema + slot rules in layout.py)
  "entries": [{"name": "tri_vs", "source": "tri.slang", "entry": "vs_main", "stage": "vertex",
               "layout": "main",                       # names a declared layout; reflection must fit it
               "targets": ["dxil", "spirv"]}]          # entry targets optional (default: all manifest targets)
}
"""
from __future__ import annotations

import json
import os
import re
from pathlib import Path

from . import ShaderError
from . import layout as lay
from . import toolchain as tc

SCHEMA = 1
MAX_MANIFEST_BYTES = 64 << 10
MAX_ENTRIES = 256
MAX_DEFINES = 64
STAGES = ('vertex', 'fragment', 'compute')
TARGET_NAMES = ('dxil', 'spirv')
EXT = {'dxil': 'dxil', 'spirv': 'spv'}
HOST_LANGS = ('c', 'cpp', 'c3')
MATRIX_LAYOUTS = {'row_major': '-matrix-layout-row-major', 'column_major': '-matrix-layout-column-major'}
DXIL_PROFILE = re.compile(r'sm_6_[0-9]')
SPIRV_PROFILE = re.compile(r'spirv_1_[3-6]')
SPIRV_ENVS = ('vulkan1.3',)

NAME = re.compile(r'[a-z_][a-z0-9_]{0,63}')
IDENT = re.compile(r'[A-Za-z_][A-Za-z0-9_]{0,63}')
DEFINE_VALUE = re.compile(r'[A-Za-z0-9_.]{0,64}')
TIER = re.compile(r'T[0-9]')
REL_PATH = re.compile(r'[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}(/[A-Za-z0-9_][A-Za-z0-9_.-]{0,63}){0,7}')

TOP_KEYS = {'schema', 'output_dir', 'lock', 'tier', 'host_code', 'host_prefix', 'host_target_specific',
            'matrix_layout', 'defines', 'targets', 'fixups', 'layouts', 'entries'}
MAX_TARGET_SPECIFIC = 64
REQUIRED = ('schema', 'output_dir', 'lock', 'targets', 'layouts', 'entries')
TARGET_KEYS = {'dxil': {'profile', 'defines'}, 'spirv': {'profile', 'env', 'defines'}}
FIXUP_KEYS = {'index0_dual_source', 'vertex_id_semantic'}
ENTRY_KEYS = {'name', 'source', 'entry', 'stage', 'layout', 'targets'}


def _fail(message: str):
    raise ShaderError(f'manifest: {message}')


def _keys(obj, allowed: set, where: str) -> dict:
    if not isinstance(obj, dict):
        _fail(f'{where} must be an object')
    unknown = sorted(set(obj) - allowed)
    if unknown:
        _fail(f'{where}: unknown keys {unknown}')
    return obj


def rel_path(value, where: str) -> str:
    """A relative forward-slash path inside the manifest dir: no `..`, no `.`, no leading `-`, no drive."""
    if not isinstance(value, str) or not REL_PATH.fullmatch(value) or \
            any(part in ('.', '..') or part.endswith('.') for part in value.split('/')):
        _fail(f'{where} {value!r} must be a plain relative path inside the manifest dir')
    try:
        tc.normalize_entry(value)  # device names, trailing dots / spaces
    except tc.ToolchainError:
        _fail(f'{where} {value!r} names a Windows device or is otherwise unsafe')
    return value


def _defines(obj, where: str) -> dict:
    if obj is None:
        return {}
    if not isinstance(obj, dict) or len(obj) > MAX_DEFINES:
        _fail(f'{where} must be an object of at most {MAX_DEFINES} defines')
    for key, value in obj.items():
        if not IDENT.fullmatch(key) or not isinstance(value, str) or not DEFINE_VALUE.fullmatch(value):
            _fail(f'{where}: define {key!r}={value!r} not [A-Za-z_][A-Za-z0-9_]* = [A-Za-z0-9_.]*')
    return dict(obj)


def _targets(obj) -> dict:
    if not isinstance(obj, dict) or not obj:
        _fail('targets must be a non-empty object')
    out = {}
    for name, spec in obj.items():
        if not isinstance(name, str) or name not in TARGET_NAMES:
            _fail(f'target {name!r} unsupported (S2 builds {list(TARGET_NAMES)}; wgsl not yet)')
        spec = _keys(spec, TARGET_KEYS[name], f'targets.{name}')
        profile = spec.get('profile')
        pattern = DXIL_PROFILE if name == 'dxil' else SPIRV_PROFILE
        if not isinstance(profile, str) or not pattern.fullmatch(profile):
            _fail(f'targets.{name}.profile {profile!r} must match {pattern.pattern}')
        target = {'profile': profile, 'defines': _defines(spec.get('defines'), f'targets.{name}.defines')}
        if name == 'spirv':
            env = spec.get('env', 'vulkan1.3')
            if not isinstance(env, str) or env not in SPIRV_ENVS:
                _fail(f'targets.spirv.env {env!r} must be one of {list(SPIRV_ENVS)}')
            target['env'] = env
        out[name] = target
    return {name: out[name] for name in TARGET_NAMES if name in out}


def _fixups(obj) -> dict:
    obj = _keys({} if obj is None else obj, FIXUP_KEYS, 'fixups')
    index0 = obj.get('index0_dual_source', False)
    if not isinstance(index0, bool):
        _fail('fixups.index0_dual_source must be a bool')
    vertex_id = obj.get('vertex_id_semantic')
    if vertex_id is not None and (not isinstance(vertex_id, str) or not IDENT.fullmatch(vertex_id)):
        _fail('fixups.vertex_id_semantic must be a define name')
    return {'index0_dual_source': index0, 'vertex_id_semantic': vertex_id}


def _entries(obj, targets: dict, layouts: dict) -> list:
    if not isinstance(obj, list) or not 0 < len(obj) <= MAX_ENTRIES:
        _fail(f'entries must be a list of 1..{MAX_ENTRIES}')
    names = set()
    out = []
    for index, entry in enumerate(obj):
        where = f'entries[{index}]'
        entry = _keys(entry, ENTRY_KEYS, where)
        for key in ('name', 'source', 'entry', 'stage', 'layout'):
            if key not in entry:
                _fail(f'{where} lacks {key}')
        if not isinstance(entry['name'], str) or not NAME.fullmatch(entry['name']):
            _fail(f'{where}.name {entry["name"]!r} must match {NAME.pattern}')
        if entry['name'] in names:
            _fail(f'{where}.name {entry["name"]!r} duplicated')
        names.add(entry['name'])
        source = rel_path(entry['source'], f'{where}.source')
        if not source.endswith('.slang'):
            _fail(f'{where}.source must be a .slang file')
        if not isinstance(entry['entry'], str) or not IDENT.fullmatch(entry['entry']):
            _fail(f'{where}.entry {entry["entry"]!r} must be an identifier')
        if not isinstance(entry['stage'], str) or entry['stage'] not in STAGES:
            _fail(f'{where}.stage {entry["stage"]!r} must be one of {list(STAGES)}')
        if not isinstance(entry['layout'], str) or entry['layout'] not in layouts:
            _fail(f'{where}.layout {entry["layout"]!r} names no declared layout {sorted(layouts)}')
        wanted = entry.get('targets', list(targets))
        if not isinstance(wanted, list) or not wanted or \
                not all(isinstance(name, str) and name in targets for name in wanted) or \
                len(set(wanted)) != len(wanted):
            _fail(f'{where}.targets must be a non-empty subset of the manifest targets {list(targets)}')
        out.append({'name': entry['name'], 'source': source, 'entry': entry['entry'], 'stage': entry['stage'],
                    'layout': entry['layout'], 'targets': [name for name in TARGET_NAMES if name in wanted]})
    return out


def parse(data: bytes, where: str = 'manifest') -> dict:
    """Validate manifest bytes; return a normalized dict (defaults filled in)."""
    try:
        raw = json.loads(data.decode('utf-8'))
    except (UnicodeDecodeError, ValueError) as error:
        _fail(f'{where} is not UTF-8 JSON: {error}')
    raw = _keys(raw, TOP_KEYS, 'top level')
    for key in REQUIRED:
        if key not in raw:
            _fail(f'lacks {key}')
    if raw['schema'] != SCHEMA or type(raw['schema']) is not int:
        _fail(f'schema {SCHEMA} expected, got {raw["schema"]!r}')
    output_dir = rel_path(raw['output_dir'], 'output_dir')
    lock = rel_path(raw['lock'], 'lock')
    if not lock.endswith('.lock.json'):
        _fail(f'lock {lock!r} must end in .lock.json (never a source or the manifest)')
    if lock == output_dir or lock.startswith(output_dir + '/'):
        _fail('lock must not live inside output_dir')
    tier = raw.get('tier', 'T0')
    if not isinstance(tier, str) or not TIER.fullmatch(tier):
        _fail(f'tier {tier!r} must be T0..T9')
    host = raw.get('host_code', [])
    if not isinstance(host, list) or not all(isinstance(h, str) and h in HOST_LANGS for h in host) or \
            len(set(host)) != len(host):
        _fail(f'host_code must be a list of distinct {list(HOST_LANGS)}')
    prefix = raw.get('host_prefix')
    if host and (not isinstance(prefix, str) or not NAME.fullmatch(prefix)):
        _fail(f'host_prefix {prefix!r} required with host_code; must match {NAME.pattern}')
    if not host and prefix is not None:
        _fail('host_prefix without host_code')
    specific = raw.get('host_target_specific', [])
    if not isinstance(specific, list) or len(specific) > MAX_TARGET_SPECIFIC or \
            not all(isinstance(n, str) and IDENT.fullmatch(n) for n in specific) or \
            len(set(specific)) != len(specific):
        _fail(f'host_target_specific must be a list of at most {MAX_TARGET_SPECIFIC} distinct struct names')
    if specific and not host:
        _fail('host_target_specific without host_code')
    layout = raw.get('matrix_layout', 'row_major')
    if not isinstance(layout, str) or layout not in MATRIX_LAYOUTS:
        _fail(f'matrix_layout must be one of {list(MATRIX_LAYOUTS)}')
    targets = _targets(raw['targets'])
    layouts = lay.parse_layouts(raw['layouts'])
    manifest = {
        'schema': SCHEMA, 'output_dir': output_dir, 'lock': lock, 'tier': tier, 'host_code': list(host),
        'host_prefix': prefix, 'host_target_specific': list(specific),
        'matrix_layout': layout, 'defines': _defines(raw.get('defines'), 'defines'), 'targets': targets,
        'fixups': _fixups(raw.get('fixups')), 'layouts': layouts,
        'entries': _entries(raw['entries'], targets, layouts),
    }
    return manifest  # entry names are lowercase-only + unique -> output names never case-collide


def load_bytes(path: Path) -> tuple[dict, bytes]:
    """Read the manifest once: (parsed manifest, the exact bytes parsed) so the lock hashes what was parsed (H.1 D6).
    The lock must not name the manifest file itself (H.1 D9: `write` would overwrite it)."""
    try:
        data = tc.read_capped(path, MAX_MANIFEST_BYTES)
    except OSError as error:
        raise ShaderError(f'manifest: {path}: {error}') from error
    except ShaderError:
        raise
    except tc.ToolchainError as error:
        raise ShaderError(f'manifest: {error}') from error
    manifest = parse(data, path.name)
    lock = Path(path).parent / manifest['lock']
    if os.path.abspath(lock).casefold() == os.path.abspath(path).casefold():  # case-insensitive FS too
        _fail(f'lock {manifest["lock"]!r} is the manifest file itself')
    return manifest, data


def load(path: Path) -> dict:
    return load_bytes(path)[0]


def host_outputs(manifest: dict) -> dict:
    """Generated host files: {language group: manifest-relative path}. C and C++ share one header."""
    out = {}
    if {'c', 'cpp'} & set(manifest['host_code']):
        out['c'] = f'{manifest["output_dir"]}/{manifest["host_prefix"]}.h'
    if 'c3' in manifest['host_code']:
        out['c3'] = f'{manifest["output_dir"]}/{manifest["host_prefix"]}.c3'
    return out


HOST_EXT = ('h', 'c3')


def output_name(manifest: dict, entry: dict, target: str) -> str:
    """Manifest-relative output path of one entry x target."""
    return f'{manifest["output_dir"]}/{entry["name"]}.{EXT[target]}'
