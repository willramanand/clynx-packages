# T52: typed entity events and ordered app effects

Executed headlessly on Windows x64, 2026-11-10. This increment ports selected
typed emit/subscribe behavior and extends the shared app foundation. Full app,
executor, window callback and GPUI/Kit compatibility remain incomplete.

## Verification

`tools/check-portable.ps1` and its `-Unchecked` variant pass. The portable backend
links no Windows, DirectWrite or wgpu implementation. `tools/check.ps1 -Headless`
passes with five tooling tests, generated ABI/data checks, private native fake
adapters, checked and unchecked optimized C3 checks, and seven intended
compile-time rejections. Final native application/check binaries are rebuilt
with compiler checks enabled. No window, physical input, real clipboard or GPU
presentation is exercised. Broad IME/accessibility/performance/platform
qualification remains deferred.

The counter application builds with a second weak metrics subscription receiving
typed CounterChange events alongside its existing coalesced change observer.
Each action emits its copied event from the counter's checked writer scope.
The updated event count has not been reviewed in a live window.

## Executed behavior

`tests/unit/events.c3` covers:

- Multiple distinct same-type payloads, copied value independence, event type and
  emitter filtering, deferred delivery and skipped pre-registration emissions.
- Read-only/stale source-context rejection, wrong typed event views, expired
  copied views, and cleanup of target scopes/current-event/flush guards.
- Callback faults followed by remaining batch delivery, callback emission into
  the next flush, recursive flush/discard rejection and self cancellation.
- Cancellation/reuse during delivery, stale Subscription cancellation, weak
  target/emitter retirement and object reuse, including queued payload draining.
- FIFO global/event/entity/event order with notification coalescing at its first
  position; event discard preserving remaining global/entity order.
- Adopt clearing its source without retain, explicit resource clones, exact
  disposal after delivery/discard/shutdown, expired views before payload cleanup,
  and cleanup rejecting recursive app operations.
- Full event queue, preserved owned source/serial on rejection, serial exhaustion,
  delivery-generation exhaustion and malformed-journal rejection before drain.
- Self subscriptions updating their single checked context and emitting deferred
  follow-up events; explicit owned entity payloads preserving store/app lifetime
  checks until discard releases their ownership.
- Registration order after lower slot reuse, shared 64-subscription capacity,
  null callback rejection and exhausted registration-order admission.

Two new negative fixtures reject copying a disposable event into the queue and
copying one out of a delivery view. Existing entity/global/resource/typed raw
handle fixtures continue to produce their intended diagnostics. Resource tests
count explicit clone ownership and disposal; assignment never retains.

## Ordering and lifetime choices

Entity notifications, global notifications and distinct events now use a shared
192-entry FIFO journal referencing their separate bounded queues (64 each).
Changes of the same entity/global type coalesce without moving their position.
The full journal is checked before flush consumes queues. This supersedes T51's
grouped entity-before-global delivery order; T51's recorded historical run remains
the evidence for that earlier increment.

Flush snapshots all effects and observer generations/registration order. Work
created by callbacks is processed by the next explicit flush. This is the C3
batch policy, not upstream's drain-until-empty executor schedule. Subscriptions
record the emission serial at registration and cannot observe already emitted
events, matching the selected consequence of upstream deferred activation.
Entity/global observation retains its documented immediate registration policy.

Event delivery temporarily upgrades weak source and target endpoints and enters
a checked target update scope. Payload View tokens contain app identity and the
active event generation; they expire before the payload is disposed. Source and
target are not retained by the queued event/subscription. An explicitly adopted
payload can independently own entities/resources and must declare its cleanup.
This does not prove deep ownership, lifetime safety of arbitrary borrowed fields,
or cross-thread safety. All app operations retain main-thread checks.

Pending owned events can be discarded explicitly before closing their dependent
stores. App close keeps external-lifetime admission, discards remaining events
before globals, then retires subscriptions. Disposers are synchronous,
non-fallible typed conventions. Successful earlier state writes/emissions are
not rolled back when a subsequent independent operation fails.

Window-bound callbacks, arbitrary captured closures, executor scheduling,
app-level typed callback variants and broader subscription composition remain
open. [Source references](port-map.md#t52-typed-entity-events-and-effects) record
the pinned upstream behaviors and deliberate C3 differences.
