#!/usr/bin/env python3
"""Offline Slang shader compiler & layout reflection verifier for Ptah (DXIL + SPIR-V)."""

from __future__ import annotations

import argparse
import glob
import json
import os
import pathlib
import shutil
import struct
import subprocess
import sys
import tempfile

REPO_ROOT = pathlib.Path(__file__).resolve().parent.parent
SHADERS_DIR = REPO_ROOT / "shaders"

ENTRYPOINTS: list[tuple[str, str, str]] = [
    ("quad.slang", "vs_quad", "vertex"),
    ("quad.slang", "fs_quad", "fragment"),
    ("path_slug.slang", "vs_path", "vertex"),
    ("path_slug.slang", "fs_path", "fragment"),
    ("composite.slang", "vs_composite", "vertex"),
    ("composite.slang", "fs_composite", "fragment"),
    ("backdrop_blur.slang", "vs_fullscreen", "vertex"),
    ("backdrop_blur.slang", "fs_blur_down", "fragment"),
    ("backdrop_blur.slang", "fs_blur_up", "fragment"),
]


def find_slangc() -> str:
    env = os.environ.get("SLANGC")
    if env and pathlib.Path(env).is_file():
        return env
    on_path = shutil.which("slangc")
    if on_path:
        return on_path
    candidates = sorted(glob.glob("C:/VulkanSDK/*/Bin/slangc.exe"), reverse=True)
    if candidates:
        return candidates[0]
    raise FileNotFoundError("slangc not found (set SLANGC or install VulkanSDK)")


def _extract_strides(refl: dict) -> dict[str, int]:
    """Extracts element byte sizes for buffer parameters from Slang reflection JSON."""
    strides: dict[str, int] = {}
    for param in refl.get("parameters", []):
        pname = param.get("name")
        ptype = param.get("type") or {}
        if not isinstance(pname, str) or not isinstance(ptype, dict):
            continue
        et = ptype.get("resultType") or ptype.get("elementType") or {}
        if not isinstance(et, dict):
            ev = ptype.get("elementVarLayout") or {}
            if isinstance(ev, dict):
                et = ev.get("type") or {}
        fields = et.get("fields") or []
        if fields:
            end_off = 0
            for f in fields:
                fb = f.get("binding") or {}
                if isinstance(fb.get("offset"), int) and isinstance(fb.get("size"), int):
                    end_off = max(end_off, fb["offset"] + fb["size"])
            if end_off > 0:
                strides[pname] = end_off
    return strides


def compile_all(out_dir: pathlib.Path, slangc: str) -> dict:
    out_dir.mkdir(parents=True, exist_ok=True)
    artifacts: list[dict] = []

    for src_name, entry, stage in ENTRYPOINTS:
        src_path = SHADERS_DIR / src_name
        spv_path = out_dir / f"{entry}.spv"
        dxil_path = out_dir / f"{entry}.dxil"
        refl_path = out_dir / f"{entry}.refl.json"

        cmd_spv = [
            slangc,
            str(src_path),
            "-I",
            str(SHADERS_DIR),
            "-target",
            "spirv",
            "-profile",
            "spirv_1_5",
            "-fvk-use-entrypoint-name",
            "-stage",
            stage,
            "-entry",
            entry,
            "-reflection-json",
            str(refl_path),
            "-o",
            str(spv_path),
        ]
        res_spv = subprocess.run(cmd_spv, capture_output=True, text=True, check=False)
        if res_spv.returncode != 0 or res_spv.stderr.strip():
            raise RuntimeError(f"slangc SPIR-V failed/warned for {src_name}:{entry}:\n{res_spv.stdout}\n{res_spv.stderr}")

        spv_bytes = spv_path.read_bytes()
        if len(spv_bytes) < 20 or struct.unpack_from("<I", spv_bytes, 0)[0] != 0x07230203:
            raise RuntimeError(f"invalid SPIR-V magic in {spv_path}")

        cmd_dxil = [
            slangc,
            str(src_path),
            "-I",
            str(SHADERS_DIR),
            "-target",
            "dxil",
            "-profile",
            "sm_6_6",
            "-stage",
            stage,
            "-entry",
            entry,
            "-o",
            str(dxil_path),
        ]
        res_dxil = subprocess.run(cmd_dxil, capture_output=True, text=True, check=False)
        if res_dxil.returncode != 0 or res_dxil.stderr.strip():
            raise RuntimeError(f"slangc DXIL failed/warned for {src_name}:{entry}:\n{res_dxil.stdout}\n{res_dxil.stderr}")

        dxil_bytes = dxil_path.read_bytes()
        if len(dxil_bytes) < 16 or dxil_bytes[:4] != b"DXBC":
            raise RuntimeError(f"invalid DXIL container magic in {dxil_path}")

        refl = json.loads(refl_path.read_text(encoding="utf-8"))
        strides = _extract_strides(refl)
        if "g_quads" in strides and strides["g_quads"] != 64:
            raise RuntimeError(f"{entry}: g_quads stride {strides['g_quads']} != 64 bytes")
        if "g_paint_words" in strides and strides["g_paint_words"] != 16:
            raise RuntimeError(f"{entry}: g_paint_words stride {strides['g_paint_words']} != 16 bytes")

        artifacts.append(
            {
                "source": src_name,
                "entry": entry,
                "stage": stage,
                "spv_bytes": len(spv_bytes),
                "dxil_bytes": len(dxil_bytes),
                "strides": strides,
            }
        )

    return {"slangc": slangc, "count": len(artifacts), "entrypoints": artifacts}


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Compile Ptah Slang shaders to DXIL + SPIR-V")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--check", action="store_true", help="Compile all shaders into a temporary directory and verify")
    group.add_argument("--out-dir", type=pathlib.Path, help="Emit .dxil, .spv, and .refl.json outputs here")
    args = parser.parse_args(argv)

    slangc = find_slangc()
    if args.check:
        with tempfile.TemporaryDirectory() as td:
            summary = compile_all(pathlib.Path(td), slangc)
    else:
        summary = compile_all(args.out_dir, slangc)
    print(json.dumps(summary, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
