# T55: typed deferred app/entity work

Executed headlessly on Windows x64, 2026-11-10. This implements one-shot deferred
callbacks with explicit captures and cancellation; task executors, futures,
timers and cross-thread handoff remain incomplete.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially, without native
platform, DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes generated
ABI/data checks, five tooling tests, private native fake adapters, both optimized
C3 modes and twelve intended compile-time rejections. Final application/check
binaries are rebuilt with compiler checks enabled. The counter builds with
deferred metrics initialization through a weak target context.

No real window/input/clipboard or GPU presentation is used. New live review and
broad IME/accessibility/performance/platform qualification remain unexecuted.

## Executed cases

`tests/unit/deferred.c3` covers:

- Scheduling inside a checked writer scope, delivery after access ends, copied
  capture independence and checked weak target updates.
- PENDING/RUNNING/COMPLETE/CANCELLED/FAILED status, thread/closed-app rejection,
  wrong typed payload views and expiry before/after callback delivery.
- Slot reuse with stale status rejection and cancellation clearing only the old
  caller handle; replacement work remains pending. Detach preserves queued work.
- Callback faults retaining terminal error status while the remaining FIFO batch
  executes; callback-generated work waiting for the next flush.
- Recursive flush/discard rejection and running self cancellation retaining the
  payload until return. Already performed writes are not rolled back.
- Resource adoption clearing its source, explicit scoped clone ownership, exact
  disposal on callback/cancel/target retirement/shutdown, expired views before
  capture cleanup and rejection of app work creation during cleanup.
- Running resource capture alias adoption rejecting before a second task can
  clear the installed payload.
- Weak target retirement/reuse without redirected delivery. Failed reserved
  construction followed by cancellation skips its future target callback,
  reports CANCELLED and disposes the owned capture.
- Interleaved global/deferred/entity/deferred FIFO order and explicit deferred
  discard preserving the remaining global/entity effect order.
- All 64 registrations occupied, failed owned-source admission, exhausted
  registration generations, and explicit discard releasing a captured entity
  before its dependent store/app can close.

Two new negative fixtures reject generic copying schedule and copying read of a
declared disposable capture. The ten existing ownership/raw-handle fixtures keep
their intended diagnostics. A review regression also fixes stale scoped cancel
after terminal slot reuse; cancellation now follows the existing Subscription
generation-skip policy. The cancelled-future status regression failed before the
adapter fix and passes in both final build modes.

## Scheduling and ownership policy

Deferred slots carry copied/explicitly adopted payloads and typed C3 callback
functions. App callbacks receive App* and a checked capture view; entity callbacks
add a temporary checked target update scope and retain only a weak target between
calls. A view is valid during delivery only, with app/type/generation checks in
optimized builds. It expires before payload cleanup. Resource clones are explicit;
assignment never retains a task, entity or capture resource.

The shared journal expands to 256 references for 64 each of entity/global/event/
deferred queues. The deferred registry itself has 64 total queued/running slots.
Cancelled queued markers retain their slot until flush/discard, while pending
capture ownership is disposed immediately. Running cancellation delays disposal
until return. Terminal metadata remains queryable only until slot reuse; it is
not a retained future result. Status/views reject stale generations, while cancel
safely ignores old generations and clears the caller.

Callbacks run synchronously in first-enqueue FIFO order outside access scopes.
Callback-generated work enters the next explicit flush batch. A callback fault
records FAILED, cleans the capture/guards and is returned after the rest of the
batch. If a running callback both cancels itself and faults, FAILED takes priority.
This batch policy differs from upstream's executor drain schedule.

App close checks external lifetimes, cancels deferred captures, discards event
payloads and clears globals. Captures explicitly owning app-dependent entities or
resources may require App.discard_deferred before their stores close. Disposers
remain synchronous non-fallible conventions; arbitrary nested ownership and
borrowed fields are not recursively validated. Tokens require app memory to stay
alive and address-stable on its owning thread. No memory-safety, implicit move,
automatic destructor, Arc or background execution guarantee is implied.

See [source mapping](port-map.md#t55-typed-deferred-app-and-entity-callbacks).
