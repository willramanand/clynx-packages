"""Build lock (`shaders.lock.json`, schema 1) for a manifest compile (RQ-13 S2).

Records everything that decides the output bytes: tool versions + file sha256, slangc flags, per-target profile /
env / defines, fix-ups (+ what they changed), tier, entries (+ named layout), declared layouts (S3), the reflected
layout model per entry x target, the host-code model (S4, only when host_code is set), input sha256 (from slangc
depfiles) and output sha256 (generated host files included).
Paths are manifest-relative; no absolute path, temp dir or timestamp enters the lock, so two builds of the same
tree are byte-identical. Serialized with sorted keys, 2-space indent, `\\n` line ends, ASCII only.
"""
from __future__ import annotations

import json

SCHEMA = 1


def make(manifest: dict, manifest_name: str, manifest_sha256: str, tools: dict, flags: list[str],
         defines: dict, inputs: dict, outputs: dict, notes: dict, reflection: dict,
         host: dict | None = None) -> bytes:
    targets = {}
    for name, spec in manifest['targets'].items():
        targets[name] = {key: value for key, value in spec.items() if key != 'defines'}
        targets[name]['defines'] = defines[name]
    lock = {
        'schema': SCHEMA,
        'manifest': {'path': manifest_name, 'sha256': manifest_sha256},
        'tools': tools,
        'flags': list(flags),
        'tier': manifest['tier'],
        'targets': targets,
        'fixups': {**manifest['fixups'], 'applied': dict(sorted(notes.items()))},
        'entries': {entry['name']: {**{key: entry[key] for key in ('source', 'entry', 'stage', 'layout', 'targets')},
                                    'reflection': reflection[entry['name']]}
                    for entry in manifest['entries']},
        'layouts': manifest['layouts'],
        'inputs': dict(sorted(inputs.items())),
        'outputs': dict(sorted(outputs.items())),
    }
    if host is not None:  # S4: host-code model (structs, vertex streams, slot constants, blob table)
        lock['host'] = host
    return (json.dumps(lock, indent=2, sort_keys=True, ensure_ascii=True) + '\n').encode('ascii')
