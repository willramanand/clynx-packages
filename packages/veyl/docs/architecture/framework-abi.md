# Framework C ABI — FW-A (PROPOSAL)

Status: split 2026-11-13; engine half (discovery, handles, status, threads/post, callbacks, strings, diag,
app/window/pump, plugins) = engine-abi.md, which wins on conflict; full rescope per engine-abi.md §Edits pending.
Design proposal 2026-11-13 (research lane). Not approved API. Inputs: F1-F15
([framework-direction.md](framework-direction.md)), [contract draft](../framework-contract-draft.md) §C ABI, §Store,
§Bundle, §Reload, §First slice (still the base), [precedents](../research/framework-precedents.md) ABI recs 1-9.
Bundle format, VM and store internals belong to FW-D; markup and `@bind` grammar to FW-B. This doc fixes only the
boundary those layers sit behind.

## Problem
- Engine reachable only from C3 internals. No exported symbol, no DLL target: `config/targets.json` builds only the
  windows-x64 executable; native kernels are C/Rust DLLs the engine consumes (`tools/build/windows.ps1:40,82`).
- F7/F14 need one generic, versioned C ABI. C++ and C3 hosts reach the engine only through it. Typed veneers generated
  from per-component metadata.
- F11 needs plugin registration for native behavior. F12 needs two-way binding visible in the ABI (revisions, queued
  writes). F13 needs `READ_ONLY`.

## Goals / non-goals
- Goals: stable C boundary (`ui_get_api` + function table); checked generational handles; explicit owned/borrowed
  rules; main-thread rule plus one thread-safe `ui_post`; callbacks with drop; batches; per-type slots; events; two
  list models; schema hash; reload report; plugins; generators for C, C3, C++.
- Non-goals: bundle/VM/store implementation (FW-D), language spec (FW-B), AOT (gated on profiling, no ABI hooks),
  C#/Rust/Python veneers (later, same generator), host-supplied GPU devices/surfaces, multi-process isolation.
- Never claimed: memory safety, sandboxing, Arc-style sharing. Conventions plus runtime checks; checks stay on in
  optimized builds (AGENTS.md).

## Source facts (checked 2026-11-13)
Exists, design binds to it:
- Generational checked handles: `ownership::lease` Owner/Weak (registry identity + generation, slot retires at
  `ulong::max`, `src/core/ownership.c3:13-23,25-50`); `ElementId{tree,generation,slot}` (`src/ui/elements/tree.c3:40`);
  App observer/scope slots (`src/core/app.c3:35,61,317-325`).
- Entity clone/take/release/downgrade/upgrade (`src/core/entity.c3:124-143`) = model for owned ABI handles. `DropFn`
  shape (`app.c3:37`).
- Main-thread check `app.thread != os::thread_id()` → `WRONG_THREAD` (`app.c3:130,141`).
- Cross-thread wake: background completion publishes under mutex + sets `wake::Signal` (`src/core/background.c3:146-156`);
  process-lifetime weak directory (`background_waker.c3:1-38`); Win32 wait takes one extra HANDLE
  (`src/platform/windows/native/window.c:587`).
- Desktop Host `init` / `open(AnyView* root, title, w, h)` / `next(RoutedBatch*, wait, timeout)` / `draw` / `close`
  (`src/ui/window/desktop_host.c3:13,25,50,62,161,243`); caller drives loop. `AnyView` mount erasure
  (`src/ui/view/any.c3:8-12`).
- Lists: `Frame.uniform_list(UniformListSpec{count,item_height,overscan})` renders visible range only
  (`src/ui/elements/uniform_list.c3:8,59`); variable list `State.splice/reset` (`src/ui/list/behavior.c3:16`,
  `src/ui/list/cache.c3:43-45`).
- Keyed element state (`element_state.c3:14-25`). Custom element request/measure/phase/drop seam
  (`src/ui/elements/custom.c3:8-12`) = future paint-capable plugin seam.
- Text input `Controller{history, composition, composing}` (`src/ui/text_input.c3:7-14`) = F12 edit-buffer owner.
- ABI fact-check pattern: clang-AST generator (`tools/bindings/wgpu.py:1`) + facts TU (`tests/abi/generated_wgpu.c`);
  native `abi(field)` probes (`src/assets/codec.c3:7-15`); C hosts in `tests/native-smoke/`.

Missing:
- Exported symbol + DLL target; growable handle table (lease registries fixed 64 objects / 256 leases,
  `ownership.c3:9-10`); thread-safe post queue; schema/slots/store/bundle/VM (FW-D).
- **Tree capacity blocks FW-D/FW-F** (not ABI work): `LIMIT = 64` nodes, `DEPTH = 16`, 4 KiB text per frame
  (`tree.c3:227-238`, lead-verified) vs contract 100,000 mounted nodes. Also App `LIMIT` 64 (`app.c3:15`), max 8
  Dedicated threads (`dedicated.c3:7`).

## ABI surface
**Discovery.** Only export: `UiStatus ui_get_api(uint32_t major, uint32_t caller_size, const UiApi** out)`. `*out`
null on failure. Unknown major or engine table smaller than `caller_size` → `VERSION_UNSUPPORTED`. Table starts
`{struct_size, major, minor, reserved, uint64 caps}`, then function pointers, append-only, static, engine-lifetime.

**Handles.** `UiHandle = uint64_t` = `kind:8 | generation:24 | index:32`; 0 invalid. Kinds APP, WINDOW, BUNDLE,
COMPONENT, INSTANCE, MODEL, SUB, PLUGIN, POSTER. One process-wide main-thread table (D3), grows in chunks, hard cap
(default 1M → `BUDGET_EXHAUSTED`). Wrong kind/generation/out-of-range → `STALE_HANDLE`; forged value never indexes
past table. Slot retires at max generation.

**Owned / borrowed.** `_create`, `_load`, `_mount`, `_clone`, `_on` return owned handles; caller `_release`s exactly
once. `_take` exists only in wrappers (moves + zeroes source). Callback args and `_get` results borrowed for the call;
keep → `_clone`. Assignment never retains. Instance also owned by its window: `ui_unmount` detaches, window close
unmounts; releasing last host reference does not unmount.

**Status.** `int32_t`, fixed values. `OK 0`, `QUEUED 1`. Errors: `INVALID_ARGUMENT -1`, `STALE_HANDLE -2`,
`WRONG_THREAD -3`, `VERSION_UNSUPPORTED -4`, `SCHEMA_MISMATCH -5`, `TYPE_MISMATCH -6`, `READ_ONLY -7`,
`MISSING_IMPORT -8`, `UNSUPPORTED -9`, `BUDGET_EXHAUSTED -10`, `CALLBACK_FAILED -11`, `VM_FAILED -12`, `REENTRANT -13`,
`BUFFER_TOO_SMALL -14`, `NOT_FOUND -15`, `BUSY -16`, `EDIT_ACTIVE -17`, `MODEL_INCONSISTENT -18`, `DUPLICATE_KEY -19`,
`INVALID_UTF8 -20`, `NON_FINITE -21`, `BUNDLE_INVALID -22`, `APP_CLOSED -23`, `OUT_OF_MEMORY -24`. Out-handles zeroed
before validation.

**Diagnostics.** Per-app bounded ring (64) of `UiDiag{struct_size, status, uint32 code, uint64 serial, slot_id,
event_id, source_index, line, col}`. `ui_diag_get(app, serial_or_0_latest, UiDiag*, char* buf, size_t cap,
size_t* needed)` copies UTF-8; truncation via `needed`. Messages name slot/component, never addresses. Correctness
depends on status only; ring advisory.

**Strings/slices.** `UiStr{const char* ptr; size_t len}` UTF-8, not NUL-terminated; `UiBytes` same shape. Inputs
validated (`INVALID_UTF8`), capped 1 MiB, copied before return. Reads copy out:
`ui_get_string(inst, slot, char* buf, cap, size_t* len, uint64_t* rev)` → `BUFFER_TOO_SMALL` + needed length. Epoch
views later behind capability bit (D5). `bool` = `uint8_t` 0/1 (else `INVALID_ARGUMENT`); `i64`; `f64` finite else
`NON_FINITE`.

**Callbacks.** `UiCallback{struct_size, fn, ud1, ud2, drop}`, `fn` returns `UiStatus`. Dispatch only on main thread
inside pump/run; argument views borrowed. `drop(ud1, ud2)` exactly once after last dispatch returns (off, unmount,
model release, app close). Failed registration: ownership not transferred, no drop (D4). Non-OK return →
`CALLBACK_FAILED` diagnostic, dispatch's staged writes discarded (D7). No unwinding across boundary; C++ trampolines
catch all.

**Threading.** Every entry except poster functions checks owning thread → `WRONG_THREAD`, all builds.
`ui_poster_create(app, UiPoster* out)` on main thread; then `ui_post(poster, fn, ud, drop)` thread-safe: bounded MPSC
(4096; full → `BUDGET_EXHAUSTED`, caller keeps ownership); wakes Host wait (D14); after close → `APP_CLOSED`; queued
items get `drop` without `fn` on main thread at close. Poster directory process-lifetime (`background_waker.c3`
pattern). `ui_poster_release` any thread.

**Lifecycle.** `app_create(desc)`; `window_create(app, desc)` over `Host.open` with framework root `AnyView`;
`app_run(app)` blocks until quit; `app_pump(app, timeout_ms, uint32* flags)` for host-owned loops. Either inside a
callback → `REENTRANT`.

**Batches.** `batch_begin/commit/abort(app)`. Writes validated when issued; first failure poisons batch, commit
returns it and discards all. Outside a batch each set is its own transaction. Writes inside a callback join the
dispatch's transaction; `batch_begin` there → `REENTRANT`. Equal-value writes neither dirty nor bump revision.
Evaluation/events run after commit at next update; a set never dispatches synchronously.

**Mount.** `bundle_load(app, UiBytes)` copies + FW-D validation. `component_find(bundle, UiStr qualified_name,
uint64 interface_hash, UiComponent* out)` → `SCHEMA_MISMATCH` (diag names first differing slot) or `NOT_FOUND`.
`mount(window, component, const UiMountDesc*, UiInstance* out)`; malformed initial mount leaves no partial component.
`unmount(inst)` cleanup once; inside the instance's own dispatch → deferred, `QUEUED`.

**Slots.** `uint32` ids from metadata; generated code bakes them, mount hash check makes that safe. Dynamic hosts:
`slot_find(component, name, type, uint32* id)`. Per type `set_/get_{bool,i64,f64,string,handle}(inst, slot, v,
uint64_t* rev)`, plus `set_none`/`get_present` for optionals. Records flattened into field slots in v1 (D15); whole
record replacement via batch. Kinds (F13): `state` (host + inline handlers), `prop` (parent; host is parent of a root
it mounted), `derived` (set → `READ_ONLY`).

**Revisions (F12).** Per-slot `uint64` revision bumps on each committed change; returned by set/get, carried by
change events. `@bind` engine owns edit buffer (`text_input` Controller). Host set during active edit/IME composition
follows binding metadata policy: `queue` (default, D6) → `QUEUED`, latest wins, applied after commit/blur, user
commit lands first (revision order user then host); `reject` → `EDIT_ACTIVE` + diagnostic.
`UI_EVENT_SLOT_CHANGED{slot, revision, origin}` fires only for `origin=USER` commits; host writes never echo.
Unchanged committed value keeps caret/selection.

**Events.** `on(inst, event_id, const UiCallback*, UiSub* out)`, `on_change(inst, slot, cb, out)`, `off(sub)`.
`UiEvent{struct_size, instance (borrowed), event_id, slot, revision, origin, const UiValue* args, uint32 n}`;
`UiValue{uint32 type; union{u8,i64,f64,UiStr,UiHandle}}`. Queued, delivered after commit; nested dispatch →
`REENTRANT`.

**List models (F9).**
- (a) Engine-owned keyed (`list<Record>` slot; ≲1k rows aimed, hard cap 65,536): `list_splice(inst, slot, at,
  remove_n, const UiRow* rows, n)`, `list_move(inst, slot, from, n, to)`, `list_update(inst, slot, at, const UiRow*)`,
  `list_reset`. `UiRow{struct_size, const UiValue* fields, uint32 count}`. Duplicate key rejects whole op. Moves keep
  node identity + focus.
- (b) Host-pulled virtual: `model_create(app, const UiModelDesc*{struct_size, row_type, key_type, initial_count,
  fill, ud1, ud2, drop}, UiModel*)`, `set_model(inst, slot, model)`. `fill(ud1, ud2, first, n, UiRowWriter*)` once
  per newly visible range, ~2x overscan over `uniform_list` (variable height later via `ui::list::State`). Writer valid
  only inside `fill`; writes outside `[first, first+n)` → `INVALID_ARGUMENT`; every row writes its key. Notifies (main
  thread): `model_inserted(m, at, n, new_count)`, `model_removed(m, at, n, new_count)`, `model_moved(m, from, n, to)`,
  `model_changed(m, at, n)`, `model_reset(m, new_count)`. Engine checks `old ± n == new_count` + bounds; mismatch →
  `MODEL_INCONSISTENT`, model unchanged, only `reset` recovers. Count cap 2^31−1. Key uniqueness checked among
  materialized rows only; duplicate diagnosed, row skipped.

**Schema hash + reload.** `interface_hash` = 64-bit FNV-1a over canonical metadata JSON (sorted keys, no whitespace)
covering slots, events, models, records (D10). Template/style changes leave it unchanged → hot reload never touches
host code. Detects mismatch only, not authentication. `bundle_reload(app, UiBytes, flags, UiReloadReport*)` validates
candidate aside (contract §Reload), counts preserved/reset/dropped slots. Held instance with changed interface hash →
reload `SCHEMA_MISMATCH` naming slot; dev flag `ALLOW_INTERFACE_CHANGE` instead makes those instances return
`SCHEMA_MISMATCH` on use and emits `UI_EVENT_RELOADED{new_hash}`. Failed reload keeps committed generation.

**Plugins (F11).** `plugin_register(app, const UiPluginDesc*, UiPlugin* out)`. Descriptor `{struct_size, abi_major,
qualified_name, metadata_json (≤64 KiB), interface_hash, create, destroy, on_input, on_slot, ud, drop}`. `create` gets
engine `const UiApi*` + instance handle (borrowed); plugins call back only through the table. Same metadata JSON
schema. Bundle import resolves by name + hash: absent → `MISSING_IMPORT`, different → `SCHEMA_MISMATCH`. Register
before first importing bundle loads. `plugin_release` with live instances → `BUSY`; descriptor `drop` once after last
instance or at app close. v1 behavior-only (input, slots, emit, children from markup); custom measure/paint later over
`custom.c3`. Host links plugins statically; engine never loads a library named by a bundle (D9). Plugin code is
trusted native code with full process power — stated, not mitigated.

## Metadata contract + generators
Compiler (FW-C) emits one JSON per component, `"format": 1`; generators reject unknown major. Counter:
```json
{"format":1,"component":"demo.Counter","interface_hash":"0x5c1fa3d2e8b47706",
 "slots":[{"id":0,"name":"count","kind":"state","type":"i64","default":0},
          {"id":1,"name":"label","kind":"derived","type":"string"},
          {"id":2,"name":"title","kind":"state","type":"string","bind":{"policy":"queue"}},
          {"id":3,"name":"items","kind":"prop","type":"model","row":"demo.Item","key":"id","mode":"virtual"}],
 "events":[{"id":0,"name":"clicked","args":[]}],
 "records":[{"name":"demo.Item","fields":[{"name":"id","type":"i64"},{"name":"name","type":"string"}]}]}
```
C (ground-truth `include/gpui_ui/ui.h` excerpt + generated `demo_counter.ui.h`):
```c
typedef uint64_t UiHandle; typedef UiHandle UiInstance; typedef int32_t UiStatus;
typedef struct UiStr { const char* ptr; size_t len; } UiStr;
typedef struct UiCallback { uint32_t struct_size; UiStatus (*fn)(void*, void*, const UiEvent*);
                            void* ud1; void* ud2; void (*drop)(void*, void*); } UiCallback;
UI_EXPORT UiStatus ui_get_api(uint32_t major, uint32_t caller_size, const UiApi** out);
/* generated */
#define DEMO_COUNTER_HASH 0x5c1fa3d2e8b47706ull
enum { DEMO_COUNTER_COUNT = 0, DEMO_COUNTER_LABEL = 1, DEMO_COUNTER_EV_CLICKED = 0 };
static inline UiStatus demo_counter_set_count(const UiApi* ui, UiInstance i, int64_t v, uint64_t* rev)
{ return ui->set_i64(i, DEMO_COUNTER_COUNT, v, rev); }
```
C3 (generated module over `bindings/c3/ui.c3`; typed handles, statuses → faults, explicit release, no engine
internals):
```c3
module demo::counter;
import ui;
const ulong HASH = 0x5c1fa3d2e8b47706;
struct Counter { ui::Instance inst; }
fn Counter? mount(ui::Window w, ui::Bundle b) { return { ui::mount(w, b, "demo.Counter", HASH)! }; }
fn ulong? Counter.set_count(self, long v) => ui::set_i64(self.inst, 0, v);
fn String? Counter.label(self, Allocator a) => ui::get_string(self.inst, 1, a); // derived: no setter emitted
fn ui::Sub? Counter.on_clicked(self, ui::EventFn f, void* ctx, ui::DropFn drop = null) => ui::on(self.inst, 0, f, ctx, drop);
fn void? Counter.release(&self) => self.inst.release();
```
C++17 header-only (`bindings/cpp/ui.hpp` + generated `demo/counter.ui.hpp`):
```cpp
namespace demo {
class Counter {
 public:
  static ui::Result<Counter> mount(ui::Window& w, ui::Bundle& b);  // checks HASH
  ui::Result<uint64_t> set_count(int64_t v) { return inst_.set_i64(0, v); }
  ui::Result<std::string> label() const { return inst_.get_string(1); }  // derived: no setter
  template <class F> ui::Result<ui::Subscription> on_clicked(F&& f) { return inst_.on(0, std::forward<F>(f)); }
 private:
  ui::Instance inst_;  // move-only; dtor -> ui_release; trampoline catches all -> CALLBACK_FAILED
};
}
```
`ui::Subscription` RAII (dtor → `off`); closure boxed into `ud1`, `drop` deletes box; `std::string_view` in,
`std::string` out.

## Versioning / evolution
- C ABI v1.0. Minor = append function, struct field, status value, capability bit. Major = any removal, reorder, size
  or semantic change. Caller `struct_size` ≥ v1 size; larger accepted, unknown tail ignored → new fields zero-safe or
  capability-gated (D16).
- Metadata JSON format 1: additive optional keys = minor; generators fail on unknown major / unknown required keys;
  goldens per generator.
- Plugin descriptor versioned by `abi_major` + `struct_size`. Bundle format + expression ISA versioned in FW-D; ABI
  exposes only `BUNDLE_INVALID`/`UNSUPPORTED`. FW-A persists nothing.

## Security review items (each with a test)
1. Untrusted bundle bytes: 64 MiB cap before copy; copy before validation. `bundle_oversize_rejected_before_alloc`,
   `bundle_truncated_each_prefix` (FW-D extends).
2. Forged handles: `forged_handles_1e6_no_crash` (random u64 across every entry → `STALE_HANDLE`/`INVALID_ARGUMENT`).
3. Strings/counts: UTF-8, 1 MiB cap, checked `n*size`, splice/fill bounds, model count cap. `utf8_invalid_rejected`,
   `string_cap_plus_one`, `splice_overflow_n`, `fill_write_outside_range`, `notify_count_mismatch_rejected`.
4. Struct size: `short_struct_size_rejected`, `long_struct_tail_ignored`, `unknown_major_rejected`.
5. Reentrancy: pump/run/batch_begin/reload in callback → `REENTRANT`; self-unmount + last release deferred.
   `reentrant_pump_rejected`, `self_unmount_in_handler_deferred`, `set_in_handler_joins_txn`.
6. Callback lifetime: `drop_exactly_once_matrix` (off, unmount, model release, close, in-flight; no drop on failed
   register); `cpp_throw_becomes_callback_failed`.
7. Threading: `wrong_thread_every_entry` (iterate table from Dedicated thread), `post_after_close_app_closed`,
   `post_queue_full_keeps_ownership`, `queued_post_dropped_at_close`.
8. Diagnostics: `diag_truncation_and_no_pointers`.
9. Plugins: descriptor/metadata caps, name rules, hash check, `BUSY`. `plugin_hash_mismatch`, `plugin_release_busy`,
   `plugin_desc_short`. Plugins documented as trusted in-process code.
10. F12: `host_set_during_ime_queued`, `reject_policy_edit_active`, `no_echo_for_host_write`,
    `revision_order_user_then_host`.

## File map (FW-A lane owns all)
New: `include/gpui_ui/ui.h` (hand-written ground truth, D11); `src/framework/abi/{export,api_table,handles,status,
diag,strings,callbacks,post,lifecycle,batch,slots,events,models,plugins,reload}.c3`, `types.c3` (generated mirror),
`runtime_seam.c3` (interface FW-D implements; fixture runtime until then); `bindings/c3/ui.c3`; `bindings/cpp/ui.hpp`;
`tools/bindgen/{abi_facts.py,metadata.py,gen_c.py,gen_c3.py,gen_cpp.py,component.schema.json}`;
`tools/build/framework.ps1` (`gpui_c3_ui.dll` + import lib). Tests: `tests/abi/ui_facts.c`,
`tests/framework/abi/*.c3`, `tests/framework/hosts/{negotiate.c,counter_cpp.cpp,counter_c3.c3}`,
`tests/tools/test_bindgen.py` + goldens `tests/data/bindgen/`.
Changed: `src/core/background.c3` or desktop driver wait (post wake, D14); `src/ui/window/desktop_host.c3` (pump hook
drains post queue).
Lead-only: `config/targets.json`, `tools/build/windows.ps1`, `tests/unit/runner.c3`, `tests/support/main.c3`,
`docs/port-progress.json`.

## Steps (one session each)
1. Header, C3 mirror, DLL export spike, `ui_get_api`, status, handle table. Security review.
   Check: `ui_facts.c` sizes/offsets = C3 mirror; `negotiate.c` (cl /W4 /WX) major / short-size / OK;
   `forged_handles_1e6_no_crash`, `unknown_major_rejected`.
2. Thread check, diagnostics ring, strings, callbacks, poster/post + wake. Security review.
   Check: items 3, 4, 6, 7, 8; post wakes idle `app_pump` (latency recorded, not gated).
3. App, window, run/pump over Host; runtime seam + fixture component; mount, unmount, find, `slot_find`.
   Check: `mount_hash_mismatch_names_slot`, `malformed_mount_no_partial`, `unmount_cleanup_once`; hidden window
   open/close, live-handle count back to zero.
4. Per-type set/get, revisions, `READ_ONLY`, batches, events, reentrancy.
   Check: item 5; `derived_set_read_only`, `batch_poison_discards_all`, `equal_write_no_rev_bump`,
   `events_after_commit_only`.
5. F12 over `text_input` Controller: queue/reject, echo suppression, caret kept.
   Check: item 10 with simulated composition; real IME = FW-F, recorded deferred, never passed.
6. List models: engine-owned keyed + host-pulled virtual over `uniform_list`.
   Check: `duplicate_key_rejects_op`, `move_preserves_identity_focus`, `notify_count_mismatch_rejected`,
   `fill_once_per_new_range` (count fills scrolling 10k rows), `fill_write_outside_range`.
7. Plugins + schema-hash reload report. Security review.
   Check: item 9; `reload_impl_change_keeps_handles`, `reload_interface_change_rejected`,
   `allow_interface_change_emits_reloaded`.
8. Metadata schema, three generators, counter hosts in C3 and C++ over fixture runtime. Phase-end security review.
   Check: goldens; C++ `/std:c++17 /W4 /WX`; C3 host builds; both hosts run counter (click → set → derived label).

## Verification
- Every step: focused `-Fast`, then optimized with lifetime checks on, then `check-portable`. New guards shown failing
  on old code.
- Phase end: frozen suites, `build-prototype --headless --hidden-verify`, DLL + both hosts.
- Measured, not claimed: FFI crossings per click and per scroll frame, `ui_post` wake latency.

## Risks
- C3 toolchain DLL export with C3 runtime/allocator inside: step 1 spike; fallback static link + import shim.
- Tree capacity (64 nodes, 4 KiB text) blocks FW-F → engine-side fix scheduled before FW-D.
- Generator drift: one metadata schema + goldens per generator.
- GC host holding callbacks past close: drop-at-close + `APP_CLOSED`.

## Open calls (defaults taken)
- D1: prefix `ui_` / `Ui` / `UI_`, DLL `gpui_c3_ui.dll`; rename when product name lands.
- D2: handle split kind 8 / gen 24 / index 32; retire at max generation.
- D3: one app per process in v1; multi-app later via APP field.
- D4: callback ownership transfers only on OK.
- D5: copy-out reads only in v1; epoch views later behind capability bit.
- D6: `@bind` default `queue`, latest wins; `reject` opt-in.
- D7: failing callback discards its staged writes.
- D8: key types i64 + string; engine-owned list cap 65,536; virtual cap 2^31−1.
- D9: plugins statically registered by host; engine never loads a library named by a bundle; v1 behavior-only.
- D10: 64-bit FNV-1a over canonical JSON; mismatch detection, not authentication.
- D11: hand-written header is ground truth; C3 mirror + facts generated via clang AST.
- D12: C++17 `ui::Result<T>`; no exceptions required; trampolines catch.
- D13: both blocking `app_run` and host-driven `app_pump`.
- D14: `ui_post` shares App wake signal (Win32 wait takes one HANDLE); second handle only if measured costly.
- D15: records flattened into field slots in v1.
- D16: larger `struct_size` accepted, tail ignored; new fields zero-safe or capability-gated.
