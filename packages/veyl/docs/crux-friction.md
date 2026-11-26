# Crux Friction Log (Ptah)

Ptah exercises Crux as a real native UI engine & framework. Every place Crux falls short is logged here — never worked
around silently.

- **Compiler (Windows, user-refreshed):** `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`)
- **Rules:**
  - Never edit `C:/repos/cairn` or `C:/repos/rhift`.
  - Check `C:/repos/cairn/docs/std-index.md` and `C:/repos/cairn/docs/manual/` before logging a `std` gap.
  - Entry IDs: `P-001`, `P-002`, ... (Rhift uses `F-`).
  - Temporary workarounds in code MUST carry `// TEMP WORKAROUND P-0NN`.
  - **Fallback rule:** When Crux falls short, the fix belongs in Crux/compiler/std first. Only take a fallback design if
    proven not feasible — write the case (evidence, cost, loss) and get user approval. Never silently fall back.

## Format
Each entry records: ID, phase, severity (`blocker` | `ugly` | `minor`), status, what we tried / repro, error or gap,
workaround, and what Crux should offer.

---

## P-001 (P0/P1) — Storing borrowing closures in arenas / containers (`R4-5` slice 3)
- **Severity**: `ugly`
- **Status**: in flight in cairn (`R4-5` slice 3)
- **Tried / Needed**: Storing heterogeneous scoped/borrowing closures (e.g. layout measure/paint hooks, deferred frame
  tasks, event listeners) in an `ArenaList` or frame container.
- **Error / Gap**: `R4-5` slice 3 (arena/container-stored borrowing closures) is still landing in `cairn`.
- **Workaround**: Engine core uses typed handler IDs, `own Fn`, or direct interface dispatch (`// TEMP WORKAROUND P-001`).
- **What Crux should offer**: Complete `R4-5` slice 3 so borrowing closures can live in `ArenaList` / scoped frame
  containers.

## P-002 (P0/P1) — Concurrency remainder (`R8`) & `try new` / `Option.ok_or` (`RF1.l` slice 2)
- **Severity**: `minor`
- **Status**: in flight in cairn (`R8`, `RF1.l` slice 2)
- **Tried / Needed**: Cross-thread `Poster` MPSC queue + `Share`/`Transfer` ergonomics, fallible heap allocation
  (`try new` for OOM-safe C ABI / bundle allocations), and concise `opt.ok_or(err)` conversions.
- **Error / Gap**: Full `R8` jobs/linear-join, `try new`, and `Option.ok_or` are still in flight in `cairn`.
- **Workaround**: Use `AllocRef.alloc` / `ArrayList.try_reserve` + explicit `if let` matching (`// TEMP WORKAROUND P-002`).
- **What Crux should offer**: Land `RF1.l` slice 2 (`try new`, `Option.ok_or`) and `R8` concurrency completion.

## P-003 (P0/P3) — SIMD (`Simd<T, N>`) and vector/matrix math (`H7`)
- **Severity**: `minor`
- **Status**: in flight in cairn (`H7`)
- **Tried / Needed**: SIMD-accelerated AABB hit-test sweeps, rect transforms, color premultiply/encode, and path curve
  binning.
- **Error / Gap**: `H7` SIMD + vec/mat math are in flight.
- **Workaround**: Clean scalar `f32` implementations behind helper functions (`// TEMP WORKAROUND P-003`).
- **What Crux should offer**: `Simd<T, N>` (`f32x4`, `u8x16`) + standard vec/mat math types.

## P-004 (P0/P3) — Async / await futures (`R9`)
- **Severity**: `minor`
- **Status**: planned in cairn (`R9`)
- **Tried / Needed**: Awaiting timers, Rhift `FenceWait`/`PresentWait`, and async file dialogs / asset decode on a
  single-threaded main-thread executor without extra threads.
- **Error / Gap**: `R9` async/await is not yet implemented.
- **Workaround**: Synchronous `WaitHandle` + `Poster` completion callbacks (`// TEMP WORKAROUND P-004`).
- **What Crux should offer**: Executor-free `Future` + `async`/`await` integrated with `os::WaitHandle`.

## P-005 (P0/P2) — Library output (`.dll`/`.lib`) and C header emission (`RF2.a` / `RF2.b`)
- **Severity**: `blocker` (for P2 external DLL linking; non-blocking for P1)
- **Status**: in flight in cairn (`RF2.a` / `RF2.b`)
- **Tried / Needed**: Compiling Ptah as a shared/static library (`ptah.dll`) exporting `ptah_get_api` and emitting/checking
  the C11 header (`ptah.h`) and ABI manifest.
- **Error / Gap**: `RF2.a` (library output) and `RF2.b` (C header emit) are currently being built in `cairn`.
- **Workaround**: Develop engine, framework, and C ABI table logic in-process with `crux test` + hand-verified C11
  headers until `RF2.a`/`RF2.b` land (`// TEMP WORKAROUND P-005`).
- **What Crux should offer**: `crux build` library targets (`.dll`/`.lib`/`.so`) + deterministic C11 header + ABI
  manifest emission.

## P-006 (P0/P1/P5) — Crux COM server objects (`H9.3d` `com::Object<T>`)
- **Severity**: `ugly` (P1 DirectWrite zero-copy font loader; P5 pure-Crux UIA provider)
- **Status**: in flight in cairn (`H9.3d` slice 2)
- **Tried / Needed**: Implementing COM interfaces in Crux (`IUnknown` owner object for zero-copy
  `CreateInMemoryFontFileReference`, `IDWriteTextRenderer`, and Windows UIA providers `IRawElementProviderSimple` /
  `ITextProvider`).
- **Error / Gap**: `com::Object<T>` (per-T COM vtable in Crux) is currently in flight (`H9.3d` slice 2).
- **Workaround**: In P1, pass `null` owner (copied font buffer) or minimal C shim if needed; evaluate D7 fallback in P5
  if `H9.3d` is not ready (`// TEMP WORKAROUND P-006`).
- **What Crux should offer**: `std::os::windows::com::Object<T>` with safe vtable dispatch and atomic refcounting.

## P-007 (P1.1) — Struct field defaults reject fixed-array literals (`E0901`)
- **Severity**: `minor`
- **Status**: open (hit in `cruxc 0.4.1-prototype`)
- **Tried / Needed**:
  ```crux
  pub struct NodeStyle {
      pub pad: f32[4] = [0.0; 4];
  }
  ```
- **Error / Gap**: `E0901: constant requires a scalar constant expression; composite constants are not implemented`.
- **Workaround**: Omit defaults on `f32[4]` fields and initialize via `NodeStyle.defaults()` (`// TEMP WORKAROUND P-007`).
- **What Crux should offer**: Allow constant fixed-array / struct literals (`[0.0; 4]`, `Scale.identity()`) in struct
  field default initializers.

## P-008 (P1.2) — Incremental CGU cache misses layout change of private struct used in `ArrayList<T>` (`0xC0000374` heap corruption)
- **Severity**: `blocker` (silent ABI mismatch / heap corruption on incremental dev rebuild)
- **Status**: open (hit in `cruxc 0.4.1-prototype`)
- **Tried / Needed**:
  1. Build & run `crux test` with private `struct NodeCache { final_entry: CacheEntry; measure_entry: CacheEntry; }`
     stored in `ArrayList<NodeCache>`.
  2. Add a field `epoch: u64;` to `NodeCache` (changing `size_of<NodeCache>()` from 96 B to 104 B) and re-run
     `crux test` incrementally (without clearing `.crux/`).
- **Error / Gap**: Incremental rebuild links newly compiled `layout::engine` (104 B `NodeCache`) against a stale
  cached CGU for `ArrayList<NodeCache>` (compiled for 96 B `NodeCache`), crashing at runtime with Windows
  `0xC0000374` (`STATUS_HEAP_CORRUPTION`). Deleting `.crux/` and rebuilding clean passes immediately (also passed under
  `--release` and `--sanitize=address`, which used separate cache slots).
- **Workaround**: Clear `.crux/` after changing fields of any struct instantiated in `ArrayList<T>` or other generic
  containers (`// TEMP WORKAROUND P-008`).
- **What Crux should offer**: Include transitive layout/field hashes of all concrete type arguments (including private
  structs) in the per-CGU cache key for monomorphized generic instantiations.

## P-009 (P1.4) — Arrays/slices of borrowed elements (`Slice<StringView>`, `StringView[N]`) not implemented (`E0901`)
- **Severity**: `ugly`
- **Status**: open (hit in `cruxc 0.4.1-prototype`)
- **Tried / Needed**: Passing `active_contexts: Slice<StringView>` to `Keymap.resolve(...)` and constructing
  `let ctx: StringView[1] = ["Editor"];` in tests (`src/input/router.cx:92,105,442`).
- **Error / Gap**: `E0901: arrays of borrowed elements are not implemented`.
- **Workaround**: Wrap contexts in an owned `ContextStack { items: ArrayList<String>; }` passed by `&ContextStack`
  (`// TEMP WORKAROUND P-009`).
- **What Crux should offer**: Support fixed arrays and slices containing `ref struct` values such as `StringView`.

## P-010 (P6) — WSL DrvFs case-insensitive stdlib lookup triggers `E0112` on `import std::time::Duration`
- **Severity**: `ugly`
- **Status**: open (hit in `crux 0.4.1-prototype` on Linux WSL)
- **Tried / Needed**: Running Linux `crux check --offline --locked` in WSL2 on `/mnt/c/repos/ptah` when
  `CRUX_STDLIB_DIR` (`rhift-cc/stdlib`) resides on `/mnt/c/` (Windows NTFS mounted via DrvFs, case-insensitive).
- **Error / Gap**: `stdlib/std/thread.cx:26:1: error E0112: import 'std::time::Duration' resolved to a file declaring
  module 'std::time::duration'`. On case-insensitive DrvFs, probing `std/time/Duration.cx` hits `std/time/duration.cx`
  before resolving re-exports through `std/time.cx`.
- **Workaround**: Use explicit lowercase leaf module imports in Ptah (`std::sync::mutex::Mutex`,
  `std::time::duration::Duration`), and run Linux `cruxc` tests/binaries against modules that do not transitively import
  `std::thread` until Cairn normalizes exact filename case or checks `std::time.cx` first (`// TEMP WORKAROUND P-010`).
- **What Crux should offer**: Check exact-case filenames / facade module re-exports (`std::time.cx`) before
  case-insensitive leaf path resolution on DrvFs/case-insensitive filesystems.

## P-011 (P3) — Block arms in value-producing `match` expressions (`E0901`)
- **Severity**: `ugly`
- **Status**: open (hit in `crux 0.4.1-prototype`)
- **Tried / Needed**: Unwrapping `Result<LinearRes, GpuError>` inline with cleanup on failure:
  ```crux
  let view = match core.create_texture_view(&tex, desc) {
      ok(v) => move v,
      err(e) => { discard core.retire_texture(move tex, sub); return err(e); },
  };
  ```
- **Error / Gap**: `E0901: block arms in value-producing match expressions are not implemented`.
- **Workaround**: Match in statement form storing into `var opt: T? = null; var step_err: GpuError? = null;` followed by `if let v = move opt { ... } else { discard retire(...); return err(...); }` (in `src/render/rhift_renderer.cx` & `rhift_cache.cx`).
- **What Crux should offer**: Allow block arms (including diverging `return`/`break` arms) in value-producing `match` expressions.
