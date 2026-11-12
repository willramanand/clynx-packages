# App-global keyboard action handlers

`gpui::app_action::on_action{Payload}(app, action, payload, callback)` registers
an App-owned value capture and returns a checked `Subscription`. Disposable
captures use `adopt` (clears the source after successful admission) or explicit
`clone`. Cancellation and App teardown dispose the capture once; assignment does
not retain it. Captures share the existing bounded observer registry.

The callback receives checked capture/event views, `AppActionControl` and App.
`event.action()` returns the candidate action. `has_window()` reports whether a
Window scope exists; checked `window()` faults when it does not.
Capture `read`/`set` reject disposable payloads; `clone_owned` requires an explicit
clone. Views and controls expire after their callback, including when the next
handler uses the same action. Controls expose propagation and stopping; raw
input default-prevention authority is absent from their type.

After an Element action route propagates, matching global handlers run newest
first. A handler consumes by default. Explicit propagation reaches older
handlers, then the next binding candidate and existing raw fallback. Acceptance
uses the ordinary command/consumed/report completion path, including Host native
acknowledgement. An accepting Element handler suppresses the global stage.

Dispatch snapshots registration order and slot generations: cancellation is
immediate, same-slot replacement cannot join the current snapshot, and new
registrations wait for a later dispatch. Callback faults preserve completed
work and release scoped authority. Cross-window nested dispatch is rejected
while global handlers run. Action IDs/delivery metadata live in the private
owned capture prefix. Lazy action-frame storage is independent of keystroke
reporting. Observer size stays unchanged; App retains the compiler's 64KiB
automatic-object bound.

`App.dispatch_global_action` provides synchronous App-only delivery, including
from deferred effects. Following the pinned source, this path starts propagation
true once: callbacks run newest first until one explicitly stops. Window bubbling
resets consumption before each callback. Close, recursive flush, reentry and
stale controls remain checked without a Window or key report.

Persistent Window consumers and deferred requests are described in
[Window actions](window-actions.md). Native-active `App.dispatch_action` and
availability now have [separate integration evidence](active-actions-and-emoji.md).
Typed per-dispatch action payloads remain separate work. The
Window context is a platform-independent C3 facade; current native execution is
Windows only. Source: Zed GPUI app.rs/window.rs at
`f0d896f2c18a543335eb155f729d36b624695591`, Apache-2.0.
