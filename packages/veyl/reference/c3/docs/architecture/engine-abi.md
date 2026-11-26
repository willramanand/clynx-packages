# E-A engine API boundary: C3 public modules + `ptah_get_api` C ABI

Status: design 2026-11-13 (research lane, read-only). Base master `6cc4bc1`; E-L on `eng/el` (`3f77318`, not merged).
Inputs: AGENTS.md, two-track-plan §E-A/§E-L/§E-R/§E-D, framework-abi.md (FW-A proposal, split here), single-dll.md
(D3b, KD9, R7), framework-direction F7/F11/F14, `eng/el:config/engine-public-modules.json`, c3c 0.8.5 MANUAL.md.
Takes from framework-abi.md: discovery, handles, status, threading/post, callbacks/drop, strings/diag, app/window/pump,
plugin registry (F11), `debug_a11y_dump` (A12, K13). framework-abi.md keeps bundle/component/instance, slots, events,
batches, models, reload, metadata JSON, generators.

## Problem
- Nothing is exported. `@export` appears only in `tests/tools/fp_probe.c3:7-15` (IR probe, never linked). There is no
  DLL target (`config/targets.json` = exe only). No `@init` anywhere in `src/`.
- C3 has no "public module" concept (two-track §E-L). Allowlist exists, empty (`eng/el`). Candidate modules are big and
  mostly public by default (rough grep of top-level decls, public/private): `gpui` 359/464 over 53 files,
  `ui::elements` 563/517 over 94 files. Engine uses `import … @public` 478×.
- One raw type already leaks into a candidate: `fn gpu::Quad[]? Tree.quads` (`src/ui/elements/tree.c3:1068`) ↔ AGENTS
  "raw platform/wgpu ABI private".
- Seams the ABI binds to exist but are C3-only: main-thread check (`src/core/app.c3:130,141`), Entity
  clone/take/release/downgrade/upgrade (`src/core/entity.c3:124-143`), lease registries capped at 64 objects / 256
  leases (`src/core/ownership.c3:9-10`), Desktop Host init/open/next/draw/close (`src/ui/window/desktop_host.c3:25-243`,
  module `gpui::desktop`), background wake Signal (`src/core/background.c3:51,92`, `background_waker.c3:38`).
- `GetModuleHandleW(NULL)` for HINSTANCE (`window.c:465,661`, `window_power.h:55`) breaks once windows open from a DLL.

## Approach
Two surfaces, one owner (engine):
1. **C3 public API** = allowlisted modules (framework, same binary, zero FFI). Enforced by `check-layers.py` R3-R5 +
   a new symbol snapshot (`tools/api-surface.py`).
2. **C ABI** = one export `ptah_get_api`, per-api function tables. Hosts (C, C++, C3 via F7 bindings) use only this.
The framework joins the C ABI as a provider: it registers its table + handle kinds through `abi::provider` from `@init`.
The engine never names `fw`.

### Public module set (allowlist contents, schema `"version":1` kept, append = no bump, two-track :611)
List now (each has a FW-D/FW-F consumer; swept in E-A3 before listing, except `abi::*` listed in E-A2):
| module | consumer |
|---|---|
| `abi::types` | generated C-mirror types (Status, Handle, Str, Callback) for provider code |
| `abi::provider` | framework table registration, kinds, entry guard, window-root seam, plugin lookup |
| `gpui` (`@norecurse`) | App / contexts for framework views and store entities |
| `gpui::entity` | store entities (clone/take/release/upgrade) |
| `ui::views`, `ui::view` | AnyView root mount (`src/ui/view/any.c3`) |
| `ui::elements` | element tree build, `uniform_list` (F9) |
| `ui::style`, `ui::typography` | CSS subset + token tables → typed styles (F8) |
| `ui::text_input` | `@bind` edit buffer (F12) |
| `ui::list` | variable-height list state |
| `ui::accessibility` | role/name/state hooks (F16) |
| `input` | event values for `on:event` |
| `render::color` | color tokens |
Hold (append + sweep in the same commit when framework first imports): `image_cache`, `svg`, `ui::animation`,
`ui::custom` (plugin paint, LATER), `ui::layout`, `text`, `ui` root (scene layer; prefer moving paint values into
`ui::style`), `ownership::lease`.
Never (doc policy; E-A3 extends the loader's never list): existing list + `platform` root, `gpui::desktop` (ABI owns the
loop), `ui::windows` (registry internals), `abi` exact (export/table internals).
Framework imports root modules with `@norecurse` (R4 would otherwise need every `gpui::*` / `ui::*` listed).

### C ABI shape (`include/ptah/ptah.h`, hand-written ground truth, D11)
- **Discovery.** `PtahStatus ptah_get_api(uint32_t api, uint32_t major, uint32_t caller_size, const void** out)`.
  `*out` zeroed first. `api`: 1 ENGINE, 2 FRAMEWORK, 3 DEBUG (only in `-TestAbi` builds; else `UNSUPPORTED`).
  Unregistered provider → `NOT_FOUND`. Major mismatch, or table smaller than `caller_size` → `VERSION_UNSUPPORTED`.
  Any thread. Tables are static and live as long as the engine. Table header
  `{uint32 struct_size, major, minor, reserved; uint64 caps}`, then function pointers, append-only.
- **Provider registry.** `abi::provider::register_provider(const ProviderDesc*)` from `@init` stores one pointer into
  a zero-initialized static (≤ 4 providers). No allocation, no locks: the DLL loader lock is held. The first
  `ptah_get_api` call freezes the registry; later registration → ignored + diag. ProviderDesc = api id, major/minor,
  table ptr + size, kind descriptors (id, name, drop fn).
- **Handles.** `PtahHandle = uint64_t` = `kind:8 | gen:24 | index:32`; 0 invalid. Typedefs `PtahApp`, `PtahWindow`,
  `PtahSub`, `PtahPoster`, `PtahPlugin` are plain aliases in C; distinct types in C3 (`typedef`) and C++ (class).
  Kinds: 1-15 engine (APP 1, WINDOW 2, SUB 3, POSTER 4, PLUGIN 5); 16-63 provider (framework names BUNDLE,
  COMPONENT, INSTANCE, MODEL); 64-255 reserved. One growable table (chunks), owned by the main thread, cap 1M
  (`BUDGET_EXHAUSTED`). New, not lease registries (K12/C7). Wrong kind / generation / index → `STALE_HANDLE`; no
  forged value indexes past the table. A slot retires at generation 2^24-1.
- **Owned / borrowed.** `_create`, `_clone`, `_on`, `_register` return owned handles; release exactly once
  (`handle_release` for any kind). `_clone` = a **new handle** (own slot) to the same object, so a double release is
  always `STALE_HANDLE` (EA4). Callback args and views are borrowed for the call; to keep one → `_clone`. Assignment
  never retains. `take` exists only in wrappers.
- **Status.** `int32_t`, all in `ptah.h` (one number space, engine owns it; numbers fixed, never reused).
  Out-params zeroed before validation.
  - Success: `OK 0`, `QUEUED 1`.
  - Engine errors: `INVALID_ARGUMENT -1`, `STALE_HANDLE -2`, `WRONG_THREAD -3`, `VERSION_UNSUPPORTED -4`,
    `UNSUPPORTED -9`, `BUDGET_EXHAUSTED -10`, `CALLBACK_FAILED -11`, `REENTRANT -13`, `BUFFER_TOO_SMALL -14`,
    `NOT_FOUND -15`, `BUSY -16`, `INVALID_UTF8 -20`, `APP_CLOSED -23`, `OUT_OF_MEMORY -24`, `INTERNAL -25` (new, EA7).
  - Framework-only, reserved by name in `ptah.h` so numbers never collide: `SCHEMA_MISMATCH -5`, `TYPE_MISMATCH -6`,
    `READ_ONLY -7`, `MISSING_IMPORT -8`, `VM_FAILED -12`, `EDIT_ACTIVE -17`, `MODEL_INCONSISTENT -18`,
    `DUPLICATE_KEY -19`, `NON_FINITE -21`, `BUNDLE_INVALID -22`. The engine never returns these.
  C3 faults → status through one table `src/abi/status.c3` (e.g. `gpui::WRONG_THREAD`, `APP_CLOSED`;
  `gpui::desktop::HOST_BUSY` → `BUSY`; `INVALID_OPTIONS` → `INVALID_ARGUMENT`; lease faults → `STALE_HANDLE`).
  Unmapped → `INTERNAL` + diag naming the fault. `status_name(s)` returns a static NUL-terminated string.
- **Faults vs panics.** Host input never panics: validation is explicit code, never `assert` / `<* @require *>`
  contracts (contracts can be compiled out). Engine invariant broken → C3 panic → process abort. Not a status. Stated,
  not hidden.
- **Slices / strings.** `PtahStr{const char* ptr; size_t len}` UTF-8, no NUL; `PtahBytes` same shape; arrays =
  `(const T*, uint32 count)` with count cap + checked `n*size`. `{NULL,0}` = empty; `NULL` with len>0 →
  `INVALID_ARGUMENT`. Inputs borrowed for the call, validated (`INVALID_UTF8`, cap 1 MiB), copied before return.
  Outputs are copy-out only: `(char* buf, size_t cap, size_t* needed)`; too small → `BUFFER_TOO_SMALL`, nothing
  written (diag text may truncate). No C3 allocation ever crosses the ABI, so two C3 runtimes (host + DLL) never share
  a heap (single-dll R7). `bool` = `uint8_t` 0/1, else `INVALID_ARGUMENT`.
- **Optionals.** Optional pointer params may be NULL. Desc structs are zero-init valid (0 = default). Optional result
  → `NOT_FOUND`. Bindings: C3 `T?`, C++ `ptah::Result<T>`.
- **Struct versioning.** Every in-struct starts with `uint32 struct_size`. Below v1 size → `INVALID_ARGUMENT`; above
  4 KiB → `INVALID_ARGUMENT`. Larger structs accepted only if the unknown tail is all zero, else `UNSUPPORTED`
  (EA5; never silently ignore a field the host set).
- **Callbacks.** `PtahCallback{struct_size, fn, ud1, ud2, drop}`; `fn` returns a status. Dispatch happens only on the
  main thread, inside `app_run` / `app_pump`, never synchronously inside another table call. `drop(ud1, ud2)` runs
  exactly once, after the last dispatch. It runs inside `release` / `off` when nothing is dispatching, deferred
  otherwise → the host must not hold a lock its `drop` takes. Registration that fails → ownership not transferred,
  no drop (D4). Non-OK return → `CALLBACK_FAILED` diag. No unwinding across the boundary; C++ trampolines catch all.
- **Threading (code-behind = main thread only).** Main thread = the thread that called `app_create`. That can be any
  thread, including one other than the thread that loaded the DLL. Every entry except `ptah_get_api`, `status_name`,
  `post` and `poster_release` checks thread → `WRONG_THREAD`, in all builds. `poster_create(app)` on main; then
  `post(poster, fn, ud, drop)` from any thread: bounded MPSC (4096; full → `BUDGET_EXHAUSTED`, caller keeps
  ownership). It wakes the Host wait (shares the App wake Signal, D14). Posts after close → `APP_CLOSED`; queued items
  are dropped (no `fn`) on main at close. Poster directory lives for the process (`background_waker.c3` pattern).
- **Re-entrancy.** Inside any callback: `app_run`, `app_pump`, releasing the app → `REENTRANT`. Releasing the
  dispatching object's handle → deferred, `QUEUED`. All other calls allowed. The dispatch guard is exposed to providers
  (`abi::provider::dispatch_*`); the framework's `batch_begin` / reload reuse it.
- **Diagnostics.** Process ring (64; one app per process, D3) of
  `PtahDiag{struct_size, status, code, serial, source_index, line, col}` + UTF-8 text.
  `diag_get(serial_or_0, PtahDiag*, buf, cap, needed)`. Text never contains addresses. Correctness depends on status
  only.
- **App / window / pump (engine table).** `app_create(desc{backend AUTO/D3D12/VULKAN, flags})`. Releasing the app
  closes it: windows close, subs drop, posts drop, every handle goes stale. `app_run` blocks until quit.
  `app_pump(app, timeout_ms, uint32* flags{INPUT, WINDOW_CLOSED, QUIT})`. `app_quit`.
  `window_create(app, desc{title PtahStr, w, h, flags HIDDEN|CLOSE_MANUAL})` over `Host.open` with an engine empty
  root view. `window_close`. `app_on(app, mask, cb, PtahSub*)` events CLOSE_REQUESTED, CLOSED, QUIT_REQUESTED. Close
  requests auto-close unless `CLOSE_MANUAL` is set.
- **Host-driven loop + reserved shell/embed fields (os-shell.md §3 R-1, R-3, R-7, R-15, R-16).**
  - `app_pump(app, 0, ...)` = non-blocking: dispatch all ready work, never wait.
  - `app_create` flag HOST_DRIVEN: no OS windows; `app_run` → INVALID_STATE.
  - `app_wait_source(app, PtahWaitSource*)` (minor append): `{struct_size, kind FD|HANDLE, value, deadline_ms
    (UINT32_MAX none), flags NEEDS_MSG_WAIT}`. Linux = one epoll fd (wake eventfd + timerfd + platform fds);
    Windows = wake HANDLE + NEEDS_MSG_WAIT.
  - `watch_add(app, PtahWatchDesc{struct_size, fd|handle, events, cb}, PtahWatch*)` / `watch_release`: foreign
    sources dispatched on main inside pump.
  - Window desc `role` (0 NORMAL; LAYER / ANCHORED_POPUP / LOCK / INPUT_PANEL / EXTERNAL reserved → UNSUPPORTED) +
    `role_desc`. Window events carry `scale_num / scale_den`. Reserved: `surface_input`, `surface_hit`,
    `surface_frame`.
- **Plugins (F11).** `plugin_register(app, desc, PtahPlugin*)`; desc
  `{struct_size, abi_major, qualified_name, metadata_json ≤ 64 KiB, interface_hash, create, destroy, on_input,
  on_slot, ud, drop}`. The engine checks size, caps, UTF-8 and name rule
  `[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+` (≤ 128) and copies the metadata. Providers look plugins up by name + hash and
  pin a use count. `plugin_release` while in use → `BUSY`. `drop` once, after the last use or at app close. The engine
  never loads a library (D9). Plugins = trusted in-process code, stated not mitigated.
- **A12.** `debug_a11y_dump(window, mode, buf, cap, needed)` = engine-table minor append, lands with A11Y-N/FW-F, not
  E-A2.
- **Naming.** Public C names: `ptah_get_api`, `Ptah[A-Z]*` types, `PTAH_*` macros. Kernel exports
  `ptah_<kernel>_*` (after E-R + KD9) stay private: never in `include/ptah/`, never exported from `ptah.dll` (D3b gate).

### Versioning / compat
- Each api id has its own major/minor. ENGINE starts at 1.0.
- Before freeze (first public release, after G-W): major stays 1. Breaking edits are allowed only when header, C3
  mirror, facts, `ptah.abi.json` and every in-repo host change in one commit. The commit body says "ABI break". Caps
  bit `PTAH_CAP_PREVIEW` stays set until freeze.
- After freeze: minor = append function / field / status / cap bit. Major = remove, reorder, resize or change
  meaning. After freeze, breaks need a user decision.
- Allowlist: append-only. Removing a module = version bump + framework fix in the same commit.
  `config/engine-public-api.txt` = symbol snapshot. A removed or changed line counts as a break under the same rule.

### Header + generators (F7)
- `tools/bindings/ptah_abi.py` reads `ptah.h` via the clang AST (`wgpu.py` pattern; LLVM needed for regeneration
  only). It writes:
  - `src/abi/types.c3` (module `abi::types`, C3 mirror + `$assert` sizes);
  - `tests/abi/generated_ptah.c` (`_Static_assert` sizeof/offsetof);
  - `include/ptah/ptah.abi.json` (format 1: structs with size/offsets, enums, statuses, kinds, table entries in slot
    order with params + `since_minor`).
  `--check` is wired into `check.ps1`.
- The framework header `include/ptah/ptah_framework.h` (FW-A) goes through the same tool →
  `ptah_framework.abi.json`.
- FW-E generators read `*.abi.json` + component metadata JSON. They need no clang and never read engine C3. They
  emit `bindings/c3/ptah.c3` (distinct handle types, status → faults, `String` ↔ PtahStr, explicit `release()`, no
  RAII claim) and `bindings/cpp/ptah.hpp` (move-only RAII, `Result<T>`). Bindings = host layer (R8); the engine never
  depends on them.

### Memory / lifetime (honest)
- Caught at runtime, in all builds: stale / forged / wrong-kind / double-released handles, wrong thread, re-entrancy,
  bad sizes, counts and UTF-8, `drop` exactly once.
- Not caught: the host reading borrowed views after the call; the host freeing `ud` before `drop`; garbage pointers
  inside descs (engine reads host memory → crash); unloading the DLL with the app alive (undefined; release the app
  first; `@finalizer` does nothing heavy); process exit with the app alive (OS cleanup only).
- No memory-safety, sandboxing or Arc claim. Lifetime checks stay on in optimized builds (AGENTS).

## File map
New (engine):
- `include/ptah/ptah.h`, `include/ptah/ptah.abi.json` (generated);
- `src/abi/{export,table,registry,status,handles,thread,diag,strings,callbacks,post,app,window,events,plugins,
  debug}.c3` (module `abi`), `src/abi/types.c3` (generated, `abi::types`), `src/abi/provider.c3` (`abi::provider`);
- `tools/bindings/ptah_abi.py`, `tools/build-ptah-dll.ps1` (dev DLL: `c3c dynamic-lib` + `--windef`,
  `-TestAbi`), `config/ptah.def`, `tools/check-abi.ps1`, `tools/api-surface.py` (E-A3),
  `config/engine-public-api.txt` (E-A3);
- tests: `tests/abi/generated_ptah.c`, `tests/abi/hosts/{negotiate.c,window.c,c3_host.c3}`,
  `tests/abi/fixture_provider.c3`, `tests/unit/abi/*.c3`, `tests/tools/test_ptah_abi.py`,
  `tests/tools/test_api_surface.py`.
Changed: `src/platform/windows/native/{window.c:465,661, window_power.h:55}` → `&__ImageBase` (E-A2);
`src/core/background.c3` or the desktop wait (post wake); `src/ui/window/desktop_host.c3` (pump drains posts);
E-A3 sweep files.
Lead-only: `config/targets.json`, `config/engine-public-modules.json`, `tools/check.ps1`, `tests/unit/runner.c3`,
`tools/check-layers.py` never-list (E-A3), `framework-abi.md` rescope (§Edits).

## Steps (one session each)
Phase E-A1 (ROADMAP box E-A1; after E-R, E-L merged):
1. [O] Export spike + discovery. `ptah.h` skeleton (header, status, Str, kinds), `ptah_abi.py`, `export.c3`
   `@export("ptah_get_api")` (a bare `@export` mangles, MANUAL :15580), registry + freeze, DEBUG table,
   `build-ptah-dll.ps1` (full engine, today's kernel DLLs). `@init` behaviour in `dynamic-lib` is recorded (EA9).
   Security review.
   Check: `generated_ptah.c` cl /W4 /WX green; `ptah_abi.py --check` red on a header edit; `dumpbin /exports` ==
   `{ptah_get_api}` (stray `@export` → red); `negotiate.c` loads the DLL **on a non-main thread** (5 s timeout) →
   OK / `unknown_major_rejected` / short caller_size / `short_struct_size_rejected` / nonzero tail → `UNSUPPORTED`;
   DEBUG api → `UNSUPPORTED` in a non-test build.
2. [O] Handle table, thread owner, app core (`app_create`, release, `app_pump` without windows, `app_quit`),
   re-entrancy guard, diag ring, fault map.
   Check: `forged_handles_1e6_no_crash`; `double_release_stale`; `wrong_thread_every_entry` (iterate the table from a
   Dedicated thread); `reentrant_pump_rejected`; `diag_truncation_and_no_pointers`; `unmapped_fault_internal`.
   Mutations: generation check off → forged test red; thread check off → wrong-thread test red.
3. [O] Strings, callbacks / drop, poster / post + wake. Phase-end security review (items 2, 3a, 4, 5, 6, 7, 8).
   Check: `utf8_invalid_rejected`, `string_cap_plus_one`, `count_mul_overflow`, `drop_exactly_once_matrix`
   (off, release, close, in-flight; no drop on failed register), `post_after_close_app_closed`,
   `post_queue_full_keeps_ownership`, `queued_post_dropped_at_close`; post wakes an idle `app_pump` (latency
   recorded, not gated).
Phase E-A2 (box E-A2):
4. [O] Windows + run: `window_create/close`, `app_run`, `app_on` events, HINSTANCE → `__ImageBase`.
   Check: `window.c` host, hidden window: create → N pumps → close request → CLOSED event → release app → DEBUG live
   handles 0; `reentrant_run_in_event`; `build-prototype --headless --hidden-verify` still green (static exe +
   `__ImageBase`). `host_loop.c`: host-owned MsgWaitForMultipleObjectsEx on `app_wait_source`; worker post wakes it
   (latency recorded); idle 30 s = 0 wakes; event sequence equals `app_run`; reserved roles → UNSUPPORTED; scale
   den = 96.
5. [O] Provider seam: `abi::provider` (register, kinds 16-63, entry guard, dispatch guard, str/copy-out helpers,
   window-root seam), FRAMEWORK routing, `fixture_provider.c3` (one kind, one table fn).
   Check: `get_api(FRAMEWORK)` → fixture table; late registration ignored + diag; provider kind outside 16-63
   rejected; fixture handle stale after app close; fixture drop once.
6. [O] Plugin registry + allowlist fill (`abi::types`, `abi::provider`) + C3 host. Phase-end security review (P items).
   Check: `plugin_desc_short`, `plugin_name_rules`, `plugin_metadata_cap`, `plugin_release_busy`,
   `plugin_drop_at_close`; `c3_host.c3` (hand-declared externs) runs the `window.c` scenario (two C3 runtimes in one
   process); `check-layers.py` green with the filled allowlist; a fixture `fw` file importing `abi` → R4 red.
Phase E-A3 (new box E-A3 in E2/G-F, before FW-D; reason: the allowlist needs swept modules):
7. [O] `api-surface.py` (reuses the check-layers lexer): snapshot of public decls per allowlisted module + leak rule
   (a public signature naming a never-public module → red). Sweep `gpui`, `gpui::entity`.
   Check: snapshot `--check` red on an unreviewed new public fn; leak fixture red; full checks green.
8. [O] Sweep `ui::elements` (incl. `tree.c3:1068` leak), `ui::views`, `ui::view`.
   Check: leak rule green; engine consumers switched to `import … @public`; full checks + pixel suites green.
9. [O] Sweep `ui::style`, `ui::typography`, `ui::text_input`, `ui::list`, `ui::accessibility`, `input`,
   `render::color`; append them to the allowlist; extend the loader never list.
   Check: snapshot + check-layers green; never-list fixture red.
Sweeps touch files other lanes own → each sweep step runs at a sync point or with explicit file ownership.

## Verification
- Every step: focused `-Fast`, then optimized with lifetime checks on, `check-portable`, `check-layers`,
  `ptah_abi.py --check`, `check-abi.ps1`. Every new guard is shown failing on old or mutated code.
- Phase ends: frozen suites, `build-prototype --headless --hidden-verify`, dev DLL + C host + C3 host.
- Measured, not claimed: table-call cost (ns), post wake latency, DLL load time. No IME / a11y / perf qualification.

## Format / bump plan
- C ABI: ENGINE 1.0 + `PTAH_CAP_PREVIEW` until freeze; rules in §Versioning. `ptah.abi.json` format 1 (additive
  keys = minor; generators fail on an unknown major).
- Allowlist schema 1 unchanged (contents only). A per-entry field (e.g. stability) would need schema 2 + loader
  change → not now.
- `engine-public-api.txt` = new snapshot, line format fixed by `api-surface.py`; a format change → tool + file in one
  commit.
- Kernel ABI untouched. Nothing persisted to user disk.

## Security review points (high; builder at steps 1, 3, 6; reviewer high)
- Engine-owned framework-abi items: 2 forged handles; 3a strings/counts (3b models → framework);
  4 struct size; 5 re-entrancy (engine guard; framework adds batch/reload cases); 6 callback lifetime
  (framework extends the matrix with unmount/model); 7 threading; 8 diag; 9-plugin descriptors (hash check → framework
  item 9). Framework: 1, 3b, 9-hash, 10.
- New:
  - E1 loader lock: `@init` only stores; tested by the threaded load in step 1.
  - E2 export surface == `{ptah_get_api}`.
  - E3 DEBUG table absent from package builds.
  - E4 registry frozen after the first `get_api`.
  - E5 public C3 surface: no raw / platform types (step 7).
  - Each has a test.

## Order + interaction
- E-R before E-A1: `ptah_` is fixed in the header; KD9 leftover prefixes cleared, so `ptah.dll` symbols are
  unambiguous.
- E-A1 → D3b: D3b reuses the spike, `config/ptah.def` and `build-ptah-dll.ps1` and switches them to the static
  `ptah_native.lib`. It adds `check-binary-surface`, `/DEPENDENTLOADFLAG`, the package.
- FW-E may start from this doc + a golden `ptah.abi.json` sample. Real JSON after step 1. FW-A ← E-A2; FW-D ← E-A3.

## Conflicts (flagged; default in brackets)
- single-dll file map lists `config/ptah.def`, `tools/build-ptah-dll.ps1` as D3b-new. [E-A1 creates dev versions;
  D3b extends]
- single-dll D3b owns the HINSTANCE fix. [E-A2 takes it: first window opened from a DLL; D3b drops the item]
- ROADMAP E-A2 text "app/window/pump". [app core moves to E-A1 step 2; windows/run stay in E-A2]
- two-track :155 "test-only exports behind a build flag". [DEBUG api id via `get_api`; zero extra exports]
- framework-abi D16 "tail ignored". [nonzero tail → `UNSUPPORTED`, EA5]
- framework-abi diag "per-app ring". [process ring; one app per process]
- Lead brief "allowlist v2". [contents filled, schema stays 1]

## Open calls (defaults taken)
- EA1 Engine C3 root for the ABI = `abi` (`abi::types`, `abi::provider` public; `abi` private).
- EA2 Framework header `include/ptah/ptah_framework.h`, same generator.
- EA3 Allowlist starts at 14 modules with a named consumer; hold list appended on first use (C14 facade trigger
  > 25 unchanged).
- EA4 `_clone` = new handle slot per reference (double release always detected; +1 slot per clone).
- EA5 Nonzero unknown struct tail → `UNSUPPORTED`.
- EA6 Pre-freeze breaks stay major 1 with same-commit regeneration + `PTAH_CAP_PREVIEW`; no 0.x major.
- EA7 New status `INTERNAL -25` for unmapped faults.
- EA8 Engine-event close policy: auto-close unless `CLOSE_MANUAL`.
- EA9 If `@init` does not run (or runs unsafely) in a `c3c dynamic-lib`, step 1 records it. Fallback = one C
  `.CRT$XCU` initializer in `native/` calling the registrar, reviewed before use.
- EA10 E-A3 = new ROADMAP box (G-F); the commit adding it says why.
- EA11 `PtahStr` passed by value (Win64 = hidden pointer); step 1 host test proves C3 ↔ C agree, else `const PtahStr*`.

## Edits to framework-abi.md (lead, with this doc)
- Status line: "split 2026-11-13; engine half = engine-abi.md".
- §ABI surface Discovery … Lifecycle and Plugins → one-line pointers.
- `ui_`/`Ui`/`UI_` → `ptah_`/`Ptah`/`PTAH_` (D1, K4).
- File map `:246-250` → `framework/abi/*` + `include/ptah/ptah_framework.h`; `gpui_c3_ui.dll` → `ptah.dll`.
- Steps 1-2 removed; step 3 = mount only; step 7 = reload only.
- Security items: owner per §Security above.

## Implementation notes
(empty; per step: date, commit, spike result EA9/EA11, deviations)
