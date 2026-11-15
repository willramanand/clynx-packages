"""SPIR-V / define fix-ups for known Slang output gaps (RQ-13 S2). Ported from Ptah R1.1
(`ptah:tools/build-shaders.py` patch_index0 + PTAH_VERTEX_ID, same author, Apache-2.0), made manifest options.

- index0_dual_source: Slang drops `Index 0` on the dual-source partner (even with `[[vk::index(0)]]`) while
  emitting `Index 1` at the same Location; consumers (naga) reject that. Inserts `OpDecorate <partner> Index 0`.
- vertex_id_semantic: `SV_VertexID` on SPIR-V pulls in the DrawParameters capability (naga rejects it) and dxc
  rejects `SV_VulkanVertexID`, so a define names the semantic per target (SV_VulkanVertexID = BuiltIn VertexIndex
  on SPIR-V, SV_VertexID on DXIL). Ptah: equal semantics only while firstVertex = 0 (gpu-rhi.md §3 fix a).
"""
from __future__ import annotations

import struct

from . import ShaderError

SPIRV_MAGIC = 0x07230203
OP_DECORATE = 71
OP_VARIABLE = 59
DECORATION_LOCATION = 30
DECORATION_INDEX = 32
STORAGE_OUTPUT = 3
VERTEX_ID = {'spirv': 'SV_VulkanVertexID', 'dxil': 'SV_VertexID'}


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


def target_defines(fixups: dict, target: str) -> dict:
    """Defines a fix-up adds for one target."""
    name = fixups.get('vertex_id_semantic')
    return {name: VERTEX_ID[target]} if name else {}
