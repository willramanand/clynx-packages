# Crux Friction Log (Veyl)

Veyl exercises Crux as a real native UI engine & framework. Every place Crux falls short is logged here — never worked
around silently.

- **Compiler (Windows, user-refreshed):** `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`, synced to `cairn main 060d01f7`)
- **Rules:**
  - Never edit `C:/repos/cairn` or `C:/repos/rhift`.
  - Check `C:/repos/cairn/docs/std-index.md` and `C:/repos/cairn/docs/manual/` before logging a `std` gap.
  - Entry IDs: `P-001`, `P-002`, ... (Rhift uses `F-`).
  - Temporary workarounds in code MUST carry `// TEMP WORKAROUND P-0NN`.
  - **Fallback rule:** When Crux falls short, the fix belongs in Crux/compiler/std first. Only take a fallback design if
    proven not feasible — write the case (evidence, cost, loss) and get user approval. Never silently fall back.
- **Note on Rhift `F-037` / `F-044`:** Following Rhift `facbe8b` (closing `F-037`/`F-044`), `src/render/rhift_cache.cx`
  and `src/render/rhift_renderer.cx` dropped `Raw*Parts` workarounds and now store linear GPU tokens directly in
  `ArrayList<T>` slots with `drop fn` + `memory::replace`.

## Format
Each entry records: ID, phase, severity (`blocker` | `ugly` | `minor`), status, what we tried / repro, error or gap,
workaround, and what Crux should offer.

---

## P-001 (P0/P1) — Storing borrowing closures in arenas / containers (`R4-5` slice 3)
- **Severity**: `ugly`
- **Status**: closed (`cairn main` `3313cc63`, `4365de19`, `ee5eccda`, `31688ba7`)
- **Tried / Needed**: Storing heterogeneous scoped/borrowing closures (e.g. layout measure/paint hooks, deferred frame
  tasks, event listeners) in an `ArenaList` or frame container.
- **Resolution**: Fixed in `cairn main` (`3313cc63`, `4365de19`, `ee5eccda`, `31688ba7`). FrameGraph passes in
  `src/render/rhift_renderer.cx` now store arena closures directly over generic `FrameGraph<B>`.

## P-002 (P0/P1) — Concurrency remainder (`R8`) & `try new` / `Option.ok_or` (`RF1.l` slice 2)
- **Severity**: `minor`
- **Status**: closed (`cairn main` `0d7691d2`, plus R8 `f5f0941e`, `5f5f4b04`)
- **Tried / Needed**: Cross-thread `Poster` MPSC queue + `Share`/`Transfer` ergonomics, fallible heap allocation
  (`try new` for OOM-safe C ABI / bundle allocations), and concise `opt.ok_or(err)` conversions.
- **Resolution**: Landed in `cairn main` (`0d7691d2`, `f5f0941e`, `5f5f4b04`).

## P-003 (P0/P3) — SIMD (`Simd<T, N>`) and vector/matrix math (`H7`)
- **Severity**: `minor`
- **Status**: closed (`cairn main` `H7.0`–`H7.10`, `e3d335a0`)
- **Tried / Needed**: SIMD-accelerated AABB hit-test sweeps, rect transforms, color premultiply/encode, and path curve
  binning.
- **Resolution**: `Simd<T, N>` and `std::math::linalg` landed in `cairn main` (`H7.0`–`H7.10`, `e3d335a0`).

## P-004 (P0/P3) — Async / await futures (`R9`)
- **Severity**: `minor`
- **Status**: closed (`cairn main` `7d2d5bf0`, `437d6a8a`; documented limits noted)
- **Tried / Needed**: Awaiting timers, Rhift `FenceWait`/`PresentWait`, and async file dialogs / asset decode on a
  single-threaded main-thread executor without extra threads.
- **Resolution**: R9 `async`/`await`, `OsReactor`, and `LocalExecutor` landed in `cairn main` (`7d2d5bf0`, `437d6a8a`).
  Remaining documented limits: generic `async fn<B>` bodies hit `E0901` (await from a concrete entry), `LocalExecutor`
  has no I/O reactor (use `OsReactor.block_on`), and there is no `async fn main`.

## P-005 (P0/P2) — Library output (`.dll`/`.lib`) and C header emission (`RF2.a` / `RF2.b`)
- **Severity**: `blocker`
- **Status**: closed (already adopted)
- **Tried / Needed**: Compiling Veyl as a shared/static library exporting `veyl_get_api` and emitting/checking the C11
  header and ABI manifest.
- **Resolution**: `crux` library output + C header emission + `[lib] deny-panic-from` adopted.

## P-006 (P0/P1/P5) — Crux COM server objects (`H9.3d` `com::Object<T>`)
- **Severity**: `ugly`
- **Status**: closed (`cairn main` `e6b89c4f`)
- **Tried / Needed**: Implementing COM interfaces in Crux (`IUnknown`, DirectWrite custom loaders/renderers, Windows UIA
  providers).
- **Resolution**: `std::os::windows::com::Object<T>` landed in `cairn main` (`e6b89c4f`).

## P-007 (P1.1) — Struct field defaults reject fixed-array literals (`E0901`)
- **Severity**: `minor`
- **Status**: closed (`cairn main` `d24ef1d4`; workaround removed)
- **Tried / Needed**: Fixed-array defaults `[0.0; 4]`, `[GridTrack {}; GRID_MAX_TRACKS]`, `[CacheEntry {}; 4]` directly
  on struct fields in `NodeStyle`, `GridStyle`, `PaintExt`, `NodeCache`, and `SceneHost`.
- **Resolution**: Fixed in `cairn main` (`d24ef1d4`). Removed `// TEMP WORKAROUND P-007` across `src/tree/node_store.cx`,
  `src/layout/engine.cx`, and `src/render/desktop_host.cx`.

## P-008 (P1.2) — Incremental CGU cache misses layout change of private struct used in `ArrayList<T>` (`0xC0000374` heap corruption)
- **Severity**: `blocker`
- **Status**: closed (`cairn main` `59243164`; `.crux/` wipe workaround dropped)
- **Tried / Needed**: Safe incremental dev rebuilds when private structs instantiated in `ArrayList<T>` change layout.
- **Resolution**: Fixed in `cairn main` (`59243164`). The `.crux/` manual wipe workaround is no longer required.

## P-009 (P1.4) — Arrays/slices of borrowed elements (`Slice<StringView>`, `StringView[N]`) not implemented (`E0901`)
- **Severity**: `ugly`
- **Status**: closed (`cairn main` `e5176310` + `41112a6e`; `SliceMut` element store debt remains in `cairn`)
- **Tried / Needed**: Passing `active_contexts: Slice<StringView>` to `Keymap.resolve(...)` and constructing
  `StringView[N]` arrays directly (`src/input/router.cx`, `src/framework/slice_test.cx`).
- **Resolution**: Fixed in `cairn main` (`e5176310` + `41112a6e`). `Keymap.resolve` now takes `Slice<StringView>` and
  `router.cx` / `slice_test.cx` pass `StringView[1]` slices directly. Note: `SliceMut` element stores still trigger
  `E0204` (`cairn` debt row), and `StringView` equality uses `slice::eq<u8>(a.bytes(), b.bytes())`.

## P-010 (P6) — WSL DrvFs case-insensitive stdlib lookup triggers `E0112` on `import std::time::Duration`
- **Severity**: `ugly`
- **Status**: closed (`cairn main` `5f2357c7`; lowercase import workaround removed)
- **Tried / Needed**: Canonical facade imports `import std::time::Duration;` and `import std::sync::Mutex;` working on
  both Windows and WSL DrvFs.
- **Resolution**: Fixed in `cairn main` (`5f2357c7`). Restored canonical `std::time::Duration` and `std::sync::Mutex`
  imports across `src/abi/runtime.cx`, `src/cli/driver.cx`, `tools/`, and `examples/samples/hello_crux/` (verified on
  Windows; WSL rerun pending Linux compiler refresh).

## P-011 (P3) — Block arms in value-producing `match` expressions (`E0901`)
- **Severity**: `ugly`
- **Status**: closed (`cairn main` `28422843`; `break`/`continue` & nested control-flow arm limits noted)
- **Tried / Needed**: Unwrapping `Result<LinearRes, GpuError>` inline with cleanup on failure in `src/render/rhift_cache.cx`
  and `src/render/rhift_renderer.cx`.
- **Resolution**: Fixed in `cairn main` (`28422843`) for straight-line statements ending in `return`/panic; simplified
  resource-creation ladders in `rhift_cache.cx` (`ensure_rt`) and `rhift_renderer.cx` (`create_layouts`,
  `create_pipelines`, `create_default_white`, `from_device`, `upload_texture_bytes`, `render_into_adopted_texture`,
  `render_offscreen_rgba`, `SwapchainBacking.replace`, `SwapchainSurface.create`). Remaining `cairn` debt/limits:
  `break`/`continue` arms and nested control flow inside value-producing match arms still require match statements or a
  cleanup helper.
