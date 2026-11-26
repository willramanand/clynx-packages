"""The backend's header/export surface includes aborting stubs (B20/V11)."""
import importlib.util
import json
from pathlib import Path
import unittest

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location('generate_wgpu', ROOT/'tools/bindings/wgpu.py')
generator = importlib.util.module_from_spec(spec)
spec.loader.exec_module(generator)


class BackendCapabilities(unittest.TestCase):
    def test_v135_pointer_return_signature(self):
        self.assertEqual(generator.function_return_type('const void *(WGPUBuffer, size_t, size_t)'), 'const void *')
        self.assertEqual(generator.function_return_type('WGPUFuture (WGPUBuffer, WGPUMapMode)'), 'WGPUFuture')

    def test_v11_rejects_declared_but_unimplemented_wait(self):
        capabilities = json.loads((ROOT/'tools/bindings/wgpu-capabilities.json').read_text())
        with self.assertRaisesRegex(RuntimeError, 'Unimplemented backend exports selected: wgpuInstanceWaitAny'):
            generator.validate_selection(['wgpuInstanceWaitAny'], capabilities)


if __name__ == '__main__': unittest.main()
