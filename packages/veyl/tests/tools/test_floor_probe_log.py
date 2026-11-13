"""SB4 floor-probe log parser: stage order, presents, occlusion flag, idle wakes, input bounds."""
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
_spec = importlib.util.spec_from_file_location('floor_probe_log', ROOT/'tools/floor_probe_log.py')
floor = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(floor)


def make_log(probe, windows=1, idle=False, hresult='0x00000000', wakes=0, order=None):
    lines = []
    for index, (stage, window) in enumerate(order or floor.expected_stages(probe, windows, idle)):
        record = {'stage': stage, 'window': window, 'tick_ms': 1, 'cpu_100ns': 2, 'working_set_bytes': 3,
                  'private_bytes': 4 + index, 'qpc_ns': 1_000_000 * (index + 1),
                  'since_process_create_ns': 30_000_000 + 1_000_000 * index}
        lines.append('MEMORY_STAGE ' + json.dumps(record))
    occluded = 0
    for window in range(1, windows + 1):
        lines.append('ADAPTER ' + json.dumps({'window': window, 'backend': 4, 'adapter_type': 1, 'vendor_id': 4318,
                                             'device_id': 11141, 'context_identity': 1}))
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


if __name__ == '__main__':
    unittest.main()
