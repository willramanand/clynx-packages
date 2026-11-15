# M0 Foundation: toolchain, feasibility, ABI core (design doc)

Status: draft 2026-11-15 (lead). Source: `docs/architecture/rhift-requirements.md` (E-RHI-REQ). Language = C3
(user 2026-11-15, RQ-OC2) on stdx (`C:/repos/stdx`, tag `0.2.0-pre.1`). stdx design input:
`stdx:docs/architecture/rhift-needs.md` (R1-R5).

## Problem
- Three facts unverified, whole roadmap rests on them:
  1. C3 static lib exports C symbols (`rhift_get_api`) a C11 program built with `cl` links + calls, no extra DLL (B5).
  2. C3 calls COM vtables directly (D3D12 device on WARP) without a C shim.
  3. C3 calls `vulkan-1` (instance, physical devices, device with 1.3 features).
- Ptah precedent: `ptah:tools/bindings/dwrite.py` selects COM slots from hash-pinned SDK headers → generated C3;
  Ptah `gpu-rhi.md` §2 rejected hand-declared vtables (silent ABI drift). → Rhift generates bindings, never hand-writes.
- ABI core shape (status, handles, size-first descs, function table) must exist before any backend code.

## Approach
### Toolchain + deps
- C3 0.8.5_1 pinned (`dependencies.json`: version, url, archive sha256, local exe sha256). `tools/c3c.ps1` resolves
  `$env:C3C`, else `C:/workspace/veyra-reset-inputs/c3/c3c.exe`; refuses if `c3c --version` ≠ pin.
  PATH `c3c` = 0.7.10 → never used.
- stdx pinned by commit (`e85c4ee5…`, tag `0.2.0-pre.1`). `tools/fetch-deps.ps1` → `git clone` into
  `.local/stdx`, checkout commit, verify `git rev-parse HEAD`. Build = `--libdir .local/stdx --lib stdx` (project.json `dependency-search-paths`).
- Only stdx `try_*` / fault-returning calls on ABI paths (stdx R4 not done → `fail::@abort` reachable otherwise).
- stdx `mem::lifetime` = process-global cell table → conflicts with "no global state besides the instance" (§ABI).
  Rule: Rhift core does not use `mem::lifetime` / `ArenaRef`; per-instance tables only. Revisit with stdx if needed.
- No edits to stdx or Ptah from this repo. stdx gap → record trigger in ROADMAP (stdx Wave 4R list).

### Step 0.1 feasibility slice (`probes/feasibility/`, throwaway-grade but committed as evidence)
- (a) `export_lib.c3`: `@export("rhift_get_api")` returning a table with one fn; static lib; `abi_link_test.c`
  built with `cl /std:c11 /W4 /WX` links it, calls it, exits 0. Record: required link libs, CRT model, DLL list
  (`dumpbin /dependents` → only system DLLs). Same for C3 `dynamic-lib` (optional DLL, §ABI).
- (b) `d3d12_warp.c3`: `CreateDXGIFactory2` → `EnumWarpAdapter` → `D3D12CreateDevice(FL11_0)` →
  `CreateCommandQueue` → `CreateFence` → signal + wait → Release all. Vtable slots via a minimal generator prototype
  (`tools/bindings/d3d12.py`, pattern of `ptah:tools/bindings/dwrite.py`, SDK header sha256 pinned) — not hand slots.
- (c) `vulkan_min.c3`: `vkCreateInstance` (1.3) → enumerate physical devices → pick → `vkCreateDevice` with
  dynamicRendering + synchronization2 + timelineSemaphore → timeline semaphore signal/wait → destroy. Declarations
  from a minimal `vk.xml` generator prototype (`$VULKAN_SDK/share/vulkan/registry/vk.xml`, sha256 pinned).
  Hardware ICD OK here; lavapipe not in SDK → CI software Vulkan = open item (0.1 records options).
- Pass = all three run green. Any fail → stop, report to user (C-shim question reopens, RQ-OC2).

### Step 0.2 repo build + gate
- `project.json` targets: `rhift` static-lib, `rhift-dll` dynamic-lib, `test`. `tools/check.ps1` = one gate:
  pin check → fetch-deps verify → build lib → C3 tests (safe + `--safe=no -O3`) → C ABI test (`cl`) → generator
  `--check` (bindings byte-identical). Gate steps time-bounded; output filtered to failures.

### Step 0.3 ABI core on None backend
- `include/rhift/rhift.h` hand-written C11 ground truth (pattern Ptah `engine-abi.md` D11) + C3 mirror; size/offset
  asserts both sides (C `_Static_assert`, C3 `$assert`), plus a generated cross-check test.
- `RhiftStatus` (int32): OK, INVALID_ARG, STALE_HANDLE, WRONG_DEVICE, WRONG_THREAD, OUT_OF_MEMORY, UNSUPPORTED,
  LOST, OUT_OF_DATE, NOT_READY, TIMEOUT, INTERNAL. Append-only.
- `rhift_get_api(uint32 version, const RhiftApiV1** out)` → table; every entry returns status; out-params only.
- Descs: `uint32 size` first; reserved bits / unknown size → UNSUPPORTED or INVALID_ARG; larger size accepted only if
  tail bytes zero (forward growth).
- Handles (stdx R1, home Rhift): one `uint64` per typed handle (`typedef struct { uint64_t v; } RhiftBuffer;` per
  type); layout index 24 / generation 24 / table id 16 (4R-OC1 default); 0 never valid; table id from a per-instance
  counter, exhausted → status. Backed by stdx SlotMap (`try_*`) or own fixed table; builder picks, records decision.
- Instance + device on backend NONE: create/close, adapter enum (one fake), buffer create/destroy (no memory), handle
  checks: stale / foreign-device / zero / wrong-type → status, never abort/UB, checks on in `--safe=no -O3`.
- Thread rule hook: command list records thread id (stdx `sync` thread identity) → WRONG_THREAD.
- Fault isolation: no `fail::@abort` reachable from ABI input — grep gate + test per check.

### Step 0.4 binding generators
- Grow 0.1 prototypes into `tools/bindings/{d3d12,dxgi,dcomp,vulkan}.py`: allowlist of interfaces/methods (D3D12) and
  commands/structs/enums (Vulkan, feature-scoped by version + extension list), pinned input hashes, generated
  `src/backend/*/generated/*.c3` committed, `--check` byte-identical, C layout test per generated struct
  (`cl` compiles SDK headers + offsetof vs C3 `$reflect`).

### Step 0.5 fuzz + test harness
- ABI fuzz target over every `rhift_` entry on NONE backend; random descs/handles/sizes; corpus `fuzz/corpus/`.
  Gate runs short count; merge runs 1e6 (§Security).

## File map
| Path | Step |
|---|---|
| `dependencies.json`, `tools/c3c.ps1`, `tools/fetch-deps.ps1` | 0.1-0.2 |
| `probes/feasibility/*` | 0.1 |
| `project.json`, `tools/check.ps1`, `src/rhift/{rhift.c3,rhift.def}`, `tests/unit/*.c3`, `tests/c/abi_link.c`, `tests/c3host/main.c3` | 0.2 |
| `include/rhift/rhift.h`, `src/rhift/{abi,status,handle,instance,device}.c3`, `src/backend/none/*.c3` | 0.3 |
| `tests/c/abi_test.c`, `tests/unit/*.c3` | 0.3 |
| `tools/bindings/*.py`, `src/backend/{d3d12,vulkan}/generated/*.c3`, `tests/c/layout_*.c` | 0.4 |
| `fuzz/*` | 0.5 |

## Verification
- 0.1: three probes exit 0; `dumpbin /dependents` output recorded in implementation notes.
- 0.2: `tools/check.ps1` green from clean clone; wrong C3 version → red; tampered stdx checkout → red.
- 0.3: tests per status path (stale, foreign, zero, wrong type, bad size, reserved bit, wrong thread) green in both
  build modes; C test calls through table; each guard shown red on a planted bug.
- 0.4: two generator runs byte-identical; flipped header hash → red; layout tests green.
- 0.5: 1e6 fuzz iterations clean; seeded crash input reproduces.

## Open calls (defaults taken)
- M0-OC1 COM/Vulkan from C3 directly via generated bindings [default] vs thin C shims (Ptah gpu-rhi A). Decided by 0.1.
- M0-OC2 `rhift.h` hand-written + layout cross-check [default] vs generated from C3.
- M0-OC3 Handle64 layout 24/24/16 [default] vs range-partitioned 40/24 (stdx 4R-OC1).
- M0-OC4 Software Vulkan in CI: decided (user 2026-11-15) = Mesa lavapipe (Linux distro Mesa; Windows prebuilt Mesa
  pinned + hashed). SwiftShader rejected (1.3 coverage doubt), Dozen rejected (Vulkan on D3D12 muddles parity suite).
  Verify lavapipe 1.3 conformance + Windows build source in a research step before 2.1.
- M0-OC5 dbghelp.dll (C3 stdlib backtrace): decided (user 2026-11-15) = drop via c3c option if one exists, else
  delay-load as permanent answer (ABI paths never panic → never loaded). Hosts add `/DELAYLOAD:dbghelp.dll
  delayimp.lib` (documented). Ptah = C3 → already links stdlib → ~0 marginal. Real check = B5 measure at 1.14.
- M0-OC6 Static re-export of `rhift_get_api`: decided (user 2026-11-15) = fix. Static lib exports nothing; DLL target
  exports via `.def` / `--windef`. Needs C3 C-name-without-export attribute; fallback = strip `/EXPORT` from lib
  `.drectve` post-build (keep `/INCLUDE:__divti3`), gate-checked. Must land before ABI freeze.

## Implementation notes
### 0.1 feasibility (`pwsh -NoProfile -File probes/feasibility/run.ps1` → 5/5 PASS, RTX 5090 + WARP)
- M0-OC1 → default holds (generated bindings, no C shim). Output `probes/feasibility/generated/` (0.4: `src/backend/`).
- (a) `static-lib` + `@export("rhift_get_api")` → `cl /std:c11 /W4 /WX` links + calls table. Link: `<lib>.lib dbghelp.lib`
  (C3 stdlib backtrace refs `Sym*`; `-Oz` / `--show-backtrace=no` keep it: scratch-only). No `/DEFAULTLIB` → host CRT.
- DLLs (dumpbin, asserted): `/MT` → KERNEL32 + dbghelp; `/MT /DELAYLOAD:dbghelp.dll delayimp.lib` → KERNEL32 only;
  `/MD` (printed, not asserted) → + VCRUNTIME140 + api-ms-win-crt-*. `dynamic-lib --wincrt=static`: exports only `rhift_get_api`, deps
  KERNEL32 + dbghelp, works. `--panicfn` / `--use-stdlib=no` (drop dbghelp) untried → 0.2.
- Quirks: lib embeds `/EXPORT:rhift_get_api` → static host exe re-exports it (+ .lib/.exp); lib carries C3 stdlib +
  compiler_rt (`/INCLUDE:__divti3`…), C3 host + own stdlib still links (scratch test). `static-lib`/`dynamic-lib` with
  absolute `-o` fails (`Failed to create directory .\headers\windows-x64\<abs>`, even `--no-headers`) → relative `-o`
  from output dir. 0.8.5 syntax: `T::size`, `$reflect(T.f).offset` (no `.sizeof` / `$offsetof`).
- (b) `tools/bindings/d3d12.py`: slots from C `<I>Vtbl` blocks, one per `DECLSPEC_XFGVIRT` (struct-return
  `#if !defined(_WIN32)`/`#else` twins → `#else`); IIDs (`MIDL_INTERFACE`), signatures, enums, struct generated.
  `d3d12_check.c` (cl vs SDK) asserts slots/layout/enums + IIDs; planted slot → C2338. DXGI headers in `shared/`.
  Not yet checked by cl: generated fn signatures (COM aliases, Vulkan externs) → 0.4.
- (c) `tools/bindings/vulkan.py`: vulkansc variants dropped; ext enum = 1e9+(ext-1)·1000+offset; 18 structs
  (transitive, complete), 17 enums, 14 commands; `vulkan_check.c` vs `vulkan.h`; planted offset → C2338. Probe links
  SDK `vulkan-1.lib` → load-time dep on `vulkan-1.dll`; real backend loads it dynamically (D3D12-only hosts start).
- M0-OC4: no software ICD here (NVIDIA only). Options (pinned + hashed; 1.3 coverage of each unverified): Mesa
  lavapipe Windows build, SwiftShader, Mesa Dozen on D3D12/WARP.

### 0.2 repo build + gate (`pwsh -NoProfile -File tools/check.ps1` → 9/9 GREEN, ~10 s warm)
- Gate steps (time-bounded, one line each): c3c pin → `fetch-deps -Verify` → generators `--check` → build `rhift` +
  `rhift-dll` → C3 tests safe + `--safe=no -O3` → C11 host `/MT` + DLL host → C3 host → feasibility `run.ps1`.
  Clean clone: `tools/fetch-deps.ps1` first. Timings: build 1.5 s, tests 0.8 / 1.8 s, probes 3.9 s, rest < 0.5 s.
- Red proofs: `$env:C3C` = 0.7.10 → pin refuse; stdx edit / untracked `.c3` / other commit / same-mtime edit → verify
  red (re-hashes `stdx.c3l` blobs); planted failing test → both test steps red; 1 s step limit → child tree killed.
- M0-OC5: no c3c option drops dbghelp. Root = stdlib `std::os::win32::init_exception_handler` (`@init`, unconditional)
  → `exception_handler` → `print_backtrace` → `Sym*`. `--panic-msg=no`, `--show-backtrace=no`, `-Oz`, `--panicfn` keep
  it; `--use-stdlib=no` drops it but stdx imports `std` → not viable. → delay-load. Static host link line:
  `rhift.lib dbghelp.lib delayimp.lib /DELAYLOAD:dbghelp.dll` (gate: KERNEL32 only, dbghelp delay). DLL target carries
  it in `link-args`. Same `@init` sets a process-wide `SetUnhandledExceptionFilter` + hooks `builtin::panic` in hosts.
- M0-OC6 fixed: `windef` (`src/rhift/rhift.def`) on both targets → c3c stops `dllexport` on `@export`; static lib keeps
  the symbol, no `/EXPORT` (post-build strip not needed). Gate: lib `/directives` no `/EXPORT`, static host exports
  none, DLL exports exactly `rhift_get_api`. Without windef → red (proved). `@cname` alone → stripped (strip-unused).
- c3c quirks: DLL `/IMPLIB` lands in cwd → overridden in `link-args`; unknown project keys only warn → gate fails on them.
