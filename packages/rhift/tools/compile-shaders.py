"""Compile and verify Rhift Slang shaders to DXIL (sm_6_0) + SPIR-V (spirv_1_6 / vulkan1.3).

Reuses the hash-pinned Slang, DXC, and SPIRV-Tools binaries from reference/c3/dependencies.json
as data (R-G8). Every tool binary is read with a size cap, SHA-256 verified against the pin,
checked against an exact allowed file list per tool dir (blocking side-loaded DLLs), and copied
into an isolated per-run snapshot directory before execution (closing verify-to-exec TOCTOU).

Modes:
  --build        Verify pinned tools, compile shaders/{triangle,mesh}.slang -> shaders/out/*.{dxil,spv},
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
import re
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
MAX_TOOL_FILE_BYTES = 256 * 1024 * 1024
TOOL_TIMEOUT = 120
VERSION_RE = re.compile(r"^[A-Za-z0-9._-]{1,64}\Z")
ALLOWED_TOOL_DIR_EXTRAS = {"pins.json", "licenses"}

ENTRIES = (
    ("triangle_vs", "triangle.slang", "vs_main", "vertex"),
    ("triangle_ps", "triangle.slang", "ps_main", "fragment"),
    ("mesh_vs", "mesh.slang", "vs_main", "vertex"),
    ("mesh_ps", "mesh.slang", "ps_main", "fragment"),
    ("textured_quad_vs", "textured_quad.slang", "vs_main", "vertex"),
    ("textured_quad_ps", "textured_quad.slang", "ps_main", "fragment"),
    ("compute_fill_cs", "compute_fill.slang", "cs_main", "compute"),
)

TRACKED_LOCK_FILES = (
    "shaders/triangle.slang",
    "shaders/mesh.slang",
    "shaders/textured_quad.slang",
    "shaders/compute_fill.slang",
    "shaders/out/triangle_vs.dxil",
    "shaders/out/triangle_ps.dxil",
    "shaders/out/triangle_vs.spv",
    "shaders/out/triangle_ps.spv",
    "shaders/out/mesh_vs.dxil",
    "shaders/out/mesh_ps.dxil",
    "shaders/out/mesh_vs.spv",
    "shaders/out/mesh_ps.spv",
    "shaders/out/textured_quad_vs.dxil",
    "shaders/out/textured_quad_ps.dxil",
    "shaders/out/textured_quad_vs.spv",
    "shaders/out/textured_quad_ps.spv",
    "shaders/out/compute_fill_cs.dxil",
    "shaders/out/compute_fill_cs.spv",
)


class Refused(Exception):
    pass


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_capped(path: Path, limit: int, label: str) -> bytes:
    try:
        with path.open("rb") as f:
            data = f.read(limit + 1)
    except OSError as err:
        raise Refused(f"cannot read {label}: {err}") from err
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


def _validated_tool_spec(deps: object, key: str) -> tuple[str, dict[str, str]]:
    if not isinstance(deps, dict) or key not in deps or not isinstance(deps[key], dict):
        raise Refused(f"dependencies.json missing tool object '{key}'")
    obj = deps[key]
    version = obj.get("version")
    if not isinstance(version, str) or not VERSION_RE.match(version):
        raise Refused(f"dependencies.json invalid version for '{key}': {version!r}")
    files = obj.get("files")
    if not isinstance(files, dict) or not files:
        raise Refused(f"dependencies.json missing 'files' map for '{key}'")
    clean: dict[str, str] = {}
    for rel_key, want_sha in files.items():
        if not isinstance(rel_key, str) or not isinstance(want_sha, str):
            raise Refused(f"dependencies.json malformed file pin under '{key}'")
        fname = Path(rel_key).name
        if not fname or fname in (".", ".."):
            raise Refused(f"dependencies.json invalid filename '{rel_key}' under '{key}'")
        clean[fname] = want_sha
    return version, clean


def verify_and_snapshot_tools(
    tc_root: Path, snapshot_root: Path, deps_path: Path = DEPS_JSON
) -> tuple[Path, Path, Path]:
    """Verify exact files + SHA-256 of pinned tools and copy verified bytes into snapshot_root."""
    raw = read_capped(deps_path, MAX_LOCK_BYTES, "dependencies.json")
    try:
        deps = json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as err:
        raise Refused(f"invalid dependencies.json: {err}") from err

    slang_ver, slang_files = _validated_tool_spec(deps, "slang")
    dxc_ver, dxc_files = _validated_tool_spec(deps, "dxc")
    spv_ver, spv_files = _validated_tool_spec(deps, "spirv_tools")

    specs = [
        ("slang", tc_root / f"slang-{slang_ver}", slang_files),
        ("dxc", tc_root / f"dxc-{dxc_ver}", dxc_files),
        ("spirv_tools", tc_root / f"spirv_tools-{spv_ver}", spv_files),
    ]
    snap_dirs: dict[str, Path] = {}
    for name, src_dir, pinned_map in specs:
        if not src_dir.is_dir() or src_dir.is_symlink():
            raise Refused(f"pinned tool directory missing or symlink: {src_dir}")
        allowed = set(pinned_map.keys()) | ALLOWED_TOOL_DIR_EXTRAS
        for entry in src_dir.iterdir():
            if entry.name not in allowed:
                raise Refused(f"unexpected file in pinned tool dir {src_dir.name}: {entry.name}")
        dst_dir = snapshot_root / name
        dst_dir.mkdir(parents=True, exist_ok=True)
        for fname, want_sha in pinned_map.items():
            fpath = src_dir / fname
            if not fpath.is_file() or fpath.is_symlink():
                raise Refused(f"pinned tool file missing or symlink: {fpath}")
            data = read_capped(fpath, MAX_TOOL_FILE_BYTES, fname)
            got = sha256_bytes(data)
            if got != want_sha:
                raise Refused(f"pinned tool SHA-256 mismatch for {fpath}: {got} != {want_sha}")
            (dst_dir / fname).write_bytes(data)
        snap_dirs[name] = dst_dir

    return snap_dirs["slang"] / "slangc.exe", snap_dirs["dxc"], snap_dirs["spirv_tools"] / "spirv-val.exe"


def validate_dxil_blob(blob: bytes, label: str) -> None:
    if len(blob) < 32 or len(blob) > MAX_BLOB_BYTES:
        raise Refused(f"{label}: invalid DXIL size {len(blob)}")
    if blob[:4] != b"DXBC":
        raise Refused(f"{label}: missing DXBC magic header")
    if not any(blob[4:20]):
        raise Refused(f"{label}: unsigned DXIL container (zero digest)")
    version, total_size, part_count = struct.unpack_from("<III", blob, 20)
    if version != 1:
        raise Refused(f"{label}: unsupported DXBC version {version}")
    if total_size != len(blob):
        raise Refused(f"{label}: DXBC header size {total_size} != actual {len(blob)}")
    if part_count == 0:
        raise Refused(f"{label}: DXBC container has 0 parts")
    table_end = 32 + part_count * 4
    if table_end > len(blob):
        raise Refused(f"{label}: DXBC part offset table truncated")
    for i in range(part_count):
        (off,) = struct.unpack_from("<I", blob, 32 + i * 4)
        if off < table_end or off + 8 > len(blob):
            raise Refused(f"{label}: DXBC part {i} offset {off} out of bounds")
        (part_size,) = struct.unpack_from("<I", blob, off + 4)
        if part_size > len(blob) - (off + 8):
            raise Refused(f"{label}: DXBC part {i} size {part_size} out of bounds")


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
    snap_root = work / "tools_snap"
    slangc, dxc_dir, spirv_val = verify_and_snapshot_tools(tc_root, snap_root)
    run_cwd = work / "cwd"
    run_cwd.mkdir(parents=True, exist_ok=True)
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
            cwd=str(run_cwd),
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
            cwd=str(run_cwd),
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
            cwd=str(run_cwd),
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
    if not isinstance(lock, dict) or type(lock.get("schema")) is not int or lock.get("schema") != 1:
        raise Refused("shaders.lock.json schema must be integer 1")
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
        if (
            not isinstance(meta, dict)
            or type(meta.get("bytes")) is not int
            or not isinstance(meta.get("sha256"), str)
        ):
            raise Refused(f"malformed lock entry for {rel}")
        p = repo / rel
        if not p.is_file() or p.is_symlink():
            raise Refused(f"locked file missing or symlink on disk: {rel}")
        data = read_capped(p, MAX_BLOB_BYTES, rel)
        if len(data) != meta["bytes"] or sha256_bytes(data) != meta["sha256"]:
            raise Refused(f"hash/size mismatch for {rel}")
        if rel.endswith(".dxil"):
            validate_dxil_blob(data, rel)
        elif rel.endswith(".spv"):
            validate_spv_blob(data, rel)
    print(f"[shaders] lock verified ({len(TRACKED_LOCK_FILES)}/{len(TRACKED_LOCK_FILES)} files, headers valid)")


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
                LOCK_FILE.write_bytes((json.dumps(lock, indent=2, sort_keys=True) + "\n").encode("utf-8"))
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
                        checked_in = read_capped(REPO / rel, MAX_BLOB_BYTES, rel)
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
