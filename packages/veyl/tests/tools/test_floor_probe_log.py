"""SB4 floor-probe log parser: stage order, presents, occlusion flag, idle wakes, input bounds."""
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location('floor_probe_log', ROOT/'tools/floor_probe_log.py')
floor = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(floor)


def make_log(probe, windows=1, idle=False, hresult='0x00000000', wakes=0, order=None, gpu_matches=1):
    lines = []
    measured = False
    for index, (stage, window) in enumerate(order or floor.expected_stages(probe, windows, idle)):
        measured = measured or stage == 'adapter_selected'
        gpu = 1_000_000 + index if measured and gpu_matches else None
        record = {'stage': stage, 'window': window, 'tick_ms': 1, 'cpu_100ns': 2, 'working_set_bytes': 3,
                  'private_bytes': 4 + index, 'gpu_local': gpu, 'gpu_nonlocal': gpu, 'qpc_ns': 1_000_000 * (index + 1),
                  'since_process_create_ns': 30_000_000 + 1_000_000 * index}
        lines.append('MEMORY_STAGE ' + json.dumps(record))
    occluded = 0
    for window in range(1, windows + 1):
        lines.append('ADAPTER ' + json.dumps({'window': window, 'backend': 4, 'adapter_type': 1, 'vendor_id': 4318,
                                             'device_id': 11141, 'context_identity': 1,
                                             'gpu_memory_matches': gpu_matches}))
        if probe == 'dx12':
            flag = int(hresult, 16) == floor.DXGI_STATUS_OCCLUDED
            present = {'window': window, 'hresult': hresult, 'occluded': flag}
        else:
            flag = False
            present = {'window': window, 'texture_status': 1, 'present_status': 1, 'occluded': False}
        occluded += flag
        lines.append('FLOOR_PRESENT ' + json.dumps(present))
    if idle:
        lines.append('IDLE_RESULT ' + json.dumps({'elapsed_ms': 3000, 'polls': wakes, 'wakes': wakes,
                                                 'end_marker_timeouts': 1}))
    lines.append('FLOOR_RESULT ' + json.dumps({'probe': probe, 'windows': windows, 'mode': 'idle' if idle else 'first_present',
                                               'presents': windows, 'occluded_presents': occluded, 'visible': False}))
    lines.append('unrelated noise line')
    return '\n'.join(lines)


def check(text, probe, windows=1, idle=False):
    return floor.validate(floor.parse(text), probe, windows, idle)


class FloorProbeLog(unittest.TestCase):
    def test_valid_logs_pass_and_summarize(self):
        for probe in ('dx12', 'wgpu'):
            for windows, idle in ((1, False), (3, True)):
                text = make_log(probe, windows, idle)
                self.assertEqual(check(text, probe, windows, idle), [], (probe, windows, idle))
        summary = floor.summarize(floor.parse(make_log('wgpu', 2, True)), 'wgpu')
        self.assertEqual(summary['pre_main_ms'], 30.0)
        self.assertIn('first_presented#2', summary['stage_ms_from_process_create'])
        self.assertEqual(summary['idle']['wakes'], 0)

    def test_pinned_single_window_stage_lists(self):
        self.assertEqual(floor.expected_stages('dx12', 1, False), [
            ('main_entered', 0), ('native_window_created', 1), ('instance_created', 1), ('adapter_selected', 1),
            ('device_created', 1), ('surface_configured', 1), ('shader_module_created', 1), ('pipeline_created', 1),
            ('first_submitted', 1), ('first_presented', 1), ('renderer_released', 0)])
        self.assertEqual(floor.expected_stages('wgpu', 1, True), [
            ('main_entered', 0), ('native_window_created', 1), ('instance_created', 1), ('surface_created', 1),
            ('adapter_selected', 1), ('device_created', 1), ('surface_configured', 1), ('shader_module_created', 1),
            ('pipeline_created', 1), ('first_submitted', 1), ('first_presented', 1), ('settled_idle', 0),
            ('renderer_released', 0)])

    def test_clock_fields_are_enforced(self):
        log = make_log('dx12')
        backwards = log.replace('"qpc_ns": 3000000', '"qpc_ns": 1', 1)
        self.assertNotEqual(backwards, log)
        self.assertTrue(any('qpc_ns not monotonic' in e for e in check(backwards, 'dx12')))
        unanchored = log.replace('"since_process_create_ns": 32000000', '"since_process_create_ns": 0', 1)
        self.assertNotEqual(unanchored, log)
        self.assertTrue(any('missing process-creation anchor' in e for e in check(unanchored, 'dx12')))

    def test_gpu_memory_fields(self):
        log = make_log('wgpu')
        self.assertTrue(any("'gpu_local' missing" in e for e in check(log.replace('"gpu_local"', '"gpu"', 1), 'wgpu')))
        unmeasured = log.replace('"gpu_local": 1000005', '"gpu_local": null', 1)
        self.assertNotEqual(unmeasured, log)
        self.assertTrue(any('unmeasured after adapter' in e for e in check(unmeasured, 'wgpu')))
        self.assertEqual(check(make_log('wgpu', gpu_matches=2), 'wgpu'), [])  # ambiguous -> max over matches, ints
        self.assertEqual(check(make_log('wgpu', gpu_matches=0), 'wgpu'), [])  # no DXGI match -> null allowed
        ambiguous_null = make_log('wgpu', gpu_matches=2).replace('"gpu_local": 1000005', '"gpu_local": null', 1)
        self.assertTrue(check(ambiguous_null, 'wgpu'))
        summary = floor.summarize(floor.parse(log), 'wgpu')
        self.assertIsNone(summary['gpu_local_bytes']['main_entered'])
        self.assertEqual(summary['gpu_local_bytes']['renderer_released'], 1_000_011)

    def test_stage_order_is_enforced(self):
        stages = floor.expected_stages('dx12', 1, False)
        swapped = list(stages)
        swapped[2], swapped[3] = swapped[3], swapped[2]
        self.assertTrue(any('stage order' in e for e in check(make_log('dx12', order=swapped), 'dx12')))
        self.assertTrue(check(make_log('dx12', 2), 'dx12', 1))  # window count mismatch

    def test_wgpu_order_differs_from_dx12(self):
        self.assertTrue(check(make_log('dx12'), 'wgpu'))

    def test_failed_present_and_occlusion_flag(self):
        self.assertTrue(any('Present failed' in e for e in check(make_log('dx12', hresult='0x887A0005'), 'dx12')))
        occluded = make_log('dx12', hresult='0x087A0001')
        self.assertEqual(check(occluded, 'dx12'), [])  # success code, flagged
        unflagged = occluded.replace('"occluded": true', '"occluded": false')
        self.assertTrue(any('occluded flag' in e for e in check(unflagged, 'dx12')))

    def test_idle_wakes_must_be_zero(self):
        self.assertTrue(any('idle wakes 2' in e for e in check(make_log('wgpu', idle=True, wakes=2), 'wgpu', idle=True)))
        self.assertTrue(check(make_log('wgpu', idle=False), 'wgpu', idle=True))

    def test_bounds_and_malformed_input(self):
        with self.assertRaises(floor.LogError):
            floor.parse('x\n' * (floor.MAX_LINES + 1))
        with self.assertRaises(floor.LogError):
            floor.parse('a' * (floor.MAX_LOG_BYTES + 1))
        with self.assertRaises(floor.LogError):
            floor.parse('MEMORY_STAGE {not json')
        with self.assertRaises(floor.LogError):
            floor.expected_stages('dx12', 17, False)
        missing = make_log('dx12').replace('"qpc_ns"', '"qpc"', 1)
        self.assertTrue(any('qpc_ns' in e for e in check(missing, 'dx12')))


class DescriptorBoundMirrorTest(unittest.TestCase):
    """L4a: P-wg must request the engine's descriptor heap bound, or floor vs engine is not like for like."""

    def test_probe_mirrors_engine_bound(self):
        import re
        engine = (ROOT/'src/render/wgpu/descriptor_budget.c3').read_text(encoding='utf-8')
        probe = (ROOT/'tests/platform/windows/wgpu_floor_probe.c').read_text(encoding='utf-8')
        engine_bound = re.findall(r'^const uint NON_SAMPLER_BINDINGS\b[^=]*=(\d+);', engine, re.M)
        probe_bound = re.findall(r'^#define FLOOR_NON_SAMPLER_BINDINGS (\d+)u$', probe, re.M)
        self.assertEqual(len(engine_bound), 1, 'engine bound not found as one integer literal')
        self.assertEqual(len(probe_bound), 1, 'probe bound not found as one integer literal')
        self.assertEqual(engine_bound[0], probe_bound[0], 'P-wg descriptor bound drifted from the engine')


if __name__ == '__main__':
    unittest.main()
