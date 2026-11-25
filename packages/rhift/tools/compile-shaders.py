"""Compile and verify G1 Slang shaders to DXIL (sm_6_0) + SPIR-V (spirv_1_6 / vulkan1.3).

Reuses the hash-pinned Slang, DXC, and SPIRV-Tools binaries from reference/c3/dependencies.json
as data (R-G8). Every tool binary is SHA-256 verified before execution, executed with argv only
and minimal environment, outputs are size-capped and header-validated, and SPIR-V is validated
with spirv-val --target-env vulkan1.3.

Modes:
  --build        Verify pinned tools, compile shaders/triangle.slang -> shaders/out/*.{dxil,spv},
                 and write shaders/shaders.lock.json (Windows only).
  --check        Verify lockfile + recompile into isolated scratch dir and assert byte-identical
                 blobs (Windows; on Linux verifies lockfile + binary headers).
  --verify-lock  Cross-platform fast gate: verify shaders/shaders.lock.json hashes and binary
                 headers without invoking Windows shader tools.
"""
import argparse
import hashlib
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
SHADERS_DIR = REPO / "shaders"
OUT_DIR = SHADERS_DIR / "out"
LOCK_FILE = SHADERS_DIR / "shaders.lock.json"
DEPS_JSON = REPO / "reference" / "c3" / "dependencies.json"

WINDOWS = os.name == "nt"
MAX_BLOB_BYTES = 16 * 1024 * 1024
MAX_LOCK_BYTES = 1 * 1024 * 1024
TOOL_TIMEOUT = 120

ENTRIES = (
    ("triangle_vs", "triangle.slang", "vs_main", "vertex"),
    ("triangle_ps", "triangle.slang", "ps_main", "fragment"),
)

TRACKED_LOCK_FILES = (
    "shaders/triangle.slang",
    "shaders/out/triangle_vs.dxil",
    "shaders/out/triangle_ps.dxil",
    "shaders/out/triangle_vs.spv",
    "shaders/out/triangle_ps.spv",
)


class Refused(Exception):
    pass


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_capped(path: Path, limit: int, label: str) -> bytes:
    with path.open("rb") as f:
        data = f.read(limit + 1)
    if len(data) > limit:
        raise Refused(f"{label} exceeds {limit} bytes")
    return data


def find_toolchain_root() -> Path:
    candidates = []
    if env_dir := os.environ.get("RHIFT_TOOLCHAIN_DIR"):
        candidates.append(Path(env_dir))
    candidates.append(REPO / ".local" / "toolchain")
    # Support git worktrees located under <main-repo>/.wt/<name>.
    candidates.append(REPO.parent.parent / ".local" / "toolchain")
    for c in candidates:
        if c.is_dir():
            return c
    raise Refused(
        "pinned shader toolchain dir not found (checked RHIFT_TOOLCHAIN_DIR, .local/toolchain)"
    )


def verify_pinned_tools(tc_root: Path, deps_path: Path = DEPS_JSON) -> tuple[Path, Path, Path]:
    deps = json.loads(read_capped(deps_path, MAX_LOCK_BYTES, "dependencies.json").decode("utf-8"))
    slang_dir = tc_root / f"slang-{deps['slang']['version']}"
    dxc_dir = tc_root / f"dxc-{deps['dxc']['version']}"
    spv_dir = tc_root / f"spirv_tools-{deps['spirv_tools']['version']}"

    checks = [
        (slang_dir, deps["slang"]["files"]),
        (dxc_dir, deps["dxc"]["files"]),
        (spv_dir, deps["spirv_tools"]["files"]),
    ]
    for base, file_map in checks:
        for rel_key, want_sha in file_map.items():
            # Toolchain layout flattens bin/ / bin/x64/ / install/bin/ to basename.
            fname = Path(rel_key).name
            fpath = base / fname
            if not fpath.is_file():
                raise Refused(f"pinned tool file missing: {fpath}")
            got = sha256_bytes(fpath.read_bytes())
            if got != want_sha:
                raise Refused(f"pinned tool SHA-256 mismatch for {fpath}: {got} != {want_sha}")

    return slang_dir / "slangc.exe", dxc_dir, spv_dir / "spirv-val.exe"


def validate_dxil_blob(blob: bytes, label: str) -> None:
    if len(blob) < 32 or len(blob) > MAX_BLOB_BYTES:
        raise Refused(f"{label}: invalid DXIL size {len(blob)}")
    if blob[:4] != b"DXBC":
        raise Refused(f"{label}: missing DXBC magic header")
    if not any(blob[4:20]):
        raise Refused(f"{label}: unsigned DXIL container (zero digest)")


def validate_spv_blob(blob: bytes, label: str) -> None:
    if len(blob) < 20 or len(blob) > MAX_BLOB_BYTES or (len(blob) % 4) != 0:
        raise Refused(f"{label}: invalid SPIR-V size {len(blob)}")
    magic, version = struct.unpack_from("<II", blob, 0)
    if magic != 0x07230203:
        raise Refused(f"{label}: bad SPIR-V magic 0x{magic:08x}")
    major = (version >> 16) & 0xFF
    minor = (version >> 8) & 0xFF
    if (major, minor) != (1, 6):
        raise Refused(f"{label}: expected SPIR-V 1.6, got {major}.{minor}")


def minimal_env(tool_dir: Path) -> dict[str, str]:
    sys_root = os.environ.get("SystemRoot", r"C:\Windows")
    return {
        "SystemRoot": sys_root,
        "PATH": f"{tool_dir};{Path(sys_root) / 'System32'}",
    }


def compile_all(work: Path) -> dict[str, bytes]:
    tc_root = find_toolchain_root()
    slangc, dxc_dir, spirv_val = verify_pinned_tools(tc_root)
    built: dict[str, bytes] = {}
    for name, src_rel, entry, stage in ENTRIES:
        src = (SHADERS_DIR / src_rel).resolve()
        if not src.is_file():
            raise Refused(f"shader source missing: {src}")

        # DXIL (sm_6_0)
        dxil_out = work / f"{name}.dxil"
        dxil_cmd = [
            str(slangc),
            str(src),
            "-entry",
            entry,
            "-stage",
            stage,
            "-target",
            "dxil",
            "-profile",
            "sm_6_0",
            "-warnings-as-errors",
            "all",
            "-dxc-path",
            str(dxc_dir),
            "-o",
            str(dxil_out),
        ]
        res = subprocess.run(
            dxil_cmd,
            cwd=str(work),
            env=minimal_env(slangc.parent),
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=TOOL_TIMEOUT,
        )
        if res.returncode != 0 or res.stdout.strip() or res.stderr.strip():
            raise Refused(f"slangc dxil failed for {name} (rc={res.returncode}):\n{res.stdout}\n{res.stderr}")
        dxil_bytes = read_capped(dxil_out, MAX_BLOB_BYTES, f"{name}.dxil")
        validate_dxil_blob(dxil_bytes, f"{name}.dxil")
        built[f"shaders/out/{name}.dxil"] = dxil_bytes

        # SPIR-V (spirv_1_6 / vulkan1.3)
        spv_out = work / f"{name}.spv"
        spv_cmd = [
            str(slangc),
            str(src),
            "-entry",
            entry,
            "-stage",
            stage,
            "-target",
            "spirv",
            "-profile",
            "spirv_1_6",
            "-fvk-use-entrypoint-name",
            "-warnings-as-errors",
            "all",
            "-o",
            str(spv_out),
        ]
        res = subprocess.run(
            spv_cmd,
            cwd=str(work),
            env=minimal_env(slangc.parent),
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=TOOL_TIMEOUT,
        )
        if res.returncode != 0 or res.stdout.strip() or res.stderr.strip():
            raise Refused(f"slangc spirv failed for {name} (rc={res.returncode}):\n{res.stdout}\n{res.stderr}")
        spv_bytes = read_capped(spv_out, MAX_BLOB_BYTES, f"{name}.spv")
        validate_spv_blob(spv_bytes, f"{name}.spv")

        val_res = subprocess.run(
            [str(spirv_val), "--target-env", "vulkan1.3", str(spv_out)],
            cwd=str(work),
            env=minimal_env(spirv_val.parent),
            stdin=subprocess.DEVNULL,
            capture_output=True,
            text=True,
            timeout=TOOL_TIMEOUT,
        )
        if val_res.returncode != 0 or val_res.stdout.strip() or val_res.stderr.strip():
            raise Refused(
                f"spirv-val failed for {name} (rc={val_res.returncode}):\n{val_res.stdout}\n{val_res.stderr}"
            )
        built[f"shaders/out/{name}.spv"] = spv_bytes
    return built


def collect_lock(repo: Path = REPO) -> dict:
    files = {}
    for rel in TRACKED_LOCK_FILES:
        p = repo / rel
        if not p.is_file():
            raise Refused(f"tracked shader file missing: {rel}")
        data = read_capped(p, MAX_BLOB_BYTES, rel)
        files[rel] = {"sha256": sha256_bytes(data), "bytes": len(data)}
    return {"schema": 1, "targets": {"dxil": "sm_6_0", "spirv": "spirv_1_6/vulkan1.3"}, "files": files}


def verify_lock(lock_path: Path = LOCK_FILE, repo: Path = REPO) -> None:
    if not lock_path.is_file():
        raise Refused(f"shader lockfile missing: {lock_path}")
    raw = read_capped(lock_path, MAX_LOCK_BYTES, "shaders.lock.json")
    try:
        lock = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as err:
        raise Refused(f"invalid shaders.lock.json: {err}") from err
    if not isinstance(lock, dict) or lock.get("schema") != 1:
        raise Refused("shaders.lock.json schema must be 1")
    files = lock.get("files")
    if not isinstance(files, dict):
        raise Refused("shaders.lock.json 'files' must be an object")
    if set(files.keys()) != set(TRACKED_LOCK_FILES):
        raise Refused(
            f"shaders.lock.json key mismatch: missing={sorted(set(TRACKED_LOCK_FILES) - set(files.keys()))}, "
            f"extra={sorted(set(files.keys()) - set(TRACKED_LOCK_FILES))}"
        )
    for rel in TRACKED_LOCK_FILES:
        meta = files[rel]
        if not isinstance(meta, dict) or not isinstance(meta.get("bytes"), int) or not isinstance(meta.get("sha256"), str):
            raise Refused(f"malformed lock entry for {rel}")
        p = repo / rel
        if not p.is_file():
            raise Refused(f"locked file missing on disk: {rel}")
        data = read_capped(p, MAX_BLOB_BYTES, rel)
        if len(data) != meta["bytes"] or sha256_bytes(data) != meta["sha256"]:
            raise Refused(f"hash/size mismatch for {rel}")
        if rel.endswith(".dxil"):
            validate_dxil_blob(data, rel)
        elif rel.endswith(".spv"):
            validate_spv_blob(data, rel)
    print(f"[shaders] lock verified ({len(TRACKED_LOCK_FILES)}/5 files, headers valid)")


def main() -> int:
    ap = argparse.ArgumentParser()
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--build", action="store_true")
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--verify-lock", action="store_true")
    args = ap.parse_args()

    try:
        if args.verify_lock:
            verify_lock()
            return 0

        if args.build:
            if not WINDOWS:
                raise Refused("--build requires Windows pinned shader tools")
            base = Path("C:/repos/tmp/rhift")
            base.mkdir(parents=True, exist_ok=True)
            work = Path(tempfile.mkdtemp(prefix="rhift-shd-", dir=str(base)))
            try:
                built = compile_all(work)
                OUT_DIR.mkdir(parents=True, exist_ok=True)
                for rel, data in built.items():
                    (REPO / rel).write_bytes(data)
                    print(f"[shaders] wrote {rel} ({len(data)} B, sha256={sha256_bytes(data)[:12]}..)")
                lock = collect_lock()
                LOCK_FILE.write_text(json.dumps(lock, indent=2, sort_keys=True) + "\n", encoding="utf-8")
                print(f"[shaders] wrote {LOCK_FILE.relative_to(REPO).as_posix()}")
            finally:
                shutil.rmtree(work, ignore_errors=True)
            return 0

        if args.check:
            verify_lock()
            if WINDOWS:
                base = Path("C:/repos/tmp/rhift")
                base.mkdir(parents=True, exist_ok=True)
                work = Path(tempfile.mkdtemp(prefix="rhift-shd-", dir=str(base)))
                try:
                    fresh = compile_all(work)
                    for rel, data in fresh.items():
                        checked_in = (REPO / rel).read_bytes()
                        if checked_in != data:
                            raise Refused(f"shader regen NOT byte-identical for {rel}")
                        print(f"[shaders] {rel} regen byte-identical ({len(data)} B)")
                finally:
                    shutil.rmtree(work, ignore_errors=True)
            return 0
    except Refused as err:
        print(f"[shaders] ERROR: {err}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
