# T64: delayed task rendezvous

Executed headlessly on Windows x64, 2026-11-10. A typed receiver Task can now be
created before its source Task is available. An explicitly owned Sender accepts
one Task handle, including from another thread. The app pump validates that
handle, waits for its result and transfers the result to the receiver. Receiver
cancellation or detach is remembered for a source delivered later.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real standard-
library threads and the test completion-signal adapter. They do not link the
project window, DirectWrite or wgpu backends or establish native macOS/Linux
support. `tools/check.ps1 -Headless` passes generated-source/data/ABI checks,
five tooling tests, private fake native-adapter tests, optimized checked/
unchecked C3 suites and the existing 31 intended compile-time rejections. Final
native application/check binaries are rebuilt with compiler checks enabled.

`tests/unit/task_rendezvous.c3` executes:

- A gated real producer thread delivers a Task and wakes an app waiting on the
  completion signal. Producer clone/release operations execute there; ordinary
  Task status and receiver creation still reject on that thread. The app consumes
  the typed result after joining the producer. Late worker deliveries to both
  cancelled and detached receivers are also exercised.
- Waiting before delivery, early ready delivery and pending-child dependencies
  preserve batch ordering. Child completion wakes the receiver for the next
  batch. Child cancellation, failure and already-taken results propagate; last
  sender release without delivery stores a distinct abandonment failure.
- Last receiver release cancels its owned child lease; detach releases that
  lease with detach disposition. Both orders relative to delivery execute. An
  independent child clone survives receiver cancellation. Heap-backed results
  verify app-thread disposal exactly once after cancellation, result take and
  unconsumed receiver release.
- Sender assignment aliases one lease; explicit clone/take/release preserve
  ownership. Live sender roots prevent engine/app close. Duplicate and foreign-
  app deliveries preserve the caller's source. Wrong result types and stale task
  generations fail on the app thread before casting or releasing a replacement.
- Self and two-receiver relay cycles terminate. A cycle with both external Task
  owners transferred away also retires every internal lease. This does not
  detect arbitrary dependency deadlocks in user future callbacks.
- Sender/cell exhaustion and exhausted generations preserve task lease/journal
  counts. A full dependency table faults the receiver and releases its child.
  Sender slot/cell reuse and lookup after engine shutdown reject stale aliases.
  Joined engine shutdown cancels receivers and drains transferred tasks before
  freeing transport storage. Explicit task cancellation also drains late delivery.

Existing ownership, task, worker, timer, priority, dedicated-session and managed-
local suites continue to run. No interactive window/input/GPU review, broad
stress/performance, IME, accessibility, realtime/audio or other-platform
qualification is claimed.

## Ownership and thread boundary

Private per-engine transport has 64 rendezvous cells and 128 sender leases.
Sender identities contain checked directory/lease generations rather than an
App pointer. Directory then engine locking pins transport during producer
methods. Active sender owners block engine teardown; stale lookup after engine
retirement never dereferences the old App.

deliver transfers the opaque Task token and clears its source only on successful
publication. It compares copied app identities without reading the app task
registry. Validation of the actual Task lease/result type happens later on the
app thread. A forged or already-released same-app token can therefore be accepted
into transport and subsequently fail the receiver. Failed delivery retains the
source. Callers must explicitly arrange exclusive ownership of the transferred
value; aliases do not retain and must not be used concurrently.

The normal foreground Task poll performs typed result transfer, dependency
registration and failure propagation. Cancel/detach disposition lives in the
transport after the receiver's state is released, so late delivery can release
or detach the source on the app thread. User cleanup runs outside the transport
lock under the app mutation guard. Notification scanning and completion-signal
reset share the publication mutex, preserving later producer wakeups.

The last sender release before delivery fails a waiting receiver rather than
leaving it pending indefinitely. Closing an app still requires explicit release
of all ordinary Task and Sender owners; cancel_tasks can drain internal task
ownership first. Public APIs provide no Rust Future syntax, Send/Arc, implicit
destructors, enforced moves, memory safety, panic-unwind cleanup or general
thread-safe Task access guarantee. The pinned upstream rendezvous is an internal
scheduler facility; this C3 surface is an explicit ownership adaptation.
