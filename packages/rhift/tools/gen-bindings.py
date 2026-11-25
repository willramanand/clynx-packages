"""Generate and verify Rhift C/COM bindings via `crux bind-c`.

Targets:
  - D3D12 + DXGI (COM, windows-x64): bindings/d3d12/src/d3d12.cx (+ .bind-c.toml)
  - Vulkan Windows (windows-x64, Win32 surface): bindings/vulkan/src/win32.cx (+ .bind-c.toml)
  - Vulkan Linux (linux-x64, xcb surface): bindings/vulkan/src/linux.cx (+ .bind-c.toml)

Modes:
  --generate       Generate bindings for the current OS (or both when --wsl is passed on Windows)
                   and update bindings/bindings.lock.json.
  --check          Regenerate into scratch dir, assert byte-identical match to checked-in files,
                   verify lockfile hashes, layout parity vs clang, and D-C363 COM safety rules.
  --verify-layout  Fast gate check: verify checked-in hashes against bindings.lock.json,
                   check 100% struct/union layout parity via `cruxc check --emit-layout`,
                   and check D-C363 COM safety rules.
"""
import argparse
import hashlib
import json
import os
import re
import shutil
import subprocess
import sys
import tempfile
import time
import tomllib
import xml.etree.ElementTree as ET
from pathlib import Path

REPO = Path(__file__).resolve().parent.parent
BINDINGS = REPO / "bindings"
LOCK_FILE = BINDINGS / "bindings.lock.json"
COM_OVERLAY = BINDINGS / "com-overlay.toml"

WINDOWS = os.name == "nt"
DEFAULT_WIN_CRUX = Path("C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/crux.exe")
DEFAULT_WIN_CRUXC = Path("C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe")
DEFAULT_LINUX_CRUX = Path("/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/crux")
DEFAULT_LINUX_CRUXC = Path("/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc")

WIN_SDK_VERSION = "10.0.26100.0"
WIN_SDK_ROOT = Path("C:/Program Files (x86)/Windows Kits/10")
VULKAN_SDK_ROOT_WIN = Path(os.environ.get("VULKAN_SDK", "C:/VulkanSDK/1.4.341.1"))
VULKAN_SDK_ROOT_LINUX = Path(os.environ.get("RHIFT_VULKAN_SDK_LINUX", "/mnt/c/VulkanSDK/1.4.341.1"))

D3D12_BOUND_HEADERS = (
    "unknwnbase.h",
    "objidlbase.h",
    "d3d12.h",
    "d3d12sdklayers.h",
    "d3dcommon.h",
    "dxgi.h",
    "dxgi1_2.h",
    "dxgi1_3.h",
    "dxgi1_4.h",
    "dxgi1_5.h",
    "dxgi1_6.h",
    "dxgicommon.h",
    "dxgiformat.h",
    "dxgitype.h",
    "dxgidebug.h",
)

D3D12_UMBRELLA = """#define CINTERFACE
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <rpc.h>
#include <rpcndr.h>
#include <unknwnbase.h>
#include <objidlbase.h>
#include <d3d12.h>
#include <d3d12sdklayers.h>
#include <dxgi1_6.h>
#include <dxgidebug.h>
"""

VK_WIN32_UMBRELLA = """#define WIN32_LEAN_AND_MEAN
#define VK_USE_PLATFORM_WIN32_KHR
#include <windows.h>
#include <vulkan/vulkan.h>
"""

VK_LINUX_UMBRELLA = """#define VK_USE_PLATFORM_XCB_KHR
#include <xcb/xcb.h>
#include <vulkan/vulkan.h>
"""

# Bounded vk.xml limits (untrusted input bounds, matching Crux H9.3a).
VK_XML_MAX_BYTES = 64 * 1024 * 1024
VK_XML_MAX_DEPTH = 64
VK_XML_MAX_ELEMENTS = 4 * 1024 * 1024
IDENT_RE = re.compile(r"[A-Za-z_][A-Za-z0-9_]*\Z")


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1 << 20):
            h.update(chunk)
    return h.hexdigest()


def resolve_tools(crux_arg: str | None, cruxc_arg: str | None) -> tuple[Path, Path]:
    if WINDOWS:
        crux = Path(crux_arg or os.environ.get("CRUX_BIN") or DEFAULT_WIN_CRUX)
        cruxc = Path(cruxc_arg or os.environ.get("CRUXC_BIN") or DEFAULT_WIN_CRUXC)
    else:
        crux = Path(crux_arg or os.environ.get("CRUX_LINUX_BIN") or DEFAULT_LINUX_CRUX)
        cruxc = Path(cruxc_arg or os.environ.get("CRUXC_LINUX_BIN") or DEFAULT_LINUX_CRUXC)
    if not crux.is_file():
        raise SystemExit(f"crux not found: {crux}")
    if not cruxc.is_file():
        raise SystemExit(f"cruxc not found: {cruxc}")
    return crux, cruxc


def clang_builtin_include() -> Path:
    candidates = [
        "C:/Program Files/LLVM/bin/clang.exe" if WINDOWS else "/usr/bin/clang-23",
        "clang",
    ]
    for c in candidates:
        if shutil.which(c) or Path(c).is_file():
            res = subprocess.run([c, "-print-resource-dir"], capture_output=True, text=True, timeout=30)
            if res.returncode == 0 and res.stdout.strip():
                p = Path(res.stdout.strip()) / "include"
                if p.is_dir():
                    return p
    raise SystemExit("cannot locate clang resource include directory")


def windows_sdk_roots() -> tuple[list[Path], list[Path]]:
    inc_root = WIN_SDK_ROOT / "Include" / WIN_SDK_VERSION
    um = inc_root / "um"
    shared = inc_root / "shared"
    ucrt = inc_root / "ucrt"
    for d in (um, shared, ucrt):
        if not d.is_dir():
            raise SystemExit(f"Windows SDK directory missing: {d}")

    vswhere = Path(os.environ.get("ProgramFiles(x86)", "C:/Program Files (x86)")) / (
        "Microsoft Visual Studio/Installer/vswhere.exe"
    )
    if not vswhere.is_file():
        raise SystemExit(f"vswhere.exe not found: {vswhere}")
    vs_root = subprocess.run(
        [
            str(vswhere),
            "-latest",
            "-products",
            "*",
            "-requires",
            "Microsoft.VisualStudio.Component.VC.Tools.x86.x64",
            "-property",
            "installationPath",
        ],
        capture_output=True,
        text=True,
        timeout=30,
    ).stdout.strip()
    if not vs_root:
        raise SystemExit("Visual Studio C++ x64 tools not found")
    msvc_base = Path(vs_root) / "VC" / "Tools" / "MSVC"
    msvc_versions = sorted([p for p in msvc_base.iterdir() if p.is_dir()], reverse=True)
    if not msvc_versions:
        raise SystemExit(f"No MSVC version under {msvc_base}")
    msvc_inc = msvc_versions[0] / "include"
    if not msvc_inc.is_dir():
        raise SystemExit(f"MSVC include missing: {msvc_inc}")
    return [um, shared], [ucrt, msvc_inc]


def generate_vk_overlay(vk_xml: Path, out_toml: Path) -> None:
    if vk_xml.stat().st_size > VK_XML_MAX_BYTES:
        raise SystemExit(f"vk.xml exceeds {VK_XML_MAX_BYTES} bytes")
    data = vk_xml.read_bytes()
    if len(data) > VK_XML_MAX_BYTES:
        raise SystemExit(f"vk.xml exceeds {VK_XML_MAX_BYTES} bytes")
    if re.search(rb"<!\s*(DOCTYPE|ENTITY)", data, re.IGNORECASE):
        raise SystemExit("vk.xml contains forbidden DOCTYPE/ENTITY declaration")

    parser = ET.XMLPullParser(events=("start", "end"))
    depth = 0
    elements = 0
    root = None
    for start in range(0, len(data), 1 << 20):
        parser.feed(data[start : start + (1 << 20)])
        for event, elem in parser.read_events():
            if event == "start":
                depth += 1
                elements += 1
                if root is None:
                    root = elem
                if depth > VK_XML_MAX_DEPTH:
                    raise SystemExit(f"vk.xml exceeds depth {VK_XML_MAX_DEPTH}")
                if elements > VK_XML_MAX_ELEMENTS:
                    raise SystemExit(f"vk.xml exceeds {VK_XML_MAX_ELEMENTS} elements")
            else:
                depth -= 1
    parser.close()
    if root is None or root.tag != "registry":
        raise SystemExit("vk.xml root element is not <registry>")

    rows = []
    seen = set()
    for command in root.iter("command"):
        proto = command.find("proto")
        if proto is None or proto.find("name") is None:
            continue
        function = (proto.find("name").text or "").strip()
        if not IDENT_RE.match(function) or function in seen:
            continue
        seen.add(function)
        params = [p for p in command.findall("param") if p.get("api") in (None, "vulkan")]
        names = [
            (p.find("name").text or "").strip() if p.find("name") is not None else "" for p in params
        ]
        for param, name in zip(params, names):
            decl = "".join(param.itertext())
            if "*" not in decl or not IDENT_RE.match(name):
                continue
            is_const = decl.lstrip().startswith("const")
            length = param.get("len")
            optional = (param.get("optional") or "").split(",")[0] == "true"
            row = {"function": function, "param": name}
            if length:
                first = length.split(",")[0]
                parts = first.split("->")
                if first == "null-terminated":
                    row["contract"] = "cstring"
                elif parts[0] in names and all(IDENT_RE.match(part) for part in parts):
                    row["contract"] = "reads" if is_const else "writes"
                    row["len"] = first
                else:
                    row["contract"] = "unknown"
            else:
                row["contract"] = "optional" if optional else "nonnull"
            rows.append(row)

    lines = ["# Generated from vk.xml by tools/gen-bindings.py. Do not edit.", "schema = 1"]
    for row in rows:
        lines.append("")
        lines.append("[[param]]")
        for key in ("function", "param", "contract", "len"):
            if key in row:
                lines.append(f'{key} = "{row[key]}"')
    out_toml.write_text("\n".join(lines) + "\n", encoding="utf-8")


def run_bind_c(crux: Path, header: Path, module: str, target: str, out_cx: Path, extra_args: list[str]) -> str:
    out_cx.parent.mkdir(parents=True, exist_ok=True)
    cmd = [
        str(crux),
        "bind-c",
        "--header",
        str(header),
        "--module",
        module,
        "--target",
        target,
        "--out",
        str(out_cx),
        *extra_args,
    ]
    t0 = time.perf_counter()
    env = dict(os.environ)
    if not WINDOWS and "CRUX_LIBCLANG" not in env:
        for cand in (
            "/usr/lib/llvm-23/lib/libclang-23.so.23",
            "/usr/lib/x86_64-linux-gnu/libclang-23.so.23",
            "/usr/lib/llvm-23/lib/libclang-23.so.1",
        ):
            if Path(cand).is_file():
                env["CRUX_LIBCLANG"] = cand
                break
    res = subprocess.run(cmd, capture_output=True, text=True, timeout=600, env=env)
    ms = int((time.perf_counter() - t0) * 1000)
    if res.returncode != 0:
        raise SystemExit(
            f"bind-c failed for {module} ({target}) in {ms} ms (rc={res.returncode}):\n"
            f"{res.stdout}\n{res.stderr}"
        )
    print(f"[bind-c] {module} ({target}) ok in {ms} ms -> {out_cx.name} ({out_cx.stat().st_size} B)")
    return res.stderr


def gen_d3d12(crux: Path, work: Path, out_cx: Path) -> None:
    bound_roots, sys_roots = windows_sdk_roots()
    com_root = work / "d3d12_inc"
    com_root.mkdir(parents=True, exist_ok=True)
    for hdr in D3D12_BOUND_HEADERS:
        src = next((r / hdr for r in bound_roots if (r / hdr).is_file()), None)
        if src is None:
            raise SystemExit(f"Windows SDK header not found: {hdr}")
        shutil.copyfile(src, com_root / hdr)
    umbrella = work / "d3d12_umbrella.h"
    umbrella.write_text(D3D12_UMBRELLA, encoding="utf-8")
    args = [
        "--com",
        "--define",
        "UNICODE",
        "--include",
        str(com_root),
        "--system-include",
        str(clang_builtin_include()),
        "--overlay",
        str(COM_OVERLAY),
    ]
    for root in bound_roots + sys_roots:
        args += ["--system-include", str(root)]
    stderr = run_bind_c(crux, umbrella, "d3d12", "windows-x64", out_cx, args)
    # Report any unused overlay warnings cleanly so we never carry stale overlay rows.
    for line in stderr.splitlines():
        if "overlay" in line.lower() or "addref" in line.lower() or "address" in line.lower():
            print(f"[bind-c note] {line}")


def gen_vulkan_win32(crux: Path, work: Path, out_cx: Path) -> None:
    vk_inc = VULKAN_SDK_ROOT_WIN / "Include"
    vk_xml = VULKAN_SDK_ROOT_WIN / "share" / "vulkan" / "registry" / "vk.xml"
    if not (vk_inc / "vulkan" / "vulkan.h").is_file():
        raise SystemExit(f"Vulkan SDK header missing: {vk_inc / 'vulkan' / 'vulkan.h'}")
    if not vk_xml.is_file():
        raise SystemExit(f"Vulkan registry missing: {vk_xml}")
    overlay = work / "vk-overlay.toml"
    generate_vk_overlay(vk_xml, overlay)

    bound_roots, sys_roots = windows_sdk_roots()
    umbrella = work / "vk_win32_umbrella.h"
    umbrella.write_text(VK_WIN32_UMBRELLA, encoding="utf-8")
    args = [
        "--include",
        str(vk_inc),
        "--system-include",
        str(clang_builtin_include()),
        "--overlay",
        str(overlay),
    ]
    for root in bound_roots + sys_roots:
        args += ["--system-include", str(root)]
    run_bind_c(crux, umbrella, "win32", "windows-x64", out_cx, args)


def gen_vulkan_linux(crux: Path, work: Path, out_cx: Path) -> None:
    vk_inc_src = VULKAN_SDK_ROOT_LINUX / "Include"
    vk_xml = VULKAN_SDK_ROOT_LINUX / "share" / "vulkan" / "registry" / "vk.xml"
    if not (vk_inc_src / "vulkan" / "vulkan.h").is_file():
        raise SystemExit(f"Vulkan SDK header missing (Linux): {vk_inc_src / 'vulkan' / 'vulkan.h'}")
    if not vk_xml.is_file():
        raise SystemExit(f"Vulkan registry missing (Linux): {vk_xml}")
    # Stage Vulkan headers on native Linux fs (avoids 50x WSL DrvFS stat latency under libclang).
    vk_inc = work / "vk_inc"
    if vk_inc.exists():
        shutil.rmtree(vk_inc)
    shutil.copytree(vk_inc_src, vk_inc)
    overlay = work / "vk-overlay-linux.toml"
    generate_vk_overlay(vk_xml, overlay)

    umbrella = work / "vk_linux_umbrella.h"
    umbrella.write_text(VK_LINUX_UMBRELLA, encoding="utf-8")
    args = [
        "--include",
        str(vk_inc),
        "--system-include",
        str(clang_builtin_include()),
        "--system-include",
        "/usr/include/x86_64-linux-gnu",
        "--system-include",
        "/usr/include",
        "--overlay",
        str(overlay),
    ]
    run_bind_c(crux, umbrella, "linux", "linux-x64", out_cx, args)


def check_d3d12_safety_invariants(d3d12_cx: Path) -> None:
    text = d3d12_cx.read_text(encoding="utf-8")
    # Sealed COM interfaces
    for iface in (
        "ID3D12Device",
        "ID3D12CommandQueue",
        "ID3D12CommandAllocator",
        "ID3D12GraphicsCommandList",
        "ID3D12Fence",
        "ID3D12Resource",
        "ID3D12DescriptorHeap",
        "ID3D12RootSignature",
        "ID3D12PipelineState",
        "ID3D12Debug",
        "ID3D12InfoQueue",
        "IDXGIFactory4",
        "IDXGIAdapter1",
        "IDXGISwapChain3",
    ):
        needle = f"pub struct {iface} impl unsafe com::Interface {{"
        if needle not in text:
            raise SystemExit(f"D3D12 invariant failed: missing sealed COM struct for {iface}")

    # D-C363: no D3D12 command list / command queue method borrows an ID3D12* interface in safe code.
    bad_cmd = [
        line
        for line in text.splitlines()
        if re.match(r"pub fn ID3D12(GraphicsCommandList\d*|CommandQueue)\.", line)
        and re.search(r", \w+: \(?&ID3D12", line)
    ]
    if bad_cmd:
        raise SystemExit(f"D-C363 violated: safe D3D12 command-list/queue borrow:\n" + "\n".join(bad_cmd[:10]))

    # D-C360: no safe wrapper takes an address-like D3D12 descriptor handle or GPU virtual address.
    addr_re = re.compile(r", \w+: [^,):]*(DESCRIPTOR_HANDLE|GPU_VIRTUAL_ADDRESS)")
    bad_addr = [
        line for line in text.splitlines() if line.startswith("pub fn ") and addr_re.search(line)
    ]
    if bad_addr:
        raise SystemExit(f"D-C360 violated: safe wrapper takes address-like param:\n" + "\n".join(bad_addr[:10]))

    safe_n = sum(1 for l in text.splitlines() if l.startswith("pub fn ") and "(self: &" in l)
    unsafe_n = sum(1 for l in text.splitlines() if l.startswith("pub unsafe fn ") and "(self: &" in l)
    print(f"[safety] d3d12 COM invariants ok (safe wrappers={safe_n}, unsafe wrappers={unsafe_n})")


def verify_layout_parity(cruxc: Path, cx_path: Path, module: str, target: str, work: Path) -> int:
    manifest_path = cx_path.with_suffix(".bind-c.toml")
    if not manifest_path.is_file():
        raise SystemExit(f"missing bind-c manifest: {manifest_path}")
    app = work / f"layout-{module}-{target}"
    shutil.rmtree(app, ignore_errors=True)
    app.mkdir(parents=True)
    shutil.copyfile(cx_path, app / f"{module}.cx")
    (app / "main.cx").write_text(
        f"module layout_check;\nimport {module};\nfn main(): i32 {{ return 0; }}\n",
        encoding="utf-8",
    )
    layout_json = work / f"{module}-{target}.layout.json"
    t0 = time.perf_counter()
    res = subprocess.run(
        [
            str(cruxc),
            "check",
            str(app / "main.cx"),
            "--target",
            target,
            "--emit-layout",
            str(layout_json),
            "--error-limit",
            "0",
        ],
        capture_output=True,
        text=True,
        timeout=600,
    )
    ms = int((time.perf_counter() - t0) * 1000)
    if res.returncode != 0:
        raise SystemExit(
            f"cruxc layout check failed for {module} ({target}) in {ms} ms:\n{res.stdout}\n{res.stderr}"
        )

    crux_records = {
        r["name"].split(".", 1)[1]: r
        for r in json.loads(layout_json.read_text(encoding="utf-8"))["records"]
        if r["name"].startswith(module + ".")
    }
    manifest = tomllib.loads(manifest_path.read_text(encoding="utf-8"))
    records = [i for i in manifest.get("item", []) if i["kind"] in ("struct", "union")]
    diffs = []
    for item in records:
        mine = crux_records.get(item["name"])
        if mine is None:
            diffs.append(f"{item['name']}: missing in cruxc layout output")
            continue
        if (mine["size"], mine["align"]) != (item["size"], item["align"]):
            diffs.append(
                f"{item['name']}: size/align {mine['size']}/{mine['align']} != clang {item['size']}/{item['align']}"
            )
        offsets = {f["name"]: f["offset"] for f in mine["fields"]}
        for field in item.get("fields", []):
            if "bits" in field:
                continue
            if offsets.get(field["name"]) != field["offset_bits"] // 8:
                diffs.append(
                    f"{item['name']}.{field['name']}: offset {offsets.get(field['name'])} != clang {field['offset_bits'] // 8}"
                )
    if diffs:
        raise SystemExit(
            f"layout parity FAILED for {module} ({target}): {len(diffs)} diffs:\n" + "\n".join(diffs[:40])
        )
    print(f"[layout] {module} ({target}) ok: {len(records)} records match clang 100% ({ms} ms)")
    return len(records)


def collect_lock_entries() -> dict:
    files = {}
    tracked = [
        BINDINGS / "com-overlay.toml",
        BINDINGS / "d3d12" / "src" / "d3d12.cx",
        BINDINGS / "d3d12" / "src" / "d3d12.bind-c.toml",
        BINDINGS / "vulkan" / "src" / "win32.cx",
        BINDINGS / "vulkan" / "src" / "win32.bind-c.toml",
        BINDINGS / "vulkan" / "src" / "linux.cx",
        BINDINGS / "vulkan" / "src" / "linux.bind-c.toml",
    ]
    for p in tracked:
        if p.is_file():
            rel = p.relative_to(REPO).as_posix()
            files[rel] = {"sha256": sha256_file(p), "bytes": p.stat().st_size}
    return {
        "schema": 1,
        "windows_sdk_version": WIN_SDK_VERSION,
        "vulkan_sdk_version": "1.4.341.1",
        "files": files,
    }


def verify_lock_hashes(target_filter: str | None) -> None:
    if not LOCK_FILE.is_file():
        raise SystemExit(f"missing lock file: {LOCK_FILE}")
    lock = json.loads(LOCK_FILE.read_text(encoding="utf-8"))
    for rel, meta in lock.get("files", {}).items():
        if target_filter == "linux" and ("d3d12" in rel or "win32" in rel):
            continue
        p = REPO / rel
        if not p.is_file():
            raise SystemExit(f"lock entry missing on disk: {rel}")
        got_size = p.stat().st_size
        got_hash = sha256_file(p)
        if got_size != meta["bytes"] or got_hash != meta["sha256"]:
            raise SystemExit(
                f"lock mismatch for {rel}: got ({got_size}, {got_hash}), expected ({meta['bytes']}, {meta['sha256']})"
            )
    print(f"[lock] {LOCK_FILE.name} hashes verified")


def main() -> int:
    ap = argparse.ArgumentParser()
    mode = ap.add_mutually_exclusive_group(required=True)
    mode.add_argument("--generate", action="store_true")
    mode.add_argument("--check", action="store_true")
    mode.add_argument("--verify-layout", action="store_true")
    ap.add_argument("--crux", default=None)
    ap.add_argument("--cruxc", default=None)
    ap.add_argument("--work-dir", default=None)
    args = ap.parse_args()

    crux, cruxc = resolve_tools(args.crux, args.cruxc)
    if args.work_dir:
        work = Path(args.work_dir)
        shutil.rmtree(work, ignore_errors=True)
        work.mkdir(parents=True, exist_ok=True)
        cleanup = False
    else:
        base = Path("C:/repos/tmp/rhift") if WINDOWS else Path.home() / "tmp" / "rhift"
        work = base / "bind-stage"
        shutil.rmtree(work, ignore_errors=True)
        work.mkdir(parents=True, exist_ok=True)
        cleanup = True

    try:
        d3d12_cx = BINDINGS / "d3d12" / "src" / "d3d12.cx"
        vk_win_cx = BINDINGS / "vulkan" / "src" / "win32.cx"
        vk_lin_cx = BINDINGS / "vulkan" / "src" / "linux.cx"

        if args.generate:
            if WINDOWS:
                gen_d3d12(crux, work, d3d12_cx)
                check_d3d12_safety_invariants(d3d12_cx)
                verify_layout_parity(cruxc, d3d12_cx, "d3d12", "windows-x64", work)
                gen_vulkan_win32(crux, work, vk_win_cx)
                verify_layout_parity(cruxc, vk_win_cx, "win32", "windows-x64", work)
            else:
                gen_vulkan_linux(crux, work, vk_lin_cx)
                verify_layout_parity(cruxc, vk_lin_cx, "linux", "linux-x64", work)
            lock = collect_lock_entries()
            LOCK_FILE.write_text(json.dumps(lock, indent=2, sort_keys=True) + "\n", encoding="utf-8")
            print(f"[lock] wrote {LOCK_FILE}")
            return 0

        if args.verify_layout:
            verify_lock_hashes("windows" if WINDOWS else "linux")
            if WINDOWS:
                check_d3d12_safety_invariants(d3d12_cx)
                verify_layout_parity(cruxc, d3d12_cx, "d3d12", "windows-x64", work)
                verify_layout_parity(cruxc, vk_win_cx, "win32", "windows-x64", work)
            else:
                verify_layout_parity(cruxc, vk_lin_cx, "linux", "linux-x64", work)
            return 0

        if args.check:
            verify_lock_hashes("windows" if WINDOWS else "linux")
            regen = work / "regen"
            if WINDOWS:
                r_d3d = regen / "d3d12.cx"
                r_vk = regen / "win32.cx"
                gen_d3d12(crux, work, r_d3d)
                gen_vulkan_win32(crux, work, r_vk)
                for label, checked_in, fresh in (
                    ("d3d12.cx", d3d12_cx, r_d3d),
                    ("d3d12.bind-c.toml", d3d12_cx.with_suffix(".bind-c.toml"), r_d3d.with_suffix(".bind-c.toml")),
                    ("win32.cx", vk_win_cx, r_vk),
                    ("win32.bind-c.toml", vk_win_cx.with_suffix(".bind-c.toml"), r_vk.with_suffix(".bind-c.toml")),
                ):
                    if checked_in.read_bytes() != fresh.read_bytes():
                        raise SystemExit(f"regen NOT byte-identical for {label}")
                    print(f"[regen] {label} byte-identical")
                check_d3d12_safety_invariants(d3d12_cx)
                verify_layout_parity(cruxc, d3d12_cx, "d3d12", "windows-x64", work)
                verify_layout_parity(cruxc, vk_win_cx, "win32", "windows-x64", work)
            else:
                r_vk = regen / "linux.cx"
                gen_vulkan_linux(crux, work, r_vk)
                for label, checked_in, fresh in (
                    ("linux.cx", vk_lin_cx, r_vk),
                    ("linux.bind-c.toml", vk_lin_cx.with_suffix(".bind-c.toml"), r_vk.with_suffix(".bind-c.toml")),
                ):
                    if checked_in.read_bytes() != fresh.read_bytes():
                        raise SystemExit(f"regen NOT byte-identical for {label}")
                    print(f"[regen] {label} byte-identical")
                verify_layout_parity(cruxc, vk_lin_cx, "linux", "linux-x64", work)
            return 0
    finally:
        if cleanup:
            shutil.rmtree(work, ignore_errors=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
