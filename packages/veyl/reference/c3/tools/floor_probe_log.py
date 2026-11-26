#!/usr/bin/env python3
"""SB4 floor-probe log parser + validator (docs/architecture/engine-startup-idle-budgets.md M11).

Stdlib only; run as `python -I tools/floor_probe_log.py --probe dx12|wgpu --windows N [--idle] LOG`.
Reads the engine line schemas (MEMORY_STAGE / ADAPTER / IDLE_RESULT, fields appended only) plus the
probe-only FLOOR_PRESENT / FLOOR_RESULT lines. Prints one `FLOOR_SUMMARY {json}` line; exit 1 and
`path: error` lines on any violation. Input is bounded (size and line count) before parsing.
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

MAX_LOG_BYTES = 4 * 1024 * 1024
MAX_LINES = 4096
MAX_WINDOWS = 16
PREFIXES = ('MEMORY_STAGE', 'ADAPTER', 'IDLE_RESULT', 'FLOOR_PRESENT', 'FLOOR_RESULT')
DXGI_STATUS_OCCLUDED = 0x087A0001
WGPU_TEXTURE_OK = (1, 2)  # SuccessOptimal, SuccessSuboptimal
WGPU_TEXTURE_OCCLUDED = 0x00030001
WGPU_STATUS_SUCCESS = 1

# Device stages per probe for window 1; later windows repeat only their per-window stages.
FIRST_WINDOW = {
    'dx12': ('native_window_created', 'instance_created', 'adapter_selected', 'device_created',
             'surface_configured', 'shader_module_created', 'pipeline_created'),
    'wgpu': ('native_window_created', 'instance_created', 'surface_created', 'adapter_selected',
             'device_created', 'surface_configured', 'shader_module_created', 'pipeline_created'),
}
NEXT_WINDOW = {
    'dx12': ('native_window_created', 'surface_configured'),
    'wgpu': ('native_window_created', 'surface_created', 'surface_configured'),
}


class LogError(ValueError):
    pass


def parse(text: str) -> dict[str, list[dict]]:
    """Group JSON records by known prefix. Unknown lines are ignored; malformed known lines are errors."""
    if len(text.encode('utf-8')) > MAX_LOG_BYTES:
        raise LogError(f'log exceeds {MAX_LOG_BYTES} bytes')
    lines = text.splitlines()
    if len(lines) > MAX_LINES:
        raise LogError(f'log exceeds {MAX_LINES} lines')
    records: dict[str, list[dict]] = {prefix: [] for prefix in PREFIXES}
    for number, line in enumerate(lines, 1):
        prefix, _, payload = line.partition(' ')
        if prefix not in records:
            continue
        try:
            value = json.loads(payload)
        except json.JSONDecodeError as error:
            raise LogError(f'line {number}: {prefix} payload is not JSON ({error.msg})') from None
        if not isinstance(value, dict):
            raise LogError(f'line {number}: {prefix} payload is not an object')
        records[prefix].append(value)
    return records


def expected_stages(probe: str, windows: int, idle: bool) -> list[tuple[str, int]]:
    if probe not in FIRST_WINDOW:
        raise LogError(f'unknown probe {probe!r}')
    if not 1 <= windows <= MAX_WINDOWS:
        raise LogError(f'windows must be 1..{MAX_WINDOWS}')
    stages = [('main_entered', 0)] + [(name, 1) for name in FIRST_WINDOW[probe]]
    for window in range(2, windows + 1):
        stages += [(name, window) for name in NEXT_WINDOW[probe]]
    for window in range(1, windows + 1):
        stages += [('first_submitted', window), ('first_presented', window)]
    if idle:
        stages.append(('settled_idle', 0))
    stages.append(('renderer_released', 0))
    return stages


def _int(record: dict, key: str) -> int:
    value = record.get(key)
    if not isinstance(value, int) or isinstance(value, bool) or value < 0:
        raise LogError(f'field {key!r} missing or not a nonnegative integer')
    return value


def validate(records: dict[str, list[dict]], probe: str, windows: int, idle: bool) -> list[str]:
    errors: list[str] = []
    stages = records['MEMORY_STAGE']
    observed = [(s.get('stage'), s.get('window')) for s in stages]
    expected = expected_stages(probe, windows, idle)
    if observed != expected:
        errors.append(f'stage order {observed} != expected {expected}')
    adapters = records['ADAPTER']
    unmatched = not adapters or adapters[0].get('gpu_memory_matches') == 0
    measured = False
    previous = -1
    for stage in stages:
        # M8: gpu fields always present; null before the adapter is known, ints from
        # adapter_selected on (through renderer_released) unless no DXGI adapter matched. Several
        # matches (gpu_memory_matches > 1) report the max over them, still ints.
        measured = measured or stage.get('stage') == 'adapter_selected'
        for key in ('gpu_local', 'gpu_nonlocal'):
            if key not in stage:
                errors.append(f'stage {stage.get("stage")}: field {key!r} missing')
                continue
            value = stage[key]
            if value is not None and (not isinstance(value, int) or isinstance(value, bool) or value < 0):
                errors.append(f'stage {stage.get("stage")}: {key} not null or a nonnegative integer')
            elif measured and not unmatched and value is None:
                errors.append(f'stage {stage.get("stage")}: {key} unmeasured after adapter selection')
        try:
            qpc = _int(stage, 'qpc_ns')
            since = _int(stage, 'since_process_create_ns')
            for key in ('tick_ms', 'cpu_100ns', 'working_set_bytes', 'private_bytes'):
                _int(stage, key)
        except LogError as error:
            errors.append(f'stage {stage.get("stage")}: {error}')
            continue
        if since == 0:
            errors.append(f'stage {stage.get("stage")}: missing process-creation anchor')
        if qpc < previous:
            errors.append(f'stage {stage.get("stage")}: qpc_ns not monotonic')
        previous = qpc
    presents = records['FLOOR_PRESENT']
    if [p.get('window') for p in presents] != list(range(1, windows + 1)):
        errors.append(f'present records for windows {[p.get("window") for p in presents]}, expected 1..{windows}')
    occluded = 0
    for present in presents:
        if probe == 'dx12':
            try:
                hresult = int(str(present.get('hresult')), 16)
            except ValueError:
                errors.append(f'window {present.get("window")}: hresult not hex')
                continue
            if hresult & 0x80000000:
                errors.append(f'window {present.get("window")}: Present failed 0x{hresult:08X}')
            if (hresult == DXGI_STATUS_OCCLUDED) != (present.get('occluded') is True):
                errors.append(f'window {present.get("window")}: occluded flag disagrees with hresult')
        else:
            texture = present.get('texture_status')
            if texture == WGPU_TEXTURE_OCCLUDED:
                if present.get('occluded') is not True:
                    errors.append(f'window {present.get("window")}: Occluded status not flagged')
                errors.append(f'window {present.get("window")}: surface occluded, nothing presented')
            elif texture not in WGPU_TEXTURE_OK or present.get('present_status') != WGPU_STATUS_SUCCESS:
                errors.append(f'window {present.get("window")}: texture {texture} present {present.get("present_status")}')
        occluded += present.get('occluded') is True
    if [a.get('window') for a in adapters] != list(range(1, windows + 1)):
        errors.append('missing per-window ADAPTER records')
    elif len({(a.get('vendor_id'), a.get('device_id')) for a in adapters}) != 1:
        errors.append('windows report different adapters')
    results = records['FLOOR_RESULT']
    if len(results) != 1:
        errors.append(f'expected one FLOOR_RESULT, got {len(results)}')
    else:
        result = results[0]
        if result.get('probe') != probe or result.get('windows') != windows or result.get('visible') is not False:
            errors.append('FLOOR_RESULT probe/windows/visibility mismatch')
        if result.get('mode') != ('idle' if idle else 'first_present'):
            errors.append('FLOOR_RESULT mode mismatch')
        if result.get('occluded_presents') != occluded:
            errors.append('FLOOR_RESULT occluded count disagrees with present records')
    idle_results = records['IDLE_RESULT']
    if idle:
        if len(idle_results) != 1:
            errors.append(f'expected one IDLE_RESULT, got {len(idle_results)}')
        else:
            wakes = idle_results[0].get('wakes')
            if wakes != 0:
                errors.append(f'idle wakes {wakes} != 0')
            if idle_results[0].get('end_marker_timeouts') != 1:
                errors.append('idle wait did not end on its deadline')
    elif idle_results:
        errors.append('IDLE_RESULT in first-present mode')
    return errors


def summarize(records: dict[str, list[dict]], probe: str) -> dict:
    """Per-stage ms from process creation, ms since the previous stage line (all windows, log
    order; window N > 1 keys carry `#N`), and GPU local/non-local bytes per stage (None = unknown)."""
    stages = records['MEMORY_STAGE']
    from_create = {}
    deltas = {}
    gpu_local = {}
    gpu_nonlocal = {}
    previous = None
    for stage in stages:
        key = stage['stage'] if stage['window'] <= 1 else f'{stage["stage"]}#{stage["window"]}'
        ms = round(stage['since_process_create_ns'] / 1e6, 3)
        from_create[key] = ms
        gpu_local[key] = stage.get('gpu_local')
        gpu_nonlocal[key] = stage.get('gpu_nonlocal')
        if previous is not None:
            deltas[key] = round((stage['qpc_ns'] - previous) / 1e6, 3)
        previous = stage['qpc_ns']
    first = next((s for s in stages if s['stage'] == 'first_presented'), None)
    peak = max(stages, key=lambda s: s['private_bytes']) if stages else None
    summary = {
        'probe': probe,
        'first_present_ms': round(first['since_process_create_ns'] / 1e6, 3) if first else None,
        'pre_main_ms': from_create.get('main_entered'),
        'stage_ms_from_process_create': from_create,
        'stage_delta_ms': deltas,
        'gpu_local_bytes': gpu_local,
        'gpu_nonlocal_bytes': gpu_nonlocal,
        'peak_private_bytes': peak['private_bytes'] if peak else None,
        'presents': records['FLOOR_PRESENT'],
        'adapter': records['ADAPTER'][0] if records['ADAPTER'] else None,
    }
    settled = next((s for s in stages if s['stage'] == 'settled_idle'), None)
    if settled:
        summary['settled_idle'] = {'working_set_bytes': settled['working_set_bytes'],
                                   'private_bytes': settled['private_bytes']}
    if records['IDLE_RESULT']:
        summary['idle'] = records['IDLE_RESULT'][0]
    return summary


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument('--probe', required=True, choices=sorted(FIRST_WINDOW))
    parser.add_argument('--windows', type=int, default=1)
    parser.add_argument('--idle', action='store_true')
    parser.add_argument('log', type=Path)
    args = parser.parse_args(argv)
    try:
        size = args.log.stat().st_size
        if size > MAX_LOG_BYTES:
            raise LogError(f'log exceeds {MAX_LOG_BYTES} bytes')
        records = parse(args.log.read_text(encoding='utf-8', errors='replace'))
        errors = validate(records, args.probe, args.windows, args.idle)
    except (OSError, LogError) as error:
        print(f'{args.log}: {error}', file=sys.stderr)
        return 1
    for error in errors:
        print(f'{args.log}: {error}', file=sys.stderr)
    if errors:
        return 1
    print('FLOOR_SUMMARY ' + json.dumps(summarize(records, args.probe), separators=(',', ':')))
    return 0


if __name__ == '__main__':
    sys.exit(main())
