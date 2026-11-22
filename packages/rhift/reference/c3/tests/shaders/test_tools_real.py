"""Fetched real tools (RQ-13 S1): verify the repo's .local/toolchain and run the pinned spirv-val.

Skips with a reason when the tools are not fetched (`python -I tools/shaders/rhift-shaders.py fetch`).
The Vulkan SDK spirv-val (dependencies.json vulkan_sdk) is not a pin; it is only a cross-check here.
"""
from __future__ import annotations

import json
import os
import struct
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / 'tools' / 'shaders'))

from rhift_shaders import ToolchainError  # noqa: E402
from rhift_shaders import toolchain as tc  # noqa: E402


def _instr(opcode: int, *words: int) -> list[int]:
    return [(len(words) + 1) << 16 | opcode, *words]


def compute_module(with_return: bool = True) -> bytes:
    """Smallest Vulkan compute module: void main() {} at SPIR-V 1.6 (vulkan1.3 env)."""
    name = struct.unpack('<2I', b'main\0\0\0\0')
    body = [
        *_instr(17, 1),                       # OpCapability Shader
        *_instr(14, 0, 1),                    # OpMemoryModel Logical GLSL450
        *_instr(15, 5, 3, *name),             # OpEntryPoint GLCompute %3 "main"
        *_instr(16, 3, 17, 1, 1, 1),          # OpExecutionMode %3 LocalSize 1 1 1
        *_instr(19, 1),                       # %1 = OpTypeVoid
        *_instr(33, 2, 1),                    # %2 = OpTypeFunction %1
        *_instr(54, 1, 3, 0, 2),              # %3 = OpFunction %1 None %2
        *_instr(248, 4),                      # %4 = OpLabel
        *(_instr(253) if with_return else []),  # OpReturn
        *_instr(56),                          # OpFunctionEnd
    ]
    header = [0x07230203, 0x00010600, 0, 5, 0]
    return struct.pack(f'<{len(header) + len(body)}I', *header, *body)


def run_isolated(exe: Path, *args: str) -> subprocess.CompletedProcess:
    """Run a tool argv-only, empty temp cwd, env = SystemRoot + PATH(tool dir; System32)."""
    system_root = os.environ.get('SystemRoot', r'C:\Windows')
    env = {'SystemRoot': system_root, 'PATH': f'{exe.parent};{system_root}\\System32'}
    with tempfile.TemporaryDirectory() as cwd:
        return subprocess.run([str(exe), *args], cwd=cwd, env=env, capture_output=True, text=True, timeout=60)


def _toolchain():
    try:
        return tc.verify_tools(ROOT)
    except ToolchainError as error:
        if 'not fetched' in str(error):
            raise unittest.SkipTest(f'shader tools not fetched: {error}')
        raise


class RealTools(unittest.TestCase):
    def setUp(self):
        self.chain = _toolchain()
        self.temp = tempfile.TemporaryDirectory()
        self.dir = Path(self.temp.name)

    def tearDown(self):
        self.temp.cleanup()

    def validate(self, exe: Path, module: bytes) -> subprocess.CompletedProcess:
        path = self.dir / 'm.spv'
        path.write_bytes(module)
        return run_isolated(exe, '--target-env', 'vulkan1.3', str(path))

    def test_verify_tools_returns_lock_identity(self):
        lock = self.chain.lock_entry()
        self.assertEqual(sorted(lock), sorted(tc.NAMES))
        pins = tc.load_pins(ROOT / 'dependencies.json')
        for name, entry in lock.items():
            self.assertEqual(entry['archive_sha256'], pins[name]['sha256'])
            self.assertEqual(entry['files'], {tc.flat_name(p): d for p, d in pins[name]['files'].items()})
        json.dumps(lock)  # serializable, no Path objects
        self.assertNotIn(str(ROOT), json.dumps(lock))

    def test_pinned_spirv_val_version(self):
        result = run_isolated(self.chain.spirv_val, '--version')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('SPIRV-Tools v2026.4', result.stdout)
        self.assertIn('gef96ed76', result.stdout)

    def test_pinned_spirv_val_accepts_valid_rejects_broken(self):
        ok = self.validate(self.chain.spirv_val, compute_module())
        self.assertEqual(ok.returncode, 0, ok.stdout + ok.stderr)
        bad = self.validate(self.chain.spirv_val, compute_module(with_return=False))
        self.assertNotEqual(bad.returncode, 0)

    def test_vulkan_sdk_spirv_val_agrees(self):
        deps = json.loads((ROOT / 'dependencies.json').read_text(encoding='utf-8'))
        sdk = Path(deps.get('vulkan_sdk', {}).get('root', '')) / 'Bin' / 'spirv-val.exe'
        if not sdk.is_file():
            self.skipTest(f'Vulkan SDK spirv-val absent ({sdk}); cross-check only')
        for module in (compute_module(), compute_module(with_return=False)):
            pinned = self.validate(self.chain.spirv_val, module).returncode == 0
            other = self.validate(sdk, module).returncode == 0
            self.assertEqual(pinned, other)


if __name__ == '__main__':
    unittest.main()
