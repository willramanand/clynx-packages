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
- Superseded by M0-OC8 (0.2b probe passed): no C3 stdlib, no stdx in Rhift core; stdx pin + fetch-deps removed.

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

### Step 0.2b no-stdlib probe + platform interface (user 2026-11-15, M0-OC8)
- Why: every 0.1/0.2 problem came from the C3 stdlib, not the language: load-time dbghelp, process-wide exception
  filter + panic hook with no off switch (OC5, OC7), two stdlib copies when Ptah links Rhift statically.
  User call: drop C3 stdlib + stdx from Rhift core; own minimal runtime behind platform interfaces.
- Rule: `src/**` never imports `std::` or `stdx::`; lib + DLL built with `--use-stdlib=no`. Gate greps imports and
  dumpbin-checks the result (load-time imports = KERNEL32 only for D3D12 path; no dbghelp; no exception filter
  installed — host test reads `SetUnhandledExceptionFilter` previous value before/after load).
- Tests may use std (test binaries only), compiling the same `src/**`; if c3c can't mix (no-stdlib sources in a
  stdlib test build), own tiny test harness → probe decides.
- Platform interface (PAL) = `rhift::pal` module set; all OS-specific code lives only under `src/pal/<os>/`.
  Core + backends call `pal::` only, never Win32/POSIX directly (D3D12/DXGI/DComp backend is Windows-only by
  nature: it may call Win32 for HWND/handles, but OS services — memory, locks, time, events, libs — still via PAL).
  - Selection at compile time (`$if env::WIN32` / `env::POSIX` module per target), static calls, no fn-pointer
    dispatch on hot paths (Principle 7). Contract = one interface file `src/pal/pal.c3` declaring every function +
    types (opaque, size-asserted); each OS module implements all of it; conformance test per OS.
  - Surface (minimal, grow on demand): memory (host allocator callbacks from instance desc → default = OS heap
    `HeapAlloc` / `malloc`; aligned alloc; page reserve/commit only if needed), atomics (C3 builtins; wrapped so
    ordering is explicit), mutex (SRWLOCK / pthread_mutex), thread id, monotonic time (QPC / clock_gettime ns),
    wait objects (Win32 event / eventfd-or-futex) for fence waits + waitable swapchain handle export, dynamic library
    load (`vulkan-1.dll` / `libvulkan.so.1` / MoltenVK), debug output + bounded diag log sink, panic/trap
    (`--panicfn` → own handler: log + `__debugbreak`/trap, never touches process handlers), memcpy/memset intrinsics.
  - Runtime host hooks (ABI-level interfaces, not PAL): allocator callbacks + diag log callback in instance desc.
  - POSIX module: compiled-only on Windows (cross-target compile check) until a Linux CI exists.
- Probe pass (all must hold, else fallback = plain C11 behind same `rhift.h`; report to user):
  1. Language features without stdlib: faults/optionals, `defer`, slices, generics, contracts (safe build), `$reflect`
     asserts, own panic fn; `--safe=no -O3` + safe both build.
  2. PAL Win32: mutex, atomics, thread id, QPC, event wait, LoadLibrary, aligned alloc — tested.
  3. dbghelp gone, no exception filter / panic hook installed (host test), DLL + static.
  4. Links into C host (`/MT`, no extra libs) and into a C3 host with its own stdlib, no duplicate symbols.
  5. 0.1 D3D12 + Vulkan probes rebuilt no-stdlib (via PAL for LoadLibrary/events) still pass.
  6. POSIX PAL module compiles for linux-x64 target.
- On pass: remove stdx from `dependencies.json`, `fetch-deps.ps1`, gate (keep the hardened fetch code for later
  git deps if any, else delete); CLAUDE.md + ROADMAP updated. stdx R1/R2/R5 equivalents built in Rhift (`src/core/`).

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
  counter, exhausted → status. Backed by own fixed per-instance table (no stdx, M0-OC8).
- Instance + device on backend NONE: create/close, adapter enum (one fake), buffer create/destroy (no memory), handle
  checks: stale / foreign-device / zero / wrong-type → status, never abort/UB, checks on in `--safe=no -O3`.
- Thread rule hook: command list records thread id (`pal::thread_id`) → WRONG_THREAD.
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
| `dependencies.json`, `tools/c3c.ps1` (`tools/fetch-deps.ps1` removed in 0.2b) | 0.1-0.2 |
| `probes/feasibility/*` | 0.1 |
| `project.json`, `tools/check.ps1`, `src/rhift/{rhift.c3,rhift.def}`, `tests/unit/*.c3`, `tests/c/abi_link.c`, `tests/c3host/main.c3` | 0.2 |
| `src/pal/{pal,panic}.c3`, `src/pal/{win32,posix}/os.c3`, `src/pal/win32/kernel32.c3` (gen), `src/core/text.c3`, `tools/bindings/win32.py`, `tests/c/{kernel32_check,filter_check}.c`, `tests/nostd/*`, `tests/nostd_panic/*` | 0.2b |
| `include/rhift.h`, `src/rhift/{abi,status,instance,device}.c3`, `src/core/handle.c3`, `src/backend/none/none.c3` | 0.3 |
| `tests/c/abi_test.c` (replaces 0.2 `abi_link.c`), `tests/unit/*.c3` | 0.3 |
| `tools/bindings/{gen_common,d3d12,vulkan,abi}.py`, `src/backend/{d3d12,vulkan}/gen/*.c3`, `src/rhift/abi_layout.c3`, `tests/c/layout_{d3d12,vulkan,abi}.c`, `tests/c/layout_dcomp.cpp` | 0.4 |
| `tools/check-linux.sh`, `tools/fetch-c3-linux.py`, `tools/lib/wsl.ps1`, `tools/bindings/posix.py`, `tests/c/{posix_check,posix_event_test}.c` | 0.2c |
| `fuzz/*` | 0.5 |

## Verification
- 0.1: three probes exit 0; `dumpbin /dependents` output recorded in implementation notes.
- 0.2: `tools/check.ps1` green from clean clone; wrong C3 version → red; tampered stdx checkout → red.
- 0.2b: gate green; planted std import / extern / OS-module import / OS module outside `pal/<os>/` / POSIX error /
  unused POSIX extern / harness fail / lib_open bound off-by-one / panic hook / ungenerated extern → red;
  0.2 artifacts (stdlib) → filter + dbghelp + UNDEF checks red.
- 0.2c: Linux suite green in WSL; dropped EINTR retry / dropped fd < 0 guard / wrong constant / wrong prototype → red.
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
  Local: WSL Ubuntu 24.04 has Mesa 25.2.8 lavapipe (`lvp_icd.json`, user 2026-11-15) → Linux lavapipe runs now
  (step 0.2c); Windows lavapipe build only needed if Windows-native software Vulkan is wanted.
- M0-OC5 [moot after 0.2b: no stdlib → no dbghelp] dbghelp.dll (C3 stdlib backtrace): decided (user 2026-11-15) = drop via c3c option if one exists, else
  delay-load as permanent answer (ABI paths never panic → never loaded). Hosts add `/DELAYLOAD:dbghelp.dll
  delayimp.lib` (documented). Ptah = C3 → already links stdlib → ~0 marginal. Real check = B5 measure at 1.14.
- M0-OC6 Static re-export of `rhift_get_api`: decided (user 2026-11-15) = fix. Static lib exports nothing; DLL target
  exports via `.def` / `--windef`. Needs C3 C-name-without-export attribute; fallback = strip `/EXPORT` from lib
  `.drectve` post-build (keep `/INCLUDE:__divti3`), gate-checked. Must land before ABI freeze.
- M0-OC7 [moot after 0.2b: no stdlib → no filter installed, nothing to restore] C3 stdlib process-wide exception filter + panic hook (installed at static init / DLL load, no off switch):
  decided (user 2026-11-15) = opt-in instance desc flag (e.g. `RHIFT_INSTANCE_RESTORE_CRASH_HANDLER`), default off.
  Set → instance create compare-and-restores previous filter (only if C3's is still active) + resets `builtin::panic`.
  Default off: no hidden process change; Ptah shares one C3 stdlib copy → restoring would drop Ptah's own handler.
  Vortex sets it. Lands in 0.3.
- M0-OC8 Drop C3 stdlib + stdx from core (user 2026-11-15) → own runtime behind PAL (§Step 0.2b). If 0.2b probe
  passes, OC5 (dbghelp) and OC7 (crash handler flag) become moot (nothing to delay-load or restore); else plain C11.
  User preference (2026-11-15): C3 long term. C11 only on a hard probe fail with no workaround, not on friction.
  Tripwires to revisit later (any → re-ask user): compiler bug blocks a step with no workaround; hot-path
  microbench misses ≤ 5% due to language; C3 version churn breaks consumers through the pin.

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
- Steps (time-bounded): c3c pin → `fetch-deps -Verify` → generators `--check` → clean build lib + dll (1.8 s) → C3
  tests safe + `--safe=no -O3` (0.8 / 1.9 s) → C11 `/MT` + DLL hosts → C3 host (`-z` full path) → `run.ps1` (3.8 s).
- Red proofs: c3c 0.7.10; stdx edit / untracked `.c3` / other commit / same-mtime edit; `.local/stdx` non-checkout /
  gitfile / linked worktree / exported `GIT_DIR`; `-` repo; sha+`\n`; failing test; step limit; pipe-holding grandchild;
  no windef + moved output (paths from `project.json`, dirs wiped, mtime >= start); no `/IMPLIB`; stale lib.
- M0-OC5: no c3c option drops dbghelp. Root = stdlib `win32::init_exception_handler` (`@init`, unconditional) →
  `print_backtrace` → `Sym*`; `--panic-msg=no` / `--show-backtrace=no` / `-Oz` / `--panicfn` keep it; `--use-stdlib=no`
  drops it but stdx needs `std`. → delay-load: static host adds `dbghelp.lib delayimp.lib /DELAYLOAD:dbghelp.dll`
  (gate: KERNEL32 only); DLL carries it in `link-args`.
- Same `@init` sets process-wide `SetUnhandledExceptionFilter` (chains to prior = CRT's) + hooks `builtin::panic`; no
  option. Scratch-proved: compare-and-restore at instance create (public `win32::previous_filter` / `previous_panic`,
  only if `&win32::exception_handler` still active) → 0.3.
- M0-OC6 fixed: `windef` (`src/rhift/rhift.def`) both targets → no `dllexport`; static lib keeps symbol, no `/EXPORT`.
  Gate: lib no `/EXPORT` (+ `/INCLUDE:` control), static host exports none, DLL exactly `rhift_get_api`; no windef → red.
- c3c quirks: DLL `/IMPLIB` lands in cwd → overridden in `link-args`; unknown project keys only warn → gate fails.

### 0.2b no-stdlib probe + PAL (`tools/check.ps1` → 13/13 GREEN, ~12 s warm) → C3 stays, OC5 + OC7 moot
- Build: project.json `use-stdlib: false` + `panicfn: rhift::pal::panic::panic_fn`; test target overrides both. Exes:
  `no-entry` + `@export("main")`. Gone: `CInt`/`String`/`ZString`/`isz`/`@catch`/`env::`/`.max`; no compiler_rt.
- 1 `tests/nostd/checks.c3`: faults/`??`/rethrow, defer + `defer (catch)`, slices, generics, contracts, `$reflect` →
  55 checks, 0 failed, safe + `--safe=no -O3`. Own panic (contract, bounds) → "rhift panic: … (file:line in fn)" →
  debugger + stderr → trap 0xC000001D. panicfn = full-path global fn-ptr, param type literally `String` → local
  typedef in `rhift::pal::panic` (imported by nothing: no ambiguity in stdlib builds).
- 2 PAL (`src/pal/pal.c3`, static forwards to `rhift::pal::os` by `@feat`): Allocator callback hook (aligned ≤ 4096,
  misaligned result refused), atomics, SRWLOCK, thread id, QPC ns, Event, lib open (UTF-8→16, never cwd), debug /
  stderr write, trap; lib_open refuses null / empty / > 1024 B / bad UTF-8 /
  relative (`/` `\` `:` `.` `..` unless absolute); gate plants DLL in cwd ≠ exe dir → bare name NOT_FOUND. kernel32 externs generated:
  `tools/bindings/win32.py` → C3 + `kernel32_check.c` (`_Generic` exact SDK fn-ptr type + size/sign; 23 fns).
- 3 `filter_check.c`: static (vs CRT `__scrt_unhandled_exception_filter` at main + after calls) + DLL (before/after
  load + call) → untouched; 0.2 lib + DLL → red. 4 C `/MT` host: rhift.lib alone, KERNEL32 only; lib UNDEF ⊆ kernel32
  gen names + mem* (0.2 lib: 30 extra → red); DLL KERNEL32, no delay. C3 host + stdlib + rhift_nostd.lib: no dups.
- 5 probes (a)-(c) no-stdlib; d3d12/dxgi/vulkan-1 via `pal::lib_open` (+ `vkGet*ProcAddr`, PFN via `$Typeof(&extern)`,
  hand `PfnGetInstanceProcAddr` → 0.4 gen) → KERNEL32 only, 5/5 PASS. 6 POSIX: `compile-only --target linux-x64`
  src + checks.c3 (export roots whole PAL); every POSIX `@cname` declared in `.ll` (ELF strtab tail-merges `write`).
- Tests: stdlib runner compiles no-stdlib src fine (4 tests, both modes) + nostd harness. Gate grep: no std/stdx,
  `extern fn` + OS-module imports only in `src/pal/`. `$$builtin` warns (no off switch). Diag log sink → 0.3.
### 0.3 ABI core on None backend (`tools/check.ps1` → 14/14 GREEN, ~12 s warm; prototype mode: no red-proof rounds)
- Header `include/rhift.h` (brief path; doc said `include/rhift/`). C3 mirror `src/rhift/abi.c3`: same size/offset
  literals in `_Static_assert` + `$assert`. Generated cross-check deferred → 0.4 generators.
- ABI decisions: `RhiftInstance` = only pointer (magic-checked: null / garbage / double destroy → INVALID_ARG;
  use-after-destroy = host contract, like `FILE*`). Device, buffer, command list = Handle64 in ONE per-instance
  table; every entry takes the instance first. Bits: index 24 | gen 24 | type tag 16 (brief; doc's "table id" →
  tag = object type, slot stores owner device → WRONG_DEVICE). Cross-instance handles undetected (no global state).
- Status mapping (no new codes): zero / wrong type → INVALID_ARG; released / forged index / wrong gen → STALE_HANDLE;
  other device's child → WRONG_DEVICE; table full → OUT_OF_MEMORY; gen wrap → slot retired.
- `rhift_get_api(version)`: 1 → static table (`size` first, append-only); 0 / 2 / other → UNSUPPORTED + null.
  Major = new table. `status_name` entry (unknown → "?" + INVALID_ARG).
- Descs: one reader `read_desc(src, min, known, dst)`: < min or > 4 KiB → INVALID_ARG, zeroed copy of prefix, nonzero
  tail → UNSUPPORTED. min < known path unit-tested with a synthetic grown desc (all v1 structs have min = known).
  Reserved flags / fields / unknown usage bits / feature mask on NONE → UNSUPPORTED.
- Threading: create / destroy under instance SRWLOCK; queries + `command_list_end` read slots unlocked (table never
  moves; racing destroy = host bug, revisit with real record paths). `command_list_end` vs `pal::thread_id` →
  WRONG_THREAD. Device destroy releases its children (RQ-11 close-after-lost leak-free); instance destroy frees all.
- Instance desc carries host allocator (both or neither; `alloc_user` alone → INVALID_ARG). Diag log callback not
  added yet (grows via size-first tail when needed).
- Not done (doc 0.3 text): adapter enum (needs out-struct array convention, lands with first real backend).
- Tests: `tests/c/abi_test.c` 118 checks, static + DLL (gate floor ≥ 110); unit tests 8 (status paths, table
  retire, wrong thread via std thread) safe + `--safe=no -O3`; `filter_check.c` + C3 host round-trip via the table.
  Gate rule: no `@require` / `@ensure` / `[&in]` / `!!` under `src/rhift/`, `src/backend/`.
### 0.4 binding generators (`tools/check.ps1` → 17/17 GREEN, ~15 s warm; prototype mode)
- One COM generator `d3d12.py` (D3D12 + DXGI + DComp; not 3 scripts: shared parser, one pin set) → `src/backend/d3d12/gen/
  {d3d12,dxgi,dcomp}.c3` (`@feat(WIN32)`). 16 SDK headers sha256-pinned (`windows_sdk.headers`). Interface allowlist
  (+ ancestors): device / queues / lists to `GraphicsCommandList7` (enhanced barriers), heaps, descriptors, root sig,
  PSO, fence, debug / DRED / InfoQueue, DXGI factory / adapter / swapchain (waitable), DComp device / target / visual.
  Slots = `IFACE_SLOT` consts + `FnIface_Slot` aliases; `Guid iid_*`. Skipped (listed in output): C++-operator
  struct, 2 bitfield structs.
- DComp is C++-only (`DECLARE_INTERFACE_IID_`): MSVC groups same-name overloads at the first one, reverse order →
  `layout_dcomp.cpp` (`cl /TP`) dispatches each slot through a forged vtable and compares the slot index hit.
- `vulkan.py` → `src/backend/vulkan/gen/vulkan.c3` (all OS): `VK_VERSION_1_3` depends closure (1.4.341 splits
  BASE / COMPUTE / GRAPHICS internals) + surface, win32 / wayland / xlib surface, swapchain, debug_utils; api filter
  everywhere, `supported="disabled"` refused, require `depends` evaluated. 300 structs/unions, 253 commands, loader
  tables `VkGlobalFns` / `VkInstanceFns` / `VkDeviceFns` with `load()` → count of unresolved core commands. vk.xml +
  6 headers pinned (`vulkan_sdk.headers`). Xlib `Window` / `VisualID` = 8 B (LP64); cl check uses stand-ins → real
  Xlib check: 0.2c Linux suite (`RHIFT_REAL_XLIB`, needs libx11-dev).
- No externs in generated code: COM via vtable slots, Vulkan via PFN aliases + `vkGet*ProcAddr` (backend loads the
  DLL / .so). Scan: `rhift::backend::{d3d12,vulkan}` modules only in their dirs, `gen` imported only under
  `src/backend/`.
- C checks (cl /W4 /WX vs pinned headers): `layout_d3d12.c` 8220 static + 103 GUIDs; `layout_dcomp.cpp` 51 slots +
  105 static; `layout_vulkan.c` 3840 static + 81 runtime (64-bit flags, float / string consts). Each: struct size /
  align / offset / member size, enum / define values, fn signature via `_Generic` on the SDK fn-ptr type, type-map
  kind (size + sign). C3 side: `$assert` per size / offset / kind. Gate floors on printed counts.
- `abi.py` replaces the 0.3 hand-copied pins: parses `rhift.h` → `src/rhift/abi_layout.c3` (header #defines as C3
  consts, `$assert` size / alignment / member count / offset / type of hand mirror, fn-ptr signature checks by
  implicit conversion; C3 0.8.5 fn-type typeids differ per alias, conversion compares signatures), `layout_abi.c`
  (98 static), and the header's own layout-pin block (between GENERATED markers; hosts still see pins).
- Probes: `d3d12_warp` on gen bindings (+ RTV clear, barrier, copy, readback, struct returns); `vulkan_min` on gen
  loader tables. 0.1 `probes/feasibility/generated/` removed.
- Red (each shown failing): planted vtbl slot, C offset, C3 offset, member type (C3), dcomp slot, fn signature (COM
  + Vulkan `_Generic`), pinned-hash flip, mirror member type / fn alias drift (abi).
- C3 0.8.5 notes: `$Typeof(x)::typeid`, `T::alignment`, `T::members.len`; fn-type alias needs Pascal name; no inline
  fn type in exprs; distinct-typedef handle needs `(VkInstance)null`.

### 0.2c Linux via WSL (`tools/check.ps1` → 18/18 GREEN, ~36 s warm; Linux suite 10/10, ~22 s; prototype mode)
- Distro here = `Ubuntu` (24.04.4), not `Ubuntu-24.04` → `tools/lib/wsl.ps1` picks by `/etc/os-release` (ID ubuntu,
  VERSION_ID 24.04; `RHIFT_WSL_DISTRO` overrides; docker-desktop* never started; `WSL_UTF8=1` vs UTF-16 `-l`). No
  WSL / no such distro → `SKIP` line, not a step; anything inside the distro failing = FAIL. Gate step requires
  `check-linux: GREEN n/n`, n ≥ 10; suite `SKIP` lines echoed as `linux: SKIP …`. Gate edits: 1 dot-source,
  `posix.py --check` in generators, 1 trailing step.
- c3c: `c3-linux.tar.gz` pinned (`c3_linux`: url, sha256, size, `files.c3/c3c` sha256) → `tools/fetch-c3-linux.py`
  (WSL python3 -I, stdlib) → `.local/c3-linux/c3/`. https-only hops, size cap, sha before tar parse; members: only
  reg + dir, no abs / `..` / `\` / `:` / NUL / dup (case-folded) / file-as-parent, all under `c3/`, count + size caps;
  exclusive creates, modes 0755 / 0644 only; staging → swap; reuse only if stamp sha + pinned file hashes match.
  Static binary (= `c3-linux-static` sha). c3c writes temp objs to `/tmp` → suite exports `TMPDIR` (+
  `XDG_CACHE_HOME`, `MESA_SHADER_CACHE_DISABLE`) under `build/linux/`; nothing written outside the repo.
- No Linux targets in `project.json` (gate allowlists exact targets; `rhift-dll` link-args = MSVC `/IMPLIB`) →
  suite drives c3c by command line from `build/linux/<step>/` (relative `-o`), sources = `find src -name '*.c3'`.
- POSIX externs: `tools/bindings/posix.py` owns a marked GENERATED block inside `src/pal/posix/os.c3` (not its own
  module: gate extern / OS-module / cross-compile rules keep naming one POSIX file) + `tests/c/posix_check.c`
  (gcc `-std=c11 -pedantic -Werror` vs glibc): 18 prototypes (`_Generic` exact fn-ptr), 17 types (size + sign,
  pointees), `timespec` / `pollfd` size / align / offset / field type, `pthread_mutex_t` 40 B ≤ align 8, 7 constants.
  C3 side `$assert`s the same table. Red: `POLLIN == 2`, `poll` nfds as `int` → static assertion.
- `.so`: `librhift.so` via `-z --version-script` (global `rhift_get_api`, local `*`) `-z --as-needed -z -soname`:
  `nm -D` defined = `rhift_get_api` only, NEEDED `libc.so.6` only (without `--as-needed` + `libgcc_s.so.1`).
  `rhift.a` / `rhift_nostd.a` UNDEF ⊆ POSIX `@cname`s + mem*. Static host NEEDED libc only, no dynamic `rhift_*`;
  shared host NEEDED `libc.so.6 librhift.so` (rpath `$ORIGIN`), no static copy.
- Runs: nostd safe + `--safe=no -O3` (53 checks: Win32-only lib checks drop out; Linux floor 53, Windows 55 kept);
  no-cwd `.so` plant (bare name NOT_FOUND, absolute loads); nostd_panic c / b → stderr text + exit 132 (SIGILL;
  `ulimit -c 0`); unit tests 8/8 both modes; `abi_test.c` (POSIX shims: pthread, `posix_memalign`) 118 checks
  static + shared, floor 110.
- New `tests/c/posix_event_test.c` (gcc host + `rhift_nostd.a`; host owns signals / rlimits, C3 hooks only touch the
  PAL), 13 checks: RLIMIT_NOFILE soft 0 → `Event.init` faults; limit restored BEFORE the sentinel checks (found: poll
  returns EINVAL when nfds > RLIMIT_NOFILE, which masked a missing guard) → native null, wait 0 / INFINITE + signal
  fault, double destroy, fd 0 still open. SIGALRM every 5 ms during a 60 ms wait → TIMEOUT after ≥ 60 ms, ~12
  interrupts. Red: EINTR → OS_ERROR (code 2); fd < 0 guard removed (code 3; INFINITE would hang).
- Vulkan: `vulkan_min.c3` loader name by `@if($feat(WIN32))` (top-level `$if` / `import … @if` not allowed in
  0.8.5 → `nostd_panic` moves its WER call into an `@if` submodule), optional argv device-name filter. Lavapipe
  via `VK_DRIVER_FILES` + `VK_ICD_FILENAMES` = `lvp_icd.json` → `llvmpipe (LLVM 20.1.2, 256 bits)`, api 1.4,
  1.3 device + timeline signal/wait; NEEDED libc only. Rebased on 0.4: probe uses `src/backend/vulkan/gen` (in the
  suite's `find src` sources; d3d12 gen modules are `@feat(WIN32)` → drop out); `cstr` helper restored (0.4 dropped
  it, filter + loader name need it).
- 0.4 checks under gcc / LP64 (step `s_layout`): `layout_abi.c` (98 static, 8 structs, 23 defines; floors = cl's)
  + `layout_vulkan.c` vs pinned SDK headers via `wslpath` (distro has no `libvulkan-dev`; distro headers preferred)
  → 3840 static + 81 runtime, floors = cl's. `vulkan.py` now emits a portable check: real `windows.h` under `_WIN32`,
  Win32 stand-ins elsewhere; real `X11/Xlib.h` under `RHIFT_REAL_XLIB`, uint64_t stand-ins otherwise; platform type
  size + sign asserted only vs real headers (cl: HINSTANCE / HWND / HMONITOR / HANDLE / DWORD / LPCWSTR; gcc: Window
  / VisualID). Suite sets `RHIFT_REAL_XLIB` iff `/usr/include/X11/Xlib.h` exists, else prints `SKIP real Xlib …`
  (this box: no libx11-dev → SKIP). Proved once by hand: Ubuntu 24.04 `libx11-dev` + `x11proto-dev` debs
  (`apt-get download`, extracted under `build/linux/`, removed) → check passes; planted `sizeof(Window) == 4` →
  static assertion.
- Not ported: C3-host link step (`tests/c3host`), `filter_check.c` (Win32 exception filter concept).
