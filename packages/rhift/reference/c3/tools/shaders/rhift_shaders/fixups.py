"""SPIR-V / define fix-ups for known Slang output gaps (RQ-13 S2). Ported from Ptah R1.1
(`ptah:tools/build-shaders.py` patch_index0 + PTAH_VERTEX_ID, same author, Apache-2.0), made manifest options.

- index0_dual_source: Slang drops `Index 0` on the dual-source partner (even with `[[vk::index(0)]]`) while
  emitting `Index 1` at the same Location; consumers (naga) reject that. Inserts `OpDecorate <partner> Index 0`.
- vertex_id_semantic: a define naming the vertex-id semantic. 2.4h B6: SV_VertexID on both targets (was
  SV_VulkanVertexID = raw BuiltIn VertexIndex on SPIR-V, which includes the base: equal to DXIL only while
  firstVertex = 0). Slang lowers SV_VertexID / SV_InstanceID on SPIR-V to VertexIndex - BaseVertex /
  InstanceIndex - BaseInstance (DrawParameters capability; Rhift's Vulkan T0 floor enables shaderDrawParameters),
  matching DXIL, where the ids never include the base. Key kept so manifests and sources stay unchanged.
- check_draw_ids (always, SPIR-V): a module reading VertexIndex / InstanceIndex without subtracting BaseVertex /
  BaseInstance sees ids WITH the base (e.g. a source using SV_VulkanVertexID / SV_VulkanInstanceID directly, alone
  or beside a lowered SV_VertexID read): red, since the DXIL twin would see them without it. Data flow (H.1 D4):
  every id load must feed OpISub(id, base load) and nothing else.
"""
from __future__ import annotations

import struct

from . import ShaderError

SPIRV_MAGIC = 0x07230203
OP_DECORATE = 71
OP_VARIABLE = 59
DECORATION_BUILTIN = 11
DECORATION_LOCATION = 30
DECORATION_INDEX = 32
STORAGE_OUTPUT = 3
VERTEX_ID = {'spirv': 'SV_VertexID', 'dxil': 'SV_VertexID'}
BUILTIN_VERTEX_INDEX = 42
BUILTIN_INSTANCE_INDEX = 43
BUILTIN_BASE_VERTEX = 4424
BUILTIN_BASE_INSTANCE = 4425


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


def spirv_version(blob: bytes) -> tuple[int, int]:
    word = spirv_words(blob)[1]
    return (word >> 16) & 0xFF, (word >> 8) & 0xFF


def patch_index0(blob: bytes) -> tuple[bytes, str]:
    """Add `OpDecorate <loc L output> Index 0` beside each Index 1 output at L. Returns (blob, note)."""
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
                notes.append(f'output %{partner} already has Index 0: upstream fixed, drop the Index-0 fix-up')
                continue
            raise ShaderError(f'SPIR-V: partner %{partner} at location {loc} has Index {indices[partner]}')
        decoration_offset = locations[partner][1]
        inserts.append((decoration_offset + (words[decoration_offset] >> 16), partner))
    for at, var in sorted(inserts, reverse=True):
        words[at:at] = [(4 << 16) | OP_DECORATE, var, DECORATION_INDEX, 0]
    note = '; '.join(notes) if notes else (f'inserted Index 0 x{len(inserts)}' if inserts else '')
    return struct.pack(f'<{len(words)}I', *words), note


OP_FUNCTION = 54
OP_FUNCTION_END = 56
OP_LOAD = 61
OP_ISUB = 130
# Function-body opcodes with trailing literal operands: (index of the first literal operand). Only the operands
# before it can be ids; the rest (component indices, swizzles, memory-operand masks ...) are skipped so a literal
# that happens to equal an id is never taken for a use.
_LITERAL_TAIL = {
    OP_LOAD: 3,      # result type, result, pointer | memory operands
    62: 2,           # OpStore: pointer, object | memory operands
    79: 4,           # OpVectorShuffle: result type, result, v1, v2 | components
    81: 3,           # OpCompositeExtract: result type, result, composite | indexes
    82: 4,           # OpCompositeInsert: result type, result, object, composite | indexes
    251: 1,          # OpSwitch: selector | literal / label pairs
    246: 0,          # OpLoopMerge: labels + control literals (no value ids)
    247: 0,          # OpSelectionMerge
    8: 0,            # OpLine
}


def _id_operands(opcode: int, ops: list[int]) -> list[int]:
    if opcode == 12:  # OpExtInst: result type, result, set, instruction literal, operands...
        return ops[:3] + ops[4:]
    return ops[:_LITERAL_TAIL.get(opcode, len(ops))]


def check_draw_ids(blob: bytes) -> None:
    """B6: every read of VertexIndex / InstanceIndex must have its base subtracted, so the id excludes
    first_vertex / first_instance as on DXIL. Data flow, fail-closed (H.1 D4): an id variable may appear in function
    bodies only as an OpLoad pointer; each such load result only as operand 1 of an OpISub whose operand 2 is a load
    of the matching base builtin. Any other use (a raw read beside a lowered one, a copied pointer, a wrong base,
    reversed operands) is red. Also red: an id builtin declared without its base builtin."""
    words = spirv_words(blob)
    instructions = list(spirv_instructions(words))
    builtin_of: dict[int, int] = {}
    for _, opcode, ops in instructions:
        if opcode == OP_DECORATE and len(ops) >= 3 and ops[1] == DECORATION_BUILTIN:
            builtin_of[ops[0]] = ops[2]
    builtins = set(builtin_of.values())
    pairs = ((BUILTIN_VERTEX_INDEX, BUILTIN_BASE_VERTEX, 'vertex'),
             (BUILTIN_INSTANCE_INDEX, BUILTIN_BASE_INSTANCE, 'instance'))

    def fail(what: str, detail: str) -> None:
        raise ShaderError(f'SPIR-V: {what} id read without its base (SV_Vulkan*ID?): ids must exclude '
                          f'first_vertex / first_instance as on DXIL; use SV_VertexID / SV_InstanceID ({detail})')

    for index, base, what in pairs:
        if index in builtins and base not in builtins:
            fail(what, 'base builtin not declared')
    body = []
    inside = False
    for item in instructions:
        if item[1] == OP_FUNCTION:
            inside = True
        elif item[1] == OP_FUNCTION_END:
            inside = False
        elif inside:
            body.append(item)
    loads: dict[int, int] = {}  # load result -> builtin it read
    for _, opcode, ops in body:
        if opcode == OP_LOAD and len(ops) >= 3 and ops[2] in builtin_of:
            loads[ops[1]] = builtin_of[ops[2]]
    for index, base, what in pairs:
        id_vars = {var for var, b in builtin_of.items() if b == index}
        id_loads = {result for result, b in loads.items() if b == index}
        base_loads = {result for result, b in loads.items() if b == base}
        for _, opcode, ops in body:
            uses = _id_operands(opcode, ops)
            if opcode == OP_LOAD and len(ops) >= 3 and ops[1] in id_loads:
                uses = [ops[0]]  # the id load itself: result = definition, pointer = the allowed use of the var
            elif opcode == OP_ISUB and len(ops) == 4 and ops[2] in id_loads:
                if ops[3] not in base_loads:
                    fail(what, f'OpISub %{ops[1]} subtracts %{ops[3]}, not a load of the base builtin')
                uses = [ops[0], ops[1], ops[3]]  # operand 1 = the allowed use of the id load
            if id_vars.intersection(uses):
                fail(what, f'id variable used outside an OpLoad (opcode {opcode})')
            raw = id_loads.intersection(uses)
            if raw:
                fail(what, f'raw id %{min(raw)} used by opcode {opcode} without its base subtracted')


def target_defines(fixups: dict, target: str) -> dict:
    """Defines a fix-up adds for one target."""
    name = fixups.get('vertex_id_semantic')
    return {name: VERTEX_ID[target]} if name else {}
