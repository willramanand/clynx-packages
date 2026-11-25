"""Trust-boundary refusal tests for tools/compile-shaders.py."""
import importlib.util
import json
import struct
import tempfile
import unittest
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SPEC = importlib.util.spec_from_file_location("compile_shaders", REPO / "tools" / "compile-shaders.py")
CS = importlib.util.module_from_spec(SPEC)
assert SPEC and SPEC.loader
SPEC.loader.exec_module(CS)


class TestShaderTrustBoundaries(unittest.TestCase):
    def test_refuses_unsigned_dxil(self):
        unsigned = b"DXBC" + bytes(16) + bytes(16)
        with self.assertRaises(CS.Refused):
            CS.validate_dxil_blob(unsigned, "unsigned.dxil")

    def test_refuses_bad_dxil_magic(self):
        with self.assertRaises(CS.Refused):
            CS.validate_dxil_blob(b"NOPE" + b"\x01" * 32, "bad.dxil")

    def test_refuses_bad_spv_magic(self):
        blob = struct.pack("<5I", 0xDEADBEEF, 0x00010600, 0, 0, 0)
        with self.assertRaises(CS.Refused):
            CS.validate_spv_blob(blob, "bad.spv")

    def test_refuses_wrong_spv_version(self):
        blob = struct.pack("<5I", 0x07230203, 0x00010500, 0, 0, 0)
        with self.assertRaises(CS.Refused):
            CS.validate_spv_blob(blob, "v15.spv")

    def test_refuses_unaligned_spv(self):
        blob = struct.pack("<5I", 0x07230203, 0x00010600, 0, 0, 0) + b"\x00"
        with self.assertRaises(CS.Refused):
            CS.validate_spv_blob(blob, "unaligned.spv")

    def test_refuses_empty_lockfile(self):
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "shaders.lock.json"
            p.write_text(json.dumps({"schema": 1, "files": {}}), encoding="utf-8")
            with self.assertRaises(CS.Refused):
                CS.verify_lock(p, REPO)


if __name__ == "__main__":
    unittest.main()
