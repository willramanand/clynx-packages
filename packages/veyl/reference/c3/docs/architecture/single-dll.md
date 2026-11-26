# E-D single ptah.dll — one Rust staticlib, wgpu from source, engine DLL

Status: design 2026-11-13 (research lane, read-only). Base master `3e24eff`. User approved E-D 2026-11-13
(`two-track-plan.md:137-159`, C18 `:239`). G-W item. Inputs: two-track-plan §E-D/§E-R/§E-A, tools/build/*.ps1,
native/*/Cargo.{toml,lock}, pin.json, package-prototype.ps1, wgpu.py, c3c 0.8.5_1 `--help` + MANUAL.md.

## Problem
- Package = 7 DLLs (`tools/package-prototype.ps1:29`): prebuilt `wgpu_native.dll` + 6 Rust cdylibs. Each cdylib
  links its own copy of Rust std (code, panic hook, TLS). Observed file sizes 2026-11-13 (stale build outputs, not
  a baseline): wgpu 9,117,696 B + kernels 3,679,744 B (svg 1.30 MB, layout 655 KB, a11y 646 KB, path 486 KB,
  image 421 KB, text 168 KB).
- Each kernel = its own crate + lock + target dir + build script + bootstrap (`tools/build/{layout,path,svg,image,
  text,accessibility}.ps1`, `tools/bootstrap-*.ps1`). Output `-z <kernel>.dll.lib` + RuntimeFiles
  (`windows.ps1:144`). 30 scripts copy RuntimeFiles next to their exes.
- wgpu comes as a prebuilt binary (`dependencies.json` v29.0.1.1 zip; `bootstrap.ps1:7-18`; linked
  `windows.ps1:144`; headers `/I .local/wgpu/include` `windows.ps1:133`, `gpu_instance.c:2`). Its transitive notices
  are missing → redistribution blocked (`package-prototype.ps1:11-12`, TOOLS-04 `windows-gate-waves.md:47`).
- The prebuilt also ships `.local/wgpu/lib/wgpu_native.lib` (54,811,560 B). It is a Rust staticlib with its own std,
  built by an unknown rustc. It cannot be linked next to another Rust staticlib (below).
- Check-script inconsistencies: a11y/layout/path/svg/text verify archive checksums *after* `cargo build`
  (`accessibility.ps1:17-26`); only image verifies first (`image.ps1:13-19`). The wave freeze skips text
  (`freeze-check-wave.ps1:52`). Cargo tests have no committed runner (`layout-direction.md:150` only plans one).

### Why one Rust crate graph first (D1 before D2/D3)
- Every Rust `staticlib` bundles libstd/liballoc/libcore/compiler_builtins plus the allocator and panic shims
  (`__rust_alloc*`, `rust_eh_personality`, `rust_begin_unwind`). Linking two staticlibs into one image → LNK2005
  duplicate symbols (or `/FORCE` → undefined behaviour). The std ABI is also unstable across rustc versions.
  → All Rust code in `ptah.dll` must come from **one** staticlib built by **one** pinned rustc.
- → Kernels merge (D1). wgpu builds from source inside the same graph (D2); the prebuilt `.lib` is unusable.

## Approach
- **Workspace + aggregator** (KD1). `native/Cargo.toml` workspace: members = the 6 kernels as `rlib` plus
  `native/ptah_native`. `ptah_native` has crate-type `["staticlib","cdylib"]` and `lib.rs` = `pub use` of each
  kernel; the `pub use` is required, or rustc drops the unreferenced crates and their `#[no_mangle]` exports. One
  `Cargo.lock`, one `[profile]` at the root (member profiles get ignored → `panic="unwind"` moves to the root;
  today it is set per crate at `image/Cargo.toml:18-19`, `layout:22-23`, `text:16-17`).
  Reason for a workspace over one crate with modules:
  - Editions differ: a11y is 2024 (`accessibility/Cargo.toml:4`), the rest 2021.
  - Per-kernel tests stay put.
  - Incremental builds recompile one rlib.
  - Exports stay unchanged: names + version suffixes (`layout/taffy/raw.c3:35-46`, `assets/codec.c3:7-10`,
    `render/path/raw.c3:9-16`, `accessibility/raw.c3:28-34`) → the engine↔kernel ABI does not move.
- **wgpu from vendored source.** The wgpu-native tag v29.0.1.1 source is committed under
  `native/ptah_native/vendor/wgpu-native-v29.0.1.1/` (src + `ffi/` headers incl. the webgpu-headers submodule
  files + PROVENANCE.md).
  - The crate becomes a workspace member (crate-type patched to rlib).
  - crates.io dependencies come via `cargo vendor --locked` into `.local/vendor/ptah_native` (gitignored, made by
    bootstrap only). Builds run `cargo build --locked --offline --config source.crates-io.replace-with=…`.
  - Identity cross-check: vendored `src/unimplemented.rs` / `src/lib.rs` must hash to `wgpu-capabilities.json:4,6`.
    The headers must hash to `wgpu.py:16-19`.
- **Feature trim (D2b).** wgpu-core backends `dx12` + `vulkan`; naga input WGSL only (renderer is WGSL-only:
  `renderer.c3:12-13,180`); no `gles`/`metal`/`glsl`/`spirv`/`webgpu`. Pixel suites already cover Auto/DX12/Vulkan
  (`check-pattern-pixels.ps1:39`). D3D12 shader compiler: explicit **FXC** (`WGPUDx12Compiler_Fxc`,
  `wgpu.h:928`) in `gpu_instance.c:5-11`, which today leaves it `Undefined`.
  - Dynamic DXC → `dxcompiler.dll` + `dxil.dll` = extra package DLLs (`wgpu.h:930-939`).
  - Static DXC → a prebuilt fetched at build time → breaks offline.
  - FXC = system `d3dcompiler_47.dll` (OS component, not packaged).
- **One CRT.**
  - Rust msvc default = dynamic CRT. C3 `--wincrt=dynamic` (`windows.ps1:144`). cl `/MD` (`windows.ps1:26`).
  - LNK4098 = build error.
  - The Rust staticlib's system libs come from `rustc --print native-static-libs`, captured to
    `build/ptah-native/native-libs.txt`, not hand-listed.
- **Two link shapes** from one cargo build:
  - *dynamic*: `ptah_native.dll` + import lib → test exes (fast relink, AGENTS fast iteration);
  - *static*: `ptah_native.lib` → shipped config (prototype exe, package, milestone pixel suites) and `ptah.dll`.
- **ptah.dll (D3b).**
  - Build: `c3c dynamic-lib` (MANUAL.md `:10432`) over engine sources + native `.obj` + `ptah_native.lib`.
  - Exports via `--windef config/ptah.def` (c3c `--help`: "def file … instead of dllexport") = `ptah_get_api` only
    (E-A C13, `two-track-plan.md:124-129`). Test exports only with `-TestExports`; v1 needs none.
  - `@export("ptah_get_api")` with an explicit name: a bare `@export` mangles to `module__fn`
    (MANUAL.md `:15580`).
  - HINSTANCE: `GetModuleHandleW(NULL)` at `window.c:465,661` and `window_power.h:55` → `&__ImageBase` (the class
    belongs to the DLL). **Superseded by [engine-abi.md](engine-abi.md) §Conflicts:** E-A2 takes this fix (first window
    opened from a DLL); D3b drops the item and only relies on it.
  - The framework later joins the same DLL via `@init` provider registration (store pointer only, loader lock).
- **Static-exe option (D3a).** Host exe links engine sources + `ptah_native.lib` → zero project DLLs. Needs no E-A1.
- **Measure, not claim.** Every step records 6 metrics A/B vs D0 baseline, same machine (§Verification).

## File map
New:
- `native/Cargo.toml` (workspace, profiles `release` + `dist`), `native/Cargo.lock`, `native/rust-toolchain.toml`.
- `native/ptah_native/{Cargo.toml,src/lib.rs,pin.json,README.md}`. pin.json = merged schema 2: every compiled
  package (name, version, checksum, license, notices[]), build-script/proc-macro inventory, vendored patches.
- `native/ptah_native/vendor/wgpu-native-v29.0.1.1/` + `PROVENANCE.md` (tag, commit, per-file sha256, local
  patches: crate-type, features, generated bindings) + `bindings.rs` (checked in, KD3).
- `tools/build/native.ps1` (`Build-PtahNative -Link Dynamic|Static -Profile release|dist`); replaces the 6 kernel
  scripts.
- `tools/bootstrap-native.ps1` (only network step: `cargo fetch` + `cargo vendor`); replaces 6 bootstraps
  (`bootstrap-unicode.ps1` stays).
- `tools/native-pins.py` (`--check`: lock ↔ pin.json ↔ vendor checksums ↔ notice hashes; 5C extends it) +
  `tests/tools/test_native_pins.py`.
- `tools/check-native-tests.ps1` (offline `cargo test --workspace`). Supersedes `layout-direction.md:150`.
- `tools/check-binary-surface.ps1` + `config/native-surface.json`: export allowlist per artifact, dependents
  allowlist, build-script allowlist.
- `tools/measure-binary-shape.ps1` + `tests/tools/test_measure_binary_shape.py`.
- D3b: `config/ptah.def`, `tools/build-ptah-dll.ps1`, `examples/ptah-host/main.c` (host stub).
  **Superseded by [engine-abi.md](engine-abi.md) §Conflicts:** E-A1 creates dev `config/ptah.def` +
  `tools/build-ptah-dll.ps1`; D3b extends them (static `ptah_native.lib`, `check-binary-surface`,
  `/DEPENDENTLOADFLAG`, package). Only `examples/ptah-host/main.c` stays D3b-new.

Changed:
- `native/{layout,path,svg,image,text,accessibility}/Cargo.toml` → rlib members (D1b). Per-kernel Cargo.lock
  removed. pin.json folded into `ptah_native/pin.json`.
- `tools/build/windows.ps1`: `:2-13` → one `Build-PtahNative`; `:33-35,40,82` packet links; `:133` include path;
  `:144` Link/RuntimeFiles.
- `tools/check-portable.ps1:14-23,48,59`; `tools/check-taffy.ps1:11`;
  `tests/native-smoke/check-provider.ps1:23,33`.
- `tools/package-prototype.ps1`: `:29` runtime list; `:38` osNames (drop `opengl32.dll` only if absent after D2b);
  `:52,67-73` evidence/notices from one pin; `:11-12,99-112` README/blocker text (only when 5C is done).
- `tools/freeze-check-wave.ps1:52-64` → capture `native/` workspace (incl. text and vendored wgpu-native).
- `tools/clean.ps1:30` (old `*-native` dirs → one `ptah-native`); `tools/bootstrap.ps1:7`; `dependencies.json`
  (wgpu entry dropped after D2a; `.local/wgpu` left on disk, not deleted).
- `tools/bindings/wgpu.py:15` HEADERS → vendored `ffi/`.
- `src/platform/windows/native/gpu_instance.c:2,7` (include, FXC); `window.c:465,661`; `window_power.h:55`.
- `tests/tools/test_verification_wave.py:227-256`, `test_package_prototype.py`, `test_text_dependency.py:50`,
  `test_svg_dependency.py`, `test_image_dependency.py`, `test_clean.py:77`.
- `docs/third-party-notices.md`, `third_party/*-dependencies.md` (merge; wgpu set under 5C).

## Steps (one session each)
0. **D0 [S] baseline harness.** `measure-binary-shape.ps1 -Label <l>` → `build/measure/<l>.json`. `-Compare a b`
   prints deltas. Metrics M1-M6 (§Verification). Reuses the idle sampler (`check-prototype-idle.ps1:86`) and
   the timing exe. Adds a process-creation clock: the timing exe prints `GetProcessTimes` creation FILETIME and
   `GetSystemTimePreciseAsFileTime` at first accepted present. `check-prototype-timing.ps1:140` excludes process
   creation and DLL load. Also dumps today's per-DLL export lists → `build/measure/b0-exports.json`, the D1 oracle.
   Check: fixture test (parse, compare, missing-field → error) green. Label `b0` recorded on master after E-R
   with commit, adapter, driver and script hash.
1. **D1a [O] workspace + aggregator, side by side.** Members keep `["cdylib","rlib"]`, so old scripts still work.
   - Unify the lock. Observed conflicts: syn 3.0.10 (layout) vs 3.0.3 (text); unicode-ident 1.0.27 (layout) vs
     1.0.24 (a11y, text); both proc-macro only.
   - Pin rustc 1.99.1 (installed). Merged pin.json. `native-pins.py`. `check-native-tests.ps1`.
   Check:
   - `check-native-tests` green.
   - `native-pins.py --check` green, and red on a mutated checksum (guard shown failing).
   - `dumpbin /exports ptah_native.dll` == union of `b0-exports.json` (40 kernel symbols).
   - `cargo tree -e features` diff vs per-kernel trees recorded (feature unification, e.g. num-traits `libm`
     from path → svg).
   - check-portable + check-runtime still green on the old per-kernel DLLs.
2. **D1b [O] switch over.** `Build-PtahNative` (verify checksums *before* build). All 30 RuntimeFiles consumers,
   packet checks, native-smoke, package list `@('ptah_native.dll','wgpu_native.dll')`, freeze list, clean, tool
   tests updated. Kernel scripts + bootstraps deleted. Members rlib-only. Old frozen waves replay from a git
   worktree at their own head (KD13).
   Check:
   - check-runtime, `check-portable -Unchecked`, `build-prototype --headless --hidden-verify`,
     check-native-accessibility, native-smoke, packet ABI checks.
   - DX12 + Vulkan pixel suites: same hashes as b0.
   - Python tool tests green. Fresh wave freeze + `package-prototype -InternalTestOnly` staged smoke exit 0.
   - M1 7→2. `b1` vs `b0` recorded.
> **D2a + D2b DROPPED (user 2026-11-13)** → own GPU layer, gpu-rhi.md; wgpu stays prebuilt, test-only oracle after
> gpu-rhi.md R2.6. D1/D3 kernel merge unchanged. Steps 3-4 kept for record.

3. **D2a [O] wgpu-native from vendored source, parity features** (same backends as the prebuilt).
   - Vendor the tag source. Replace bindgen with checked-in `bindings.rs` + regen script (KD3).
   - `cargo vendor` via bootstrap. Build-script inventory into pin.json. `wgpu.py` HEADERS path.
   - `dependencies.json`/`bootstrap.ps1` drop the binary pin.
   - Security review here (supply chain).
   Check:
   - Header sha256 == `wgpu.py:16-19`; `wgpu.py --check` green.
   - `unimplemented.rs`/`lib.rs` sha256 == `wgpu-capabilities.json:4,6`.
   - Build with fresh CARGO_HOME holding only the vendor dir + `CARGO_NET_OFFLINE=true` green. Deleting one
     vendored file → red.
   - Build-script inventory == allowlist (a new `build.rs` → red).
   - wgpu ABI facts + DX12/Vulkan pixels identical to b1. M1 2→1. `b2a`.
4. **D2b [O] trim + FXC.** Features dx12 + vulkan + wgsl only. Explicit FXC in `gpu_instance.c`. `dist` profile
   (fat LTO, cgu=1, panic=unwind kept for `ffi.rs:4-7`, `model.rs:128`).
   Check:
   - `cargo tree -e features -i wgpu-core` and `-i naga`: no gles/metal/glsl-in/spv-in.
   - After first frame on D3D12, process modules contain `d3dcompiler_47.dll` and no `dxcompiler.dll`.
   - Pixels Auto/DX12/Vulkan == b2a.
   - `dumpbin /dependents` recorded; `opengl32.dll` dropped from `package-prototype.ps1:38` only if no longer
     imported.
   - `b2b` (release + dist) vs b2a.
5. **D3a [O] static-exe option.** `-Link Static`: prototype + package exe link `ptah_native.lib` +
   `native-libs.txt`. No `/FORCE`; LNK2005/LNK4098 = fail. Package runtime list `@()`.
   Check:
   - build-prototype headless; staged package smoke with zero project DLLs.
   - `check-binary-surface`: exe dependents ⊆ OS + VC runtime allowlist (`package-prototype.ps1:38,46`).
   - Pixel suites linked static: green.
   - Test-exe link time + size, static vs dynamic, recorded → confirms or flips KD6. `b3a`.
6. **D3b [O] ptah.dll** (after E-A1 header `include/ptah/ptah.h`; reuses the E-A DLL-export spike result,
   `two-track-plan.md:121`).
   - `c3c dynamic-lib` + `--windef config/ptah.def`; `__ImageBase` HINSTANCE; `/DEPENDENTLOADFLAG:0x800` (KD10).
     Superseded by engine-abi.md: E-A1 creates `config/ptah.def` + `tools/build-ptah-dll.ps1` (D3b extends them);
     E-A2 takes the `__ImageBase` HINSTANCE fix (D3b drops it).
   - Host stub. Package = `ptah.dll` + host exe. Security review here (export surface).
   Check:
   - `check-binary-surface`: `dumpbin /exports ptah.dll` == `{ptah_get_api}`. Adding a stray `@export` or one
     leaked Rust `#[no_mangle]` → red (guard shown failing).
   - Dependents ⊆ allowlist.
   - Host loads ptah.dll on a non-main thread, `ptah_get_api` returns the engine table (no loader-lock hang,
     5 s timeout).
   - E-A1 facts test through `ptah.h`; staged package smoke exit 0.
   - Full A/B table `b3b` vs `b0`. Q7 clean VM = user-run, not claimed.

## Verification
Metrics per label (`build/measure/<label>.json`, numbers go into Implementation notes only):
- M1 DLL count: project DLLs in the package + `dumpbin /dependents` non-OS closure + in-process module count after
  first frame.
- M2 bytes: sum of package binaries, zip size, per-binary size; `.pdb` separate.
- M3 cold start: process creation → first accepted present. N=15 fresh processes, first discarded, median + p95.
  Labelled "warm file cache". A true cold start (post-reboot) is a user option, not gated.
- M4 memory: peak sampled private + working set over 10 s idle after first frame (`check-prototype-idle.ps1:86`),
  + sum of mapped image sizes.
- M5 clean build: `cargo` from empty target + C3 compile/link of the prototype, wall clock.
- M6 incremental: (a) one kernel `.rs` touched → exe runnable; (b) one C3 file touched → exe relinked; each for
  dynamic and static link.

Gates:
- Milestones D1b, D2b, D3b: full optimized frozen checks (check-runtime/portable checked + unchecked, pixel suites
  DX12 + Vulkan, native-smoke, package staged smoke).
- No perf, memory or clean-host qualification claimed. Q7 stays open in `human-check-backlog.md:15`.

## Format / bump plan
- Engine↔kernel C ABI: names + version suffixes unchanged in D1/D2 → no bump; facts tests unchanged
  (regenerated only by E-R).
- wgpu ABI: same tag, same header hashes → no binding regen; only the HEADERS path moves.
- `pin.json` → one file, `schema: 2`. Readers (`package-prototype.ps1:52,67-73`, dependency tests) switch in D1b.
  Old waves are read only through their own git head (KD13).
- `dependencies.json`: `wgpu` key removed in D2a (tooling reads keys by name, `bootstrap.ps1:7`).
- `package-manifest.json` schema 1 unchanged; `runtime_files` content changes; `redistribution_blockers` cleared only
  by 5C.
- `ptah_get_api` versioning (major + caller_size) = E-A's. No persisted user data touched.

## Security review (high; builder runs at D1b, D2a, D3b; reviewer high)
1. Supply chain: every compiled package is in Cargo.lock with checksum (cargo verifies .crate sha256). pin.json
   re-hashes **before** build (fixes the post-build order, `accessibility.ps1:17-26`). The vendor dir's
   `.cargo-checksum.json` verifies every extracted file on each build. Today's registry/src extracts are not
   re-verified after extraction.
2. No network in build: `--locked --offline` + `CARGO_NET_OFFLINE=true` + `RUSTUP_AUTO_INSTALL=0` (existing
   pattern). Bootstrap is the only fetch. Tested by the fresh-CARGO_HOME build in D2a.
3. `build.rs` / proc-macro audit: inventory from `cargo metadata` in pin.json, each with a one-line purpose; an
   unlisted script → red. Bindgen/libclang removed from the graph (KD3).
4. Vendored wgpu-native: PROVENANCE.md lists every local patch; per-file hashes checked; patches stay local (no
   upstream PRs, memory note).
5. Export surface: exactly the allowlist per artifact (`config/native-surface.json`). The raw wgpu/kernel ABI
   stays private (AGENTS.md). Test exports only behind `-TestExports`, never in package builds.
6. DLL planting: fewer DLLs → smaller surface. `ptah.dll` resolves imports from System32 only
   (`/DEPENDENTLOADFLAG:0x800`). wgpu runtime loads (`vulkan-1`, `d3dcompiler_47`) come from System32.
7. Loader lock: C3 `@init` bodies only store pointers; Rust has no ctors. Tested by the threaded LoadLibrary check.
8. Panics: `extern "C"` panics abort (rustc ≥1.81) → same as today. a11y keeps `catch_unwind` → `panic=unwind`
   is mandatory in all profiles.

## Risks
- R1 Feature unification changes kernel behaviour → cargo tests + pixel hashes; feature diff recorded (D1a).
- R2 Lock unification moves syn / unicode-ident versions → pins + notices regenerated, proc-macro only.
- R3 Unreferenced member crate dropped → its exports vanish → `pub use` + export-set check (D1a).
- R4 Rust staticlib `#[no_mangle]` symbols may surface as `ptah.dll` exports → D3b gate. Fallback: the kernels
  and wgpu expose one `ptah_native_get_table()` function-pointer table, consumed by C3 raw modules (only 1 Rust
  symbol); decided only if the gate goes red.
- R5 wgpu clean build adds minutes per worktree, frozen wave (per-wave target dir) and lane start → M5 measured;
  LATER shared target / sccache (trigger: clean > 5 min or freeze > 10 min).
- R6 Static link slows C3 iteration → tests stay dynamic (KD6); M6 decides.
- R7 Two C3 runtimes (host exe + ptah.dll) → no C3 allocation crosses the ABI (E-A strings/handles own it).
- R8 Comctl32 v6 / DPI manifest belongs to the host exe (`prototype.manifest`); the host stub must carry it.
- R9 Dropping GL removes a fallback on GPU-less hosts; D3D12 WARP remains; Q7 decides.
- R10 Trimmed features may need cfg patches in wgpu-native `src/` → local patches, provenance-listed.

## Open calls (defaults taken)
- KD1 Workspace + aggregator instead of "one crate, kernels as modules" (`two-track-plan.md:141`). Reasons:
  mixed editions, tests, incremental builds.
- KD2 crates.io dependencies vendored into `.local/vendor` (gitignored); only wgpu-native source committed.
  Committing all (windows-rs etc.) bloats repo and wave copies. Size recorded in D2a for the user to overrule.
- KD3 Checked-in `bindings.rs` + regen script, instead of bindgen at build (libclang drift, bigger audit).
- KD4 FXC explicit; dynamic DXC and static DXC rejected (extra DLLs / build-time fetch).
- KD5 Backends dx12 + vulkan; naga in = WGSL; out = HLSL + SPIR-V as implied.
- KD6 Test exes link the dynamic `ptah_native.dll`. Prototype, package and milestone pixel suites link static.
- KD7 Profiles: `release` (no LTO, iteration) + `dist` (fat LTO, cgu=1) for package and A/B; both measured.
- KD8 `native/rust-toolchain.toml` = 1.99.1 (currently installed; none pinned today).
- KD9 Leftover export prefixes `gpui_path_*`, `gpui_text_*`, `gpui_taffy_probe_*`, `gc_a11y_*`,
  `gpui_windows_d3d12_instance` (`gpu_instance.c:4`) → added to E-R scope. The E-R grep (`:107`) misses them.
- KD10 `/DEPENDENTLOADFLAG:0x800` on `ptah.dll` only; the host exe policy is the app's.
- KD11 Order: D0/D1a/D1b after E-R; D2a after D1b; D3a after D2b; D3b after E-A1. 5C after D2a (D2a makes wgpu
  notices derivable), not before.
- KD12 No shared cargo target across worktrees/waves (R5 trigger).
- KD13 Old frozen waves replay from their git head; new scripts support the workspace layout only.
- KD14 `ptah_native.dll` (cdylib) kept as the test runtime after D3; never packaged.

## Conflicts with existing decisions (flagged; default in brackets)
- `two-track-plan.md:141` "kernels as modules" ↔ KD1. [workspace]
- `:159` "Depends on … 5C" ↔ 5C blocked by prebuilt wgpu notices (`package-prototype.ps1:11-12`).
  [5C ← D2a; D3b ← E-A1]
- `:85` E-R renames only `gpui_c3_<kernel>_*`. [KD9 widens E-R]
- `:121` E-A DLL-export spike ↔ D3b. [spike in E-A; D3b consumes it]
- `layout-direction.md:150` planned `check-layout-native-tests.ps1`. [superseded by `check-native-tests.ps1`]
- `framework-abi.md:250,294` `gpui_c3_ui.dll`. [already K4 → `ptah.dll`]
- `dependencies.json` / `bootstrap.ps1:7` prebuilt wgpu pin. [retired in D2a, `.local/wgpu` kept on disk]

## Implementation notes
(empty; per step: date, commit, A/B table b0…b3b, deviations)
