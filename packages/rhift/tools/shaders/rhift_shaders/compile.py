"""Manifest compile: Slang -> DXIL + SPIR-V, fix-ups, spirv-val, lock, `--check` (RQ-13 S2).

Chain per entry x target: verify pinned tools (S1, every run) -> slangc (argv only, env = SystemRoot + PATH
(tool dir; System32), empty temp cwd, stdin closed, timeout, `-warnings-as-errors all`, any diagnostic = red,
mapped to manifest-relative `file:line:col`) -> capped blob read + reflection JSON (4 MiB cap) fitted to the
entry's declared layout (S3, reflect.py) -> SPIR-V fix-ups + version check + spirv-val
(same isolation) / DXIL container check -> depfile inputs (must lie inside the manifest dir) -> lock.
Everything is built in memory from a temp dir; nothing lands beside the manifest unless `write` is called.
The lock holds no absolute paths, so the same tree builds byte-identical outputs + lock wherever it lives.
"""
from __future__ import annotations

import hashlib
import os
import re
import subprocess
import tempfile
from pathlib import Path

from . import ShaderError, ToolchainError
from . import fixups as fx
from . import gen_c, gen_c3
from . import hostgen
from . import lock as lock_mod
from . import manifest as mf
from . import reflect as rf
from . import toolchain as tc

MAX_SOURCE_BYTES = 1 << 20
MAX_DEPFILE_BYTES = 1 << 20
MAX_BLOB_BYTES = 16 << 20
MAX_TOOL_OUTPUT = 64 << 10
TOOL_TIMEOUT = 120
COMMON_FLAGS = ('-warnings-as-errors', 'all', '-fvk-use-entrypoint-name')
_DIAG_HEAD = re.compile(r'^(error|warning|note|internal error)(\[[A-Za-z0-9]+\])?: (.*)$')
_DIAG_LOC = re.compile(r'^\s*-->\s*(.+):(\d+):(\d+)\s*$')
_DIAG_GNU = re.compile(r'^(.+?)\((\d+)\): (error|warning|note|internal error)( \d+)?: (.*)$')


def sha256_bytes(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def read_capped(path: Path, limit: int, what: str) -> bytes:
    try:
        return tc.read_capped(path, limit)
    except OSError as error:
        raise ShaderError(f'{what}: {path.name}: {error}') from error
    except ToolchainError as error:
        raise ShaderError(f'{what}: {error}') from error


def tool_env(tool_dir: Path) -> dict:
    system_root = os.environ.get('SystemRoot', r'C:\Windows')
    return {'SystemRoot': system_root, 'PATH': f'{tool_dir};{Path(system_root) / "System32"}'}


def run_tool(exe: Path, args: list[str]) -> tuple[int, str]:
    """argv only, minimal env, empty temp cwd, stdin closed, output capped. Returns (rc, output)."""
    with tempfile.TemporaryDirectory(prefix='rhift-shaders-cwd-') as cwd:
        try:
            proc = subprocess.run([str(exe), *args], cwd=cwd, env=tool_env(exe.parent), stdin=subprocess.DEVNULL,
                                  capture_output=True, timeout=TOOL_TIMEOUT, shell=False)
        except subprocess.TimeoutExpired as error:
            raise ShaderError(f'{exe.name} timed out after {TOOL_TIMEOUT}s') from error
    output = (proc.stdout + proc.stderr)[:MAX_TOOL_OUTPUT].decode('utf-8', 'replace').strip()
    return proc.returncode, output


def _relative(raw: str, base: Path) -> str:
    try:
        return Path(raw).resolve().relative_to(base).as_posix()
    except (ValueError, OSError):
        return raw


def map_diagnostics(output: str, base: Path, temp: Path | None = None) -> str:
    """slangc diagnostics -> `rel/file.slang:line:col: error[E..]: message` lines (paths made manifest-relative),
    followed by the remaining raw text with absolute paths of the manifest dir / temp dir stripped."""
    mapped = []
    lines = output.splitlines()
    for index, line in enumerate(lines):
        head = _DIAG_HEAD.match(line.strip())
        if head and index + 1 < len(lines):
            loc = _DIAG_LOC.match(lines[index + 1])
            if loc:
                rel = _relative(loc.group(1), base)
                mapped.append(f'{rel}:{loc.group(2)}:{loc.group(3)}: {head.group(1)}{head.group(2) or ""}: '
                              f'{head.group(3)}')
                continue
        gnu = _DIAG_GNU.match(line.strip())
        if gnu:
            mapped.append(f'{_relative(gnu.group(1), base)}:{gnu.group(2)}: {gnu.group(3)}: {gnu.group(5)}')
    raw = output
    for prefix in (base, temp):
        if prefix is not None:
            for form in {str(prefix) + os.sep, str(prefix).replace('\\', '/') + '/'}:
                raw = raw.replace(form, '')
    return '\n'.join([*mapped, *(['--- slangc output ---', raw] if raw else [])])


def parse_depfile(data: bytes, base: Path, where: str) -> list[str]:
    """Make-style depfile -> sorted manifest-relative input paths. Inputs outside the manifest dir -> red."""
    text = data.decode('utf-8', 'replace')
    _, sep, deps = text.partition(': ')
    if not sep:
        raise ShaderError(f'{where}: depfile malformed')
    rels = set()
    for raw in re.split(r'(?<!\\) ', deps.replace('\\\r\n', ' ').replace('\\\n', ' ').strip()):
        if not raw.strip():
            continue
        path = Path(raw.strip().replace('\\ ', ' ').replace('\\:', ':').replace('\\\\', '\\')).resolve()
        try:
            rels.add(path.relative_to(base).as_posix())
        except ValueError:
            raise ShaderError(f'{where}: shader input {path.name} lies outside the manifest dir') from None
    return sorted(rels)


def check_dxil(blob: bytes, where: str) -> None:
    if len(blob) < 32 or blob[:4] != b'DXBC':
        raise ShaderError(f'{where}: not a DXBC container')
    if not any(blob[4:20]):
        raise ShaderError(f'{where}: DXIL container unsigned (zero hash); D3D12 would refuse it')


def target_defines(manifest: dict, target: str) -> dict:
    """Global defines, overridden by the target's, plus fix-up defines (which must not clash with either)."""
    defines = {**manifest['defines'], **manifest['targets'][target]['defines']}
    for key, value in fx.target_defines(manifest['fixups'], target).items():
        if key in defines:
            raise ShaderError(f'manifest: fix-up define {key} clashes with a manifest define')
        defines[key] = value
    return dict(sorted(defines.items()))


def flags(manifest: dict) -> list[str]:
    return [*COMMON_FLAGS, mf.MATRIX_LAYOUTS[manifest['matrix_layout']]]


def _compile_one(chain: tc.Toolchain, manifest: dict, base: Path, work: Path, entry: dict, target: str,
                 notes: dict, inputs: dict, models: dict, raw: dict) -> bytes:
    rel_out = mf.output_name(manifest, entry, target)
    where = f'{entry["source"]}:{entry["entry"]} [{target}]'
    source = tc.require_plain(base, base / entry['source'], ShaderError)
    if not source.is_file():
        raise ShaderError(f'{where}: source missing')
    read_capped(source, MAX_SOURCE_BYTES, where)
    stem = work / f'{entry["name"]}.{mf.EXT[target]}'
    blob_path, dep_path = stem, stem.with_name(stem.name + '.d')
    refl_path = stem.with_name(stem.name + '.refl.json')  # temp work dir only, never output_dir
    spec = manifest['targets'][target]
    args = [str(source), '-entry', entry['entry'], '-stage', entry['stage'], '-target', target,
            '-profile', spec['profile'], *flags(manifest)]
    args += [f'-D{key}={value}' for key, value in target_defines(manifest, target).items()]
    if target == 'dxil':
        args += ['-dxc-path', str(chain.dxc_dir)]  # a dir: slang loads dxcompiler.dll from it
    args += ['-o', str(blob_path), '-reflection-json', str(refl_path), '-depfile', str(dep_path)]
    rc, output = run_tool(chain.slangc, args)
    if rc != 0 or output:
        kind = f'slangc rc={rc}' if rc else 'slangc printed diagnostics'
        raise ShaderError(f'{where}: {kind}\n{map_diagnostics(output, base, work)}')
    blob = read_capped(blob_path, MAX_BLOB_BYTES, where)
    if not blob:
        raise ShaderError(f'{where}: empty blob')
    reflection = rf.parse_json(read_capped(refl_path, rf.MAX_REFLECTION_BYTES, where), where)
    raw.setdefault(entry['name'], {})[target] = reflection  # S4 host structs
    models.setdefault(entry['name'], {})[target] = rf.fit(
        reflection, target, entry['layout'], manifest['layouts'][entry['layout']],
        f'entry {entry["name"]} [{target}]')
    if target == 'spirv':
        if manifest['fixups']['index0_dual_source']:
            blob, note = fx.patch_index0(blob)
            if note:
                notes[rel_out] = note
        want = tuple(int(part) for part in spec['profile'].split('_')[1:])
        if fx.spirv_version(blob) != want:
            raise ShaderError(f'{where}: SPIR-V version {fx.spirv_version(blob)} != profile {want}')
        checked = work / f'{entry["name"]}.val.spv'
        checked.write_bytes(blob)
        rc, output = run_tool(chain.spirv_val, ['--target-env', spec['env'], str(checked)])
        if rc != 0:
            raise ShaderError(f'{where}: spirv-val ({spec["env"]}) failed rc={rc}\n'
                              f'{map_diagnostics(output, base, work)}')
    else:
        check_dxil(blob, where)
    for rel in parse_depfile(read_capped(dep_path, MAX_DEPFILE_BYTES, where), base, where):
        dep = tc.require_plain(base, base / rel, ShaderError)
        inputs[rel] = sha256_bytes(read_capped(dep, MAX_SOURCE_BYTES, where))
    return blob


def build(manifest_path: Path, root: Path | None = None, deps_path: Path | None = None) -> dict:
    """Compile every entry x target in memory. Returns {manifest-relative path: bytes}, the lock included.

    `root` holds .local/toolchain + dependencies.json (default: the Rhift repo); it is independent of the
    manifest dir, so a manifest anywhere builds with the repo's pinned tools."""
    manifest_path = Path(manifest_path).resolve()
    base = manifest_path.parent
    manifest = mf.load(manifest_path)
    manifest_bytes = read_capped(manifest_path, mf.MAX_MANIFEST_BYTES, 'manifest')
    chain = tc.verify_tools(root, deps_path)  # S1: exactly the pinned files, every run
    files: dict[str, bytes] = {}
    inputs: dict[str, str] = {}
    notes: dict[str, str] = {}
    models: dict[str, dict] = {}
    raw: dict[str, dict] = {}
    with tempfile.TemporaryDirectory(prefix='rhift-shaders-') as temp:
        work = Path(temp).resolve()
        for entry in manifest['entries']:
            for target in entry['targets']:
                files[mf.output_name(manifest, entry, target)] = _compile_one(
                    chain, manifest, base, work, entry, target, notes, inputs, models, raw)
    host = None
    if manifest['host_code']:  # S4: host structs / slots / blob table, hashed into the lock like any output
        host = hostgen.build(manifest, raw, models, {rel: sha256_bytes(data) for rel, data in files.items()})
        emitters = {'c': gen_c.emit, 'c3': gen_c3.emit}
        for group, rel in mf.host_outputs(manifest).items():
            files[rel] = emitters[group](host)
    lock = lock_mod.make(manifest, manifest_path.name, sha256_bytes(manifest_bytes), chain.lock_entry(),
                         flags(manifest), {t: target_defines(manifest, t) for t in manifest['targets']},
                         inputs, {rel: sha256_bytes(data) for rel, data in files.items()}, notes, models, host)
    files[manifest['lock']] = lock
    return files


def _output_files(base: Path, manifest: dict) -> list[str]:
    out = tc.require_plain(base, base / manifest['output_dir'], ShaderError)
    if not out.exists():
        return []
    if not out.is_dir():
        raise ShaderError(f'{manifest["output_dir"]}: not a directory')
    found = []
    for path in sorted(out.iterdir()):
        rel = f'{manifest["output_dir"]}/{path.name}'
        if tc.is_link(path) or not path.is_file():
            raise ShaderError(f'{rel}: not a plain file')
        found.append(rel)
    return found


def check(manifest_path: Path, root: Path | None = None, deps_path: Path | None = None) -> list[str]:
    """Rebuild out of tree and byte-compare with what sits beside the manifest. Returns problems ([] = green)."""
    manifest_path = Path(manifest_path).resolve()
    base = manifest_path.parent
    manifest = mf.load(manifest_path)
    files = build(manifest_path, root, deps_path)
    problems = []
    for rel, data in sorted(files.items()):
        path = tc.require_plain(base, base / rel, ShaderError)
        if not path.is_file():
            problems.append(f'{rel}: missing (a fresh build produces it)')
        elif read_capped(path, MAX_BLOB_BYTES, 'output') != data:
            problems.append(f'{rel}: differs from a fresh build')
    problems += [f'{rel}: not a build output' for rel in _output_files(base, manifest) if rel not in files]
    return problems


def write(manifest_path: Path, files: dict) -> None:
    """Write build outputs beside the manifest; drop stale blobs in output_dir; lock written last."""
    manifest_path = Path(manifest_path).resolve()
    base = manifest_path.parent
    manifest = mf.load(manifest_path)
    out = tc.require_plain(base, base / manifest['output_dir'], ShaderError)
    out.mkdir(parents=True, exist_ok=True)
    for rel in _output_files(base, manifest):
        if rel not in files and rel.rsplit('.', 1)[-1] in (*mf.EXT.values(), *mf.HOST_EXT):
            (base / rel).unlink()
    for rel, data in sorted(files.items(), key=lambda item: item[0] == manifest['lock']):
        path = tc.require_plain(base, base / rel, ShaderError)
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(data)
