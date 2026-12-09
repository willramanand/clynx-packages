# Pending shortcut inspection

`input::bindings::Resolver.pending_input(now, output)` copies the currently
buffered logical keystrokes and their received text preview into caller-owned
`PendingInputSnapshot` storage. `ui::elements::Tree.pending_input` and
`ui::windows::{AnyWindowHandle,Context}.pending_input` expose the same value.
`ui::windows::PendingInputSnapshot` aliases the shared input value.

The bounded value contains at most four keystrokes, the configured timeout,
remaining milliseconds, and explicit timeout/paused flags. Empty state has count
and timeout fields zero. A pending sequence without a timeout has remaining time
`uint::max`. A due sequence has remaining time zero and stays pending until the
normal expiry/dispatch operation runs. Reading does not resolve or replay it.

The caller supplies monotonic milliseconds from the same time base as dispatch
and the App clock. Tree inspection reconciles a released pause owner from its
recorded disposal time, preserving the remaining interval. The owner watch and
resolver change only after snapshot construction succeeds.

Names come from actual received keys and the captured keyboard layout, rather
than the matched binding's display label or a later replacement keymap. Missing
layout evidence for a layout-sensitive physical key returns
`input::keyboard::UNAVAILABLE`. Output remains unchanged on faults. Copies have
no borrowed text or layout handles and need no release operation. Use explicitly
allocated storage where convenient; internal resolver staging uses the heap.

Inspection uses the existing checked Tree/Window lifetime and frame guards. It
does not establish a subscription or report key handling.

## Pending-change subscriptions

`gpui::window_pending_observation::{observe,adopt,clone}<Target,Payload>` registers
a weak target and a fixed `VisualOrigin`. Its callback receives an expiring typed
capture view, a copied `PendingInputChange`, a checked target context and the
actual registered Window context. Disposable captures require explicit adopt or
clone; assignment does not retain a capture or subscription.

Registration is immediately active and emits no initial callback. Changes are
queued for explicit `App.flush`, after mutation scopes exit. Each notice keeps
the snapshot captured at publication and excludes subscriptions registered later.
Actual shortcut start/advance/completion/cancellation and timeout pause/resume
publish changes. Ordinary countdown and key-up do not publish extra notices.
The callback's copied snapshot can differ from a fresh inspection of the Window.

Before exposing a nonempty sequence, the adapter reserves an empty cancellation
packet, a notice slot, an effect slot and serial budget. Focus and blur can then
cancel input without allocating or failing after their state change. Other
lifecycle/property producers respect those reservations. A fallible transition
that needs additional queue space fails before publishing resolver/output state.

Cancel subscriptions explicitly. The last cancellation releases unused reserved
capacity and its Tree binding. Target/Window retirement and Tree close release
that storage as well; Window retirement also drops its queued snapshots. A
callback fault releases its delivered packet and preserves still-pending input.
Self cancellation keeps the callback capture alive until its scope exits.

These are explicit bounded C3 and deferred-timing adaptations of pinned GPUI
pending-input observation. They do not report key handling. Use the
[scoped consumer](key-consumer.md) for real binding/action/raw/editor routing and
[global observation](keystroke-observation.md) for completed-key reports. Remaining
interceptor policy/API closure stays open under T211.
