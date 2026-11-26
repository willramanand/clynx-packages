"""Trust-boundary refusal tests for tools/compile-shaders.py."""
import hashlib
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


def _sha(b: bytes) -> str:
    return hashlib.sha256(b).hexdigest()


def _make_valid_dxil(digest_byte: int = 0x11) -> bytes:
    part = b"DXIL" + struct.pack("<I", 4) + b"\x00\x00\x00\x00"
    total_size = 32 + 4 + len(part)
    return b"DXBC" + bytes([digest_byte]) * 16 + struct.pack("<IIII", 1, total_size, 1, 36) + part


class TestShaderTrustBoundaries(unittest.TestCase):
    def test_refuses_unsigned_dxil(self):
        unsigned = b"DXBC" + bytes(16) + struct.pack("<IIII", 1, 48, 1, 36) + b"DXIL" + struct.pack("<I", 4) + bytes(4)
        with self.assertRaises(CS.Refused):
            CS.validate_dxil_blob(unsigned, "unsigned.dxil")

    def test_refuses_dxil_size_mismatch_and_truncated_parts(self):
        good = _make_valid_dxil()
        CS.validate_dxil_blob(good, "good.dxil")
        with self.assertRaises(CS.Refused):
            CS.validate_dxil_blob(good[:-1], "truncated.dxil")
        bad_parts = b"DXBC" + b"\x11" * 16 + struct.pack("<III", 1, 36, 99) + b"\x00\x00\x00\x00"
        with self.assertRaises(CS.Refused):
            CS.validate_dxil_blob(bad_parts, "bad_parts.dxil")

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

    def test_refuses_boolean_schema_and_tampered_blob(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            p_bool = root / "bool.lock.json"
            p_bool.write_text(json.dumps({"schema": True, "files": {}}), encoding="utf-8")
            with self.assertRaises(CS.Refused):
                CS.verify_lock(p_bool, root)

            # Build valid fake tree + lock, then tamper one byte of a blob.
            dxil = _make_valid_dxil(0x11)
            spv = struct.pack("<5I", 0x07230203, 0x00010600, 0, 0, 0)
            contents = {
                "shaders/triangle.slang": b"// src\n",
                "shaders/mesh.slang": b"// mesh\n",
                "shaders/out/triangle_vs.dxil": dxil,
                "shaders/out/triangle_ps.dxil": dxil,
                "shaders/out/triangle_vs.spv": spv,
                "shaders/out/triangle_ps.spv": spv,
                "shaders/out/mesh_vs.dxil": dxil,
                "shaders/out/mesh_ps.dxil": dxil,
                "shaders/out/mesh_vs.spv": spv,
                "shaders/out/mesh_ps.spv": spv,
            }
            lock_files = {}
            for rel, data in contents.items():
                fp = root / rel
                fp.parent.mkdir(parents=True, exist_ok=True)
                fp.write_bytes(data)
                lock_files[rel] = {"sha256": _sha(data), "bytes": len(data)}
            lock_path = root / "shaders" / "shaders.lock.json"
            lock_path.write_text(json.dumps({"schema": 1, "files": lock_files}), encoding="utf-8")
            CS.verify_lock(lock_path, root)  # baseline ok

            # Tamper same-size byte -> must fail hash check.
            (root / "shaders/out/triangle_vs.dxil").write_bytes(_make_valid_dxil(0x22))
            with self.assertRaises(CS.Refused):
                CS.verify_lock(lock_path, root)

    def test_read_capped_refuses_oversize(self):
        with tempfile.TemporaryDirectory() as td:
            p = Path(td) / "big.bin"
            p.write_bytes(b"A" * 17)
            self.assertEqual(CS.read_capped(p, 17, "exact"), b"A" * 17)
            with self.assertRaises(CS.Refused):
                CS.read_capped(p, 16, "too_big")

    def test_verify_and_snapshot_tools_refuses_tampered_and_extra_dll(self):
        with tempfile.TemporaryDirectory() as td:
            root = Path(td)
            tc = root / "tc"
            snap = root / "snap"
            (tc / "slang-v1").mkdir(parents=True)
            (tc / "dxc-v1").mkdir(parents=True)
            (tc / "spirv_tools-v1").mkdir(parents=True)

            slang_b = b"slang-bin"
            dxc_b = b"dxc-bin"
            spv_b = b"spv-bin"
            (tc / "slang-v1" / "slangc.exe").write_bytes(slang_b)
            (tc / "dxc-v1" / "dxcompiler.dll").write_bytes(dxc_b)
            (tc / "spirv_tools-v1" / "spirv-val.exe").write_bytes(spv_b)

            deps = {
                "slang": {"version": "v1", "files": {"bin/slangc.exe": _sha(slang_b)}},
                "dxc": {"version": "v1", "files": {"bin/x64/dxcompiler.dll": _sha(dxc_b)}},
                "spirv_tools": {"version": "v1", "files": {"install/bin/spirv-val.exe": _sha(spv_b)}},
            }
            deps_path = root / "deps.json"
            deps_path.write_text(json.dumps(deps), encoding="utf-8")

            # Baseline succeeds and copies into snap.
            s_exe, d_dir, v_exe = CS.verify_and_snapshot_tools(tc, snap, deps_path)
            self.assertEqual(s_exe.read_bytes(), slang_b)
            self.assertEqual((d_dir / "dxcompiler.dll").read_bytes(), dxc_b)
            self.assertEqual(v_exe.read_bytes(), spv_b)

            # Side-loaded unexpected DLL must be refused.
            (tc / "dxc-v1" / "dxil.dll").write_bytes(b"evil")
            with self.assertRaises(CS.Refused):
                CS.verify_and_snapshot_tools(tc, root / "snap2", deps_path)
            (tc / "dxc-v1" / "dxil.dll").unlink()

            # Tampered pinned binary must be refused.
            (tc / "slang-v1" / "slangc.exe").write_bytes(b"tampered")
            with self.assertRaises(CS.Refused):
                CS.verify_and_snapshot_tools(tc, root / "snap3", deps_path)


if __name__ == "__main__":
    unittest.main()
