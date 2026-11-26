# Root context semantic review

**Historical baseline at T147.** T151/T153/T154 subsequently closed existing-reservation builders, common background adapters, queued creation observers and associated-window constructor fallback. All 16 root-context operations now have scoped adapted implementations; see [T151](validation-history.md#validation-t151), [T153](validation-history.md#validation-t153), [T154](validation-history.md#validation-t154) and the current global ledger. These operation labels are not full GPUI API coverage.

**Earlier implementation update.** T148/T150 subsequently implemented the five visual operations and notifying mutable borrow. See [visual evidence](validation-history.md#validation-t148), [borrow evidence](validation-history.md#validation-t150) and the current global method ledger; the original proposals below retain the starting gap analysis.

Reviewed 2026-11-11 against Zed GPUI `f0d896f2c18a543335eb155f729d36b624695591`. All **11 AppContext methods and 5 VisualContext methods** in gpui.rs are covered. Associated Result is metadata, not a method. BorrowAppContext, Reservation.entity_id, concrete App/Window breadth and derive expansion are excluded.

The [JSON review](context-parity-review.json) records every exact inventory ID, signature/declaration, pinned source identity, C3 implementation/evidence and specific remaining behavior. Five pinned source cache files were SHA256-checked against the manifest. T147 merges these operation-specific proposals into the global method map after validation. Fixed progress scores are unchanged.

## Current-source reconciliation (2026-11-13)

The sixteen records and CP1-CP7 proposals below remain the **historical T147 baseline**, including their original local hashes and gap wording. The implementation updates above close those root-operation proposals. This addendum reviews selected concrete context services without adding them to that sixteen-method count. It preserves the pinned commit and checks the five original pinned hashes plus `app/context.rs` against the source manifest; the JSON records the additional source identity and separate current hashes.

| Operation | Current implementation and limits |
|---|---|
| Context window observation | `window_observation`, `window_subscription` and `window_global_observation` provide checked typed adapters. Entity/event observers follow the target's current Window; globals bind the registration visual origin. Ordered pending activation, weak targets and expiring scopes exist. Bounds/activation and visibility/appearance/display/button-layout adapters provide copied notices with immediate registration and explicit flush delivery. |
| UI-only fixed `Window::observe/subscribe` | `ui::window_observation` and `ui::window_subscription` bind the registration `VisualOrigin` rather than the source's current Window. Root replacement preserves that Window identity; delivery resolves its current root type. Sources are weak between callbacks and temporarily upgraded for delivery. Unavailable/busy fixed Windows cancel registration; Window removal eagerly cancels matching observers, and source retirement cancels pending/active observers. Checked capture/Window/event scopes expire; explicit adopt/clone/release controls capture ownership. |
| Window/App and Context release observation | `release_observation::observe_in/on_release_in` and `window_release_observation::observe_release_in` bind a checked registration Window. They reserve dying-state/effect capacity before capture transfer and deliver actual retired state through checked read/clone/take/adopt operations before disposal. Unavailable Window routes can skip callbacks. |
| UI-only `App.windows/window_count` | `src/ui/window/app_windows.c3` enumerates all registered retained Window registries into caller storage, preflighting capacity/authority/current root types before writes. Handles are copied and nonowning. Registry-registration slot then Window-slot order is deterministic; screen/z-order and native platform-window enumeration are outside this adapter. `window_count` is a C3 helper. |
| `Context.processor` adapter | `ui::processor` retains an arbitrary target and forwards typed events/results with the caller's checked Window/App. Capture/target/result ownership is explicit. An address-stable main-thread Registry is required; registry-wide BUSY rejects nested invocation/admission even for distinct processors in one registry, stricter than pinned GPUI. |

Pinned evidence is `app/context.rs:255-263,312-481,679-705`, `app.rs:1581-1586` and `window.rs:2831-2914`. The fixed UI adapters now implement the selected `Window::observe/subscribe` registration-window behavior, separately from the target-current-window Context adapters. Eager cleanup on Window removal is an explicit C3 adaptation to pinned cancellation on attempted delivery. Fallible callback faults propagate through `App.flush` after scope cleanup and preserve registrations unless cancelled; source callbacks have no corresponding fallible return. Complete concrete Window/global convenience breadth remains unreviewed here.

`tests/unit/window_observations.c3` and `tests/unit/window_lifecycle.c3` supply source-reviewed activation/routing/release tests; existing execution is recorded in [T183/T185 integration](validation-history.md#validation-t178-t187), not rerun by this review. `build/app-windows-focused.log` and `build/context-processor-focused.log` record passing live-source portable **O0, --safe=yes** focused runs of `tests/focused/app_windows.c3` and `tests/focused/context_processor.c3`. Their unit tests cover cross-registry snapshots, atomic failure, stale authority, strong arbitrary targets, typed results, caller Windows, explicit capture/result cleanup and callback faults. Full optimized frozen integration for these new adapters remains pending.

`build/fixed-window-observations-focused.log` records a passing live-source **native checked O0, --safe=yes** focused entry, exercising retained CPU Windows rather than native Window behavior. `tests/unit/fixed_window_observations.c3` covers ordered activation, fixed A versus source-current B, root-type replacement, scope expiry, ownership, callback fault cleanup, busy/unavailable cancellation, source/Window retirement and generation/observer-slot reuse. `build/fixed_window_observer_copy.c3.log` and `build/fixed_window_subscription_copy.c3.log` record the intended disposable-capture compile rejections requiring `adopt` or `clone_owned`. Both suite runners include these tests; optimized frozen integration for this addition remains pending. This review inspected source and recorded logs without rerunning runtime tests.

Explicit `App.flush`, bounded capacities and checked main-thread ownership remain adaptations. Event/result assignment does not synthesize retain or transfer. CORE-09/CORE-10 whole criteria remain unearned; this reconciliation changes no ledger, denominator or score and implies no broad/native qualification.

## Proposal meanings

**Adapted** means the concrete scoped operation exists with explicit C3 conventions and evidence. **Partial** means an engine exists but a named behavior or integrated operation remains. **Missing** means the distinct behavior is absent. None means whole GPUI parity or broad qualification. These sixteen methods are not a completeness denominator.

Explicit clone/take/release, typed stores, weak upgrades, finite capacities/faults, scoped access and caller result variables are deliberate C3 conventions. Assignment does not retain. Rust direct references and associated Result types need not be copied literally. C3 App.flush/pumping is explicit; source App.update drains effects at its outer boundary. This timing adaptation remains visible. Checked origin.app() does not imply a durable async context.

## Inventory

| Exact inventory ID | Proposal | Work |
|---|---|---|
| `crates/gpui/src/gpui.rs::AppContext::method::new` | partial | CP7, CP4 |
| `crates/gpui/src/gpui.rs::AppContext::method::reserve_entity` | adapted | Scoped operation present |
| `crates/gpui/src/gpui.rs::AppContext::method::insert_entity` | partial | CP1, CP4 |
| `crates/gpui/src/gpui.rs::AppContext::method::update_entity` | adapted | Scoped operation present |
| `crates/gpui/src/gpui.rs::AppContext::method::as_mut` | missing | CP2 |
| `crates/gpui/src/gpui.rs::AppContext::method::read_entity` | adapted | Scoped operation present |
| `crates/gpui/src/gpui.rs::AppContext::method::update_window` | adapted | Scoped operation present |
| `crates/gpui/src/gpui.rs::AppContext::method::with_window` | adapted | CP7 |
| `crates/gpui/src/gpui.rs::AppContext::method::read_window` | adapted | Scoped operation present |
| `crates/gpui/src/gpui.rs::AppContext::method::background_spawn` | partial | CP3 |
| `crates/gpui/src/gpui.rs::AppContext::method::read_global` | adapted | Scoped operation present |
| `crates/gpui/src/gpui.rs::VisualContext::method::window_handle` | partial | CP4 |
| `crates/gpui/src/gpui.rs::VisualContext::method::update_window_entity` | partial | CP5 |
| `crates/gpui/src/gpui.rs::VisualContext::method::new_window_entity` | partial | CP4 |
| `crates/gpui/src/gpui.rs::VisualContext::method::replace_root_view` | partial | CP4 |
| `crates/gpui/src/gpui.rs::VisualContext::method::focus` | partial | CP6 |

## Per-operation semantic evidence

### AppContext::new

**Pinned behavior:** Reserve identity, construct under self-aware Context, enqueue EntityCreated with active window, insert, and process creation effects at outer update boundary. That effect seeds current window and invokes typed creation observers.

**Pinned implementation:** `crates/gpui/src/app.rs:3343`: reserve/build/enqueue/insert; `crates/gpui/src/app.rs:2303`: creation effect seeds route and calls observers; `crates/gpui/src/app/async_context.rs:397`: AsyncWindowContext attempts associated-window creation then App-only fallback.

**Actual C3:** `src/core/context_facade.c3:38`: plain new and explicit adopt; `src/core/context_facade.c3:69`: @new owns private reservation and self-aware builder; `src/core/entity.c3:316`: checked BUILDING scope and publication; `src/core/current_window.c3:66`: synchronous seed admission.

**Intentional adaptation:** Candidate pointer/explicit adoption replace builder return ownership. Unconsumed private reservation cancels on fault and ordinary early return. Failed publication leaves candidate, including explicit callback edits, with caller.

**Remaining:** General queued EntityCreated observers/order are absent. T146 synchronous creation/insertion seed is an explicit adaptation, not source effect timing. App.flush/pumping is explicit rather than automatic outermost update draining. No durable AsyncWindowContext exists. Future associated weak origins must decide source new's associated-window attempt and App-only fallback; origin.app() alone does not implement that origin-specific behavior.

**Evidence:** `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here; `tests/unit/current_window.c3:88`: source-reviewed latest-render/closure/retirement, nested publication, capacity/transfer and route-stack tests; `docs/current-window.md:1`: synchronous seed adaptation; final recorded execution is in validation-history.md#validation-t146 (not rerun here).

### AppContext::reserve_entity

**Pinned behavior:** Reserve a typed slot before state construction, expose future stable identity, later consume reservation by insertion.

**Pinned implementation:** `crates/gpui/src/app.rs:3359`: typed slot reservation.

**Actual C3:** `src/core/context_facade.c3:44`: checked common origin/store; `src/core/entity.c3:264`: RESERVED state, stable id, explicit take/cancel.

**Intentional adaptation:** Explicit cancellation/checks replace implicit Rust slot drop. Caller cleans reservation; fixed capacity/faults are deliberate.

**Remaining:** No additional operation gap identified in the documented scoped C3 profile; shared scheduling and ownership adaptations still apply.

**Evidence:** `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here; `tests/unit/reservations.c3:20`: identity, cancellation, unfinished access, cyclic construction and capacity.

### AppContext::insert_entity

**Pinned behavior:** Consume existing reservation, run self-aware builder and publish same identity. Unlike new, App.insert_entity does not enqueue EntityCreated.

**Pinned implementation:** `crates/gpui/src/app.rs:3363`: builder then insert; no EntityCreated; `crates/gpui/src/app/async_context.rs:422`: associated-window attempt then App-only fallback in async window context.

**Actual C3:** `src/core/context_facade.c3:50`: common prebuilt plain state insertion; `src/core/context_facade.c3:62`: common owned insert_adopt; `src/core/entity.c3:350`: Reservation.@construct builder primitive.

**Intentional adaptation:** Explicit reservation/source pointers replace value moves. Caller reservation survives failed builder, unlike @new private cancellation. T146 seeds insertion synchronously in active window.

**Remaining:** No common-origin builder adapter for existing caller reservation, despite lower-level construction primitive. Define fault/ordinary-return/publication cleanup retaining caller reservation/source. Do not add a fictitious source creation-observer effect to insertion. Future durable visual origins need source associated-window attempt/fallback policy; common origin.app() alone does not provide it.

**Evidence:** `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here; `tests/unit/reservations.c3:77`: failed builder restores caller reservation and candidate ownership.

### AppContext::update_entity

**Pinned behavior:** Lease arbitrary typed state exclusively, call mutable value plus self-aware Context, return result and end lease within an update cycle. This method itself does not automatically notify.

**Pinned implementation:** `crates/gpui/src/app.rs:3378`: typed callback; `crates/gpui/src/app.rs:3315`: exclusive lease inside update cycle.

**Actual C3:** `src/core/context_facade.c3:88`: checked common @update_entity; `src/core/entity.c3:151`: pin/dependency recording/exclusive conflicts; `src/core/entity.c3:200`: explicit notify; set/adopt preflight effects before writes; `src/core/entity.c3:242`: scope and pin cleanup.

**Intentional adaptation:** Checked read/set/adopt/resource methods replace escaping mutable reference; caller output variables replace R. Admitted writes/effects survive callback faults. Explicit flush replaces automatic outer-update draining.

**Remaining:** No additional operation gap identified in the documented scoped C3 profile; shared scheduling and ownership adaptations still apply.

**Evidence:** `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here.

### AppContext::as_mut

**Pinned behavior:** Synchronous App creates GpuiBorrow: clone/pin entity, start update and exclusive lease; Drop always notifies, ends lease, finishes update. Async App contexts explicitly panic for as_mut.

**Pinned implementation:** `crates/gpui/src/app.rs:3395`: borrow constructor; `crates/gpui/src/app.rs:3632`: lease-owning borrow; Drop at3674 always notifies; `crates/gpui/src/app/async_context.rs:70`: async origin explicitly rejects as_mut.

**Actual C3:** `src/core/entity.c3:242`: exclusive scoped update substrate; `src/core/entity.c3:200`: explicit fallible notification; not guaranteed at update exit.

**Intentional adaptation:** Scoped @as_mut is a valid C3 adaptation; implicit destructor/escaping Rust borrow are not required. Source itself does not support every async origin.

**Remaining:** No common operation guarantees one exit notification even for otherwise unmodified mutable borrow. @update_entity is not equivalent. Preflight revision/notification capacity before mutable access so cleanup cannot fail after body edits. Release exclusive state/pins before observer delivery. Specify resource access and effect timing; test unchanged state, ordinary return/fault, capacity, saved-scope expiry and reentrant observers.

**Evidence:** `tests/unit/context_facade.c3:180`: existing fault cleanup is substrate evidence only; `tests/unit/entity_resources.c3:163`: notification preflight substrate.

### AppContext::read_entity

**Pinned behavior:** Read checked typed entity immutably, invoke callback with value and App, do not transfer stored state owner.

**Pinned implementation:** `crates/gpui/src/app.rs:3403`: entities.read and callback.

**Actual C3:** `src/core/context_facade.c3:83`: common checked reader; `src/core/entity.c3:235`: pinned readonly scope; `src/core/entity.c3:190`: plain read rejects disposable state; explicit clone_owned; `src/core/entity.c3:196`: checked App accessor.

**Intentional adaptation:** Readonly Context/resource operations replace &T; output variables replace R. Resources require explicit operations/clone; readonly target does not freeze unrelated App state.

**Remaining:** No additional operation gap identified in the documented scoped C3 profile; shared scheduling and ownership adaptations still apply.

**Evidence:** `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here; `tests/unit/entity_resources.c3:59`: owned-state cloning and reader constraints.

### AppContext::update_window

**Pinned behavior:** Resolve explicit erased identity, enter exclusive window update stack, pass cloned erased root plus mutable Window/App; unavailable target is an error.

**Pinned implementation:** `crates/gpui/src/app.rs:3411`: explicit handle dispatch; `crates/gpui/src/app.rs:2361`: window dispatch.

**Actual C3:** `src/ui/window/app_context.c3:9`: checked origin and erased target; `src/ui/window/context.c3:5`: identity/exclusive scope, active route push and serial expiry; `src/ui/window/context.c3:32`: checked App/root_clone inside body.

**Intentional adaptation:** Checked Context replaces three arguments; root clones on explicit request. Output variables replace R. Same-window busy faults and cross-window nesting are explicit.

**Remaining:** No additional operation gap identified in the documented scoped C3 profile; shared scheduling and ownership adaptations still apply.

**Evidence:** `tests/unit/context_facade.c3:264`: five-origin erased update/typed read, cleanup, identity/type/root replacement and dependencies; `docs/validation-history.md#validation-t142`: recorded immutable-input focused checked/optimized and integrated four-mode passes; not rerun here.

### AppContext::with_window

**Pinned behavior:** Use direct entity current-window map (latest render reference, otherwise creation seed), returning None for absent/closed/stacked route. No dependency-list scan or older-window fallback.

**Pinned implementation:** `crates/gpui/src/app.rs:2336`: direct lookup and unavailable-to-None; `crates/gpui/src/app.rs:3418`: AppContext delegation.

**Actual C3:** `src/ui/window/app_context.c3:25`: bool? checked scope; `src/core/current_window.c3:57`: direct App map; `src/core/current_window.c3:118`: preflight before frame commit; publish after commit; `src/ui/window/current_window.c3:6`: registry/slot/generation and busy checks.

**Intentional adaptation:** bool? separates presence from faults. Seed is synchronous and includes insertion; independently published entity may keep seed after enclosing render fails. Render route changes are transactional.

**Remaining:** No further operation gap identified in explicit T146 contract; final focused/integrated execution evidence is recorded in validation-history.md#validation-t146 (not rerun here). Source queued creation-observer/order remains CP7, not an absent lookup engine.

**Evidence:** `tests/unit/current_window.c3:88`: source-reviewed latest-render/closure/retirement, nested publication, capacity/transfer and route-stack tests; `docs/current-window.md:1`: synchronous seed adaptation; final recorded execution is in validation-history.md#validation-t146 (not rerun here).

### AppContext::read_window

**Pinned behavior:** Validate live typed window, clone/downcast current root, call owned typed Entity plus immutable App. Error if closed/type changed; reject stacked window.

**Pinned implementation:** `crates/gpui/src/app.rs:3426`: lookup, root downcast, callback-owned entity.

**Actual C3:** `src/ui/window/app_context.c3:16`: common typed read; `src/ui/window/typed.c3:8`: handle/current-root type validation; `src/ui/window/typed.c3:30`: temporary root clone and readonly entity scope; `src/core/entity.c3:197`: body can explicitly clone owned Entity.

**Intentional adaptation:** Readonly scoped Context replaces callback-owned parameter; request explicit Entity clone if owner must escape. Output variables replace R. This is ownership convention, not missing root lookup.

**Remaining:** No additional operation gap identified in the documented scoped C3 profile; shared scheduling and ownership adaptations still apply.

**Evidence:** `tests/unit/context_facade.c3:264`: five-origin erased update/typed read, cleanup, identity/type/root replacement and dependencies; `docs/validation-history.md#validation-t142`: recorded immutable-input focused checked/optimized and integrated four-mode passes; not rerun here.

### AppContext::background_spawn

**Pinned behavior:** Spawn Send + static Future on real background executor; return Task of Send + static result. Distinct from main-thread future polling.

**Pinned implementation:** `crates/gpui/src/app.rs:3449`: background executor spawn.

**Actual C3:** `src/core/background_values.c3:38`: actual worker admission/publication and explicit input transfer; `src/core/background_values.c3:81`: adopt/adopt_future and spawn/spawn_future; `src/core/task_values.c3:23`: typed Task/status/result/cancel/ownership; `src/core/future.c3:18`: separate main-thread path, not equivalent.

**Intentional adaptation:** Explicit transferred CPU state with RunFn/PollFn replaces Rust Future closure. C3 does not prove Send or moves; synchronization does not make arbitrary captures safe across threads.

**Remaining:** Real executor exists; checked common-origin background_spawn/adopt_future entry is absent. Validate origin before transfer, preserve input on failed admission, retain Task result/cancel cleanup and forward to real background, never gpui::future.

**Evidence:** `tests/unit/background.c3:105`: real worker completion/ownership/capacity; `tests/unit/background_futures.c3:25`: resumable worker polls and weak wakes; `docs/validation-history.md#validation-t58`: recorded worker execution and Send limits; `docs/validation-history.md#validation-t59`: recorded resumable checked/optimized evidence.

### AppContext::read_global

**Pinned behavior:** Look up registered typed Global and call immutable value plus App. Missing global fails; no default construction.

**Pinned implementation:** `crates/gpui/src/app.rs:3456`: typed lookup/callback.

**Actual C3:** `src/core/context_facade.c3:93`: checked common global reader; `src/core/global_values.c3:63`: plain read or explicit clone_owned; `src/core/global_values.c3:88`: readonly guard/deferred cleanup.

**Intentional adaptation:** Typed Context/resource clone replaces &G; missing is a checked fault. Output variables replace R; no implicit insertion.

**Remaining:** No additional operation gap identified in the documented scoped C3 profile; shared scheduling and ownership adaptations still apply.

**Evidence:** `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here; `tests/unit/globals.c3:31`: missing/value/borrow/ownership cases.

### VisualContext::window_handle

**Pinned behavior:** Return weak erased identity of associated window, distinct from target entity current-window lookup.

**Pinned implementation:** `crates/gpui/src/app/async_context.rs:513`: returns self.window; `crates/gpui/src/app/test_context.rs:1221`: same associated identity.

**Actual C3:** `src/ui/window/registry.c3:36`: Context already contains associated handle; `src/ui/window/typed.c3:18`: typed erase copies identity; `src/ui/window/context.c3:14`: checked active Context validation.

**Intentional adaptation:** Associated identity exists; method-name difference alone is no absence. Checked accessor may strengthen stale-scope policy. Durable origin should remain checked weak identity.

**Remaining:** No common validated visual origin/accessor. Copying public Context.handle does not validate original scope, although later handle use checks window. Define scoped versus durable origin, App identity, expiration and unavailable policy.

**Evidence:** `tests/unit/context_facade.c3:264`: five-origin erased update/typed read, cleanup, identity/type/root replacement and dependencies; `docs/validation-history.md#validation-t142`: recorded immutable-input focused checked/optimized and integrated four-mode passes; not rerun here.

### VisualContext::update_window_entity

**Pinned behavior:** Clone arbitrary target, find target CURRENT window and update it with mutable Window plus self-aware Context. Async result errors for unavailable current route; visual test context expects success. Associated origin window is not routing target.

**Pinned implementation:** `crates/gpui/src/app/async_context.rs:526`: target-current-window clone/update; missing error; `crates/gpui/src/app/test_context.rs:1236`: same routing; infallible test result.

**Actual C3:** `src/ui/window/app_context.c3:25`: target-current scope substrate; `src/core/context_facade.c3:88`: arbitrary entity update substrate; `src/ui/window/typed.c3:36`: typed WindowHandle update is root-only, not this operation.

**Intentional adaptation:** Composed checked scopes/output variables replace Rust callback and Result<R>. Target pin covers callback and cleanup.

**Remaining:** No single adapter composes target route and arbitrary exclusive entity update; existing pieces do not yet earn integrated operation credit. Associated A with target-current B must choose B even when target is not B root. Absent/closed/busy current route runs no body and uses explicit missing policy.

**Evidence:** `tests/unit/current_window.c3:88`: source-reviewed latest-render/closure/retirement, nested publication, capacity/transfer and route-stack tests; `docs/current-window.md:1`: synchronous seed adaptation; final recorded execution is in validation-history.md#validation-t146 (not rerun here); `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here.

### VisualContext::new_window_entity

**Pinned behavior:** Enter ASSOCIATED window; call App.new builder with same Window and self-aware entity Context; return independently owned Entity.

**Pinned implementation:** `crates/gpui/src/app/async_context.rs:517`: associated window and self-aware new; `crates/gpui/src/app/test_context.rs:1225`: same operation, test result convention.

**Actual C3:** `src/ui/window/context.c3:26`: associated scope substrate; `src/core/context_facade.c3:69`: self-aware @new can compose inside scope; `src/core/entity.c3:350`: construction/publication primitive.

**Intentional adaptation:** Explicit candidate adoption replaces builder return ownership. Live scoped origin needs checked scope reuse, not recursive same-window entry.

**Remaining:** No common visual builder combines association, construction identity, publication, returned owner and exit cleanup. Validate window before reservation/body/transfer; define live scope reuse and weak-origin checks without false busy rejection.

**Evidence:** `tests/unit/context_facade.c3:50`: five origins, forwarding/provenance, construction, cleanup/capacity and dependency capture; `docs/validation-history.md#validation-t137`: recorded focused plus frozen native/portable checked and optimized passes; not rerun here; `tests/unit/context_facade.c3:264`: five-origin erased update/typed read, cleanup, identity/type/root replacement and dependencies; `docs/validation-history.md#validation-t142`: recorded immutable-input focused checked/optimized and integrated four-mode passes; not rerun here.

### VisualContext::replace_root_view

**Pinned behavior:** Enter ASSOCIATED window; construct Render entity with Window and self-aware Context; clone into root, refresh and return independent owned Entity.

**Pinned implementation:** `crates/gpui/src/app/async_context.rs:539`: associated replacement; `crates/gpui/src/window.rs:2561`: construct/clone/install/refresh/return.

**Actual C3:** `src/ui/window/registry.c3:128`: prebuilt AnyView replacement validates before take and retires old root; `src/ui/view/view.c3:1`: typed view/entity ownership; `src/core/context_facade.c3:69`: self-aware construction substrate.

**Intentional adaptation:** Typed render registration replaces Rust Render; explicit owner handoff replaces implicit clone/drop. Prebuilt replacement is useful partial behavior.

**Remaining:** No window-aware builder replacement returning new Entity. Existing replacement rejects Access.UPDATE, so ordinary nested call cannot implement source. Need checked in-scope admission/install, validation before builder, prior root preserved on builder/admission failure and distinct installed/result owners.

**Evidence:** `tests/unit/windows.c3:163`: prebuilt replacement ownership/type; `tests/unit/context_facade.c3:338`: typed root replacement access; `docs/validation-history.md#validation-t142`: recorded root access, not builder replacement evidence.

### VisualContext::focus

**Pinned behavior:** Enter ASSOCIATED window, read entity Focusable, extract owned focus_handle(App), request focus in that window. Do not route by entity current window.

**Pinned implementation:** `crates/gpui/src/app/async_context.rs:551`: associated read/extract/focus; `crates/gpui/src/window.rs:713`: Focusable extraction contract.

**Actual C3:** `src/core/focus_values.c3:1`: owned FocusHandle/WeakFocusHandle registry; `src/ui/elements/owned_focus.c3:9`: explicit Tree focus request/logical unbound identity; `src/ui/elements/focus_tracking.c3:1`: binding/remount/trap gates.

**Intentional adaptation:** Typed extractor or scoped macro replaces Focusable; explicit cloned owner or checked weak upgrade must cross read scope, then release. Destination retained Tree focus is not OS focus.

**Remaining:** No entity extraction convention and associated-window adapter. Direct FocusHandle.focus(Tree*) is substrate. Define extractor ownership to avoid releasing a copied owner alias. Preserve readonly guard cleanup, same-App/trap checks, associated A versus current B, unbound/remount and disabled/clipped behavior.

**Evidence:** `tests/unit/owned_focus.c3:1`: lease/ownership/origin guards; `tests/unit/tracked_focus.c3:1`: unbound/remount/multiTree/traps/rollback; `docs/validation-history.md#validation-t143`: recorded four focused/integrated modes; common visual forwarding remains.

## Distinctions that change implementation

- App.new queues EntityCreated; App.insert_entity does not. T146 synchronous creation/insertion seeds are explicit adaptation, not queued observer ordering.
- update_entity does not automatically notify; as_mut/GpuiBorrow drop always does. Guaranteed exit notify needs admission before mutable access, not a fallible defer after arbitrary body edits. Source async origins themselves reject as_mut.
- Visual update_window_entity routes by TARGET current window. The origin associated window A can update target in B. new_window_entity, replace_root_view and focus instead use A. Root-only typed window update is not arbitrary entity update.
- Source AsyncWindowContext AppContext.new/insert first attempt associated window, then fall back to App-only if unavailable. C3 has no such durable origin; origin.app() forwarding does not implement that policy automatically. Explicit new_window_entity instead requires its associated window.
- Existing prebuilt root replacement rejects Access.UPDATE. A builder replacement needs an in-scope install path and independent root/result ownership.
- Owned focus exists; entity projection/extraction plus associated-window request remains. Avoid releasing a copied owner alias. A weak projection plus temporary upgrade is one explicit C3 option.
- Actual worker execution already exists. A common background adapter must use it, not main-thread gpui::future. Explicit CPU state does not prove Send.

## Coherent remaining work

Packages differ in engineering risk and intentionally share foundations. These are follow-up proposals, not code edits authorized by this review.

### CP1: Common existing-reservation builder insertion

Handwritten origin-aware builder over Reservation.@construct. Caller reservation survives failure; @new keeps private cancellation.

**Dependencies:** Existing checked engine only.

**Proposed file ownership:** `src/core/context_facade.c3`, `tests/unit/context_facade.c3`.

**Acceptance:** five origins/evaluate once; stale/foreign/capacity before body/transfer; fault/ordinary-return guard cleanup; success identity/source/reservation transfer.

### CP2: Scoped notifying mutable borrow

Common scoped @as_mut with exactly one exit notify, explicit typed resource access/origin support.

**Dependencies:** Existing checked engine only.

**Proposed file ownership:** `src/core/entity.c3`, `src/core/context_facade.c3`, `src/core/app.c3`, `tests/unit/context_facade.c3`.

**Acceptance:** unchanged state still notifies; notification/revision authority preflight; release exclusive state and pins before observer delivery; fault/ordinary return/conflicting nesting/expired scope.

### CP3: Common-origin real background spawning

Origin-aware entry to actual background adopt/adopt_future and copy-safe spawn returning existing typed Task.

**Dependencies:** Existing checked engine only.

**Proposed file ownership:** `src/core/context_facade.c3`, `src/core/background_values.c3`, `tests/unit/context_facade.c3`, `tests/unit/background.c3`.

**Acceptance:** origin evaluated once before transfer; actual worker, not main poll; failed admission keeps input; cancel/result cleanup and disposable-copy rejection; no Send claim.

### CP4: Associated-window visual origins and builders

Checked associated origin/accessor plus new_window_entity and in-scope builder root install. Origin-specific AppContext new/insert fallback requires explicit decision.

**Dependencies:** Existing checked engine only.

**Proposed file ownership:** `src/ui/window/app_context.c3`, `src/ui/window/context.c3`, `src/ui/window/registry.c3`, `src/ui/window/typed.c3`, `tests/unit/context_facade.c3`, `tests/unit/windows.c3`.

**Acceptance:** weak/scoped App+registry+window identity policy; validate associated window before builder/transfer; reuse live checked scope; cross-window restores stack; failure keeps old root and caller state; installed/result distinct leases; source async AppContext fallback adaptation explicit.

### CP5: Current-window arbitrary entity visual update

Validate visual origin then route by arbitrary target current window and pin/update entity with both scopes.

**Dependencies:** T146 final source-stable evidence, CP4 origin contract

**Proposed file ownership:** `src/ui/window/app_context.c3`, `tests/unit/context_facade.c3`, `tests/unit/current_window.c3`.

**Acceptance:** associated A and current B chooses B; non-root entity supported; no body on absent/closed/busy route; no fallback; fault/return cleans pins/scopes/route stack.

### CP6: Focusable extraction and associated-window request

Define typed entity focus projection/extractor then apply checked owner to associated retained Tree.

**Dependencies:** CP4 origin contract, T143 delivered focus engine

**Proposed file ownership:** `src/ui/window/app_context.c3`, `src/ui/elements/owned_focus.c3`, `tests/unit/context_facade.c3`, `tests/unit/tracked_focus.c3`.

**Acceptance:** associated A wins over current B; explicit clone/release or checked weak upgrade, no alias release; same-App/stale/trap rejection preserves focus; unbound/remount and disabled/clipped behavior preserved.

### CP7: Creation observers and update-effect boundary decision

Source-backed EntityCreated observer/order implementation; decide explicit flush and synchronous seed conventions without silent change.

**Dependencies:** Existing checked engine only.

**Proposed file ownership:** `src/core/app.c3`, `src/core/entity.c3`, `src/core/current_window.c3`, `tests/unit/context_facade.c3`, `tests/unit/current_window.c3`.

**Acceptance:** new observers see proper creation window; insert does not gain fictitious source observer effect; deterministic nesting/observer-created entities; queue admission before owner publication; T146 enclosing-render rollback convention explicit.

Use dependency/acceptance packages, not equal method counts or elapsed-time extrapolation. CP1/CP3 bounded adapters; CP2 guaranteed cleanup/admission; CP4 window/root lifecycle; CP5/CP6 reuse CP4 and delivered engines; CP7 shared effect/observer design. No hours or percentage inferred.

## Evidence and limits

T137/T142 [entity/global/construction](validation-history.md#validation-t137) and [window target](validation-history.md#validation-t142) records describe focused and frozen native/portable checked and optimized passes. T143 [focus evidence](validation-history.md#validation-t143) records four focused/integrated modes. Background [T58](validation-history.md#validation-t58)/[T59](validation-history.md#validation-t59) records actual workers. This review did not rerun those suites. T146 [final evidence](validation-history.md#validation-t146) records immutable-input focused checked/optimized passes and the 553-input native/portable checked/optimized wave, all 64 tooling tests and all 58 compiler rejections. Commits 1996fe9/9b1fb9c contain that integration. This review did not rerun it. JSON records local implementation/evidence hashes for this review snapshot.

The narrow T146 adversarial review found no unresolved defect after the implementation worker fixed its runtime-discovered publication defer bug: successful publication cleared reservation before a deferred expression reread reservation.store.app. The fix captures a stable App pointer. This review did not discover that bug and does not claim an exhaustive independent lifecycle proof.

No native window/input/GPU, broad platform/performance/IME/accessibility or cross-platform qualification is inferred. Runtime checks do not establish memory safety, implicit moves, Arc semantics or OS isolation.

Root already updated docs/app-context-facade.md and grouped CTX-03 in docs/api-audit.json after final T146 validation. Global reviewed records should carry specific operation gaps rather than unrelated breadth on every method. No global map or progress score changed here.




T147 integration verified all 16 unique eligible inventory IDs, the five pinned source hashes and every mapped implementation/evidence path. The generated global method ledger now includes 34 reviewed items; these are not a completeness denominator.
