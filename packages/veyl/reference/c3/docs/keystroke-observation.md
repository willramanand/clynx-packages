# App-global resolved-key observation

`gpui::keystroke_observation<Target,Payload>` provides explicit `observe`, `adopt`
and `clone` registration on an App and typed target. Registration takes no Window.
The subscription is immediately active, owns its capture, and holds a weak target.
Disposable captures require explicit adopt or clone; cancel subscriptions explicitly.

`gpui::app_keystroke_observation<Payload>` supplies the standalone App facade:
`observe`, `adopt` and `clone` require no entity/store owner. Its callback receives
an expiring `app_keystroke_capture::View`, `keystroke_values::AppView`, App and
event Window. Running-subscription/report tokens guard these views without an
artificial model scope. Empty-App registration and App-close cleanup are tested.

The callback receives an expiring capture view, `keystroke_values::View`, a typed
model context and the **event Window** context. A target rooted in Window B can
therefore receive a key processed in Window A. Window retirement drops that
Window's reports while the global subscription remains available for other
Windows. Target retirement still cancels its weak subscription normally.

Reports come only from the real scoped key consumer. Accepted bindings carry the
action that actually stopped dispatch. Propagated/unbound input carries no action.
Ordinary key-up, unresolved prefixes, interceptor stops, raw propagation stops
and incomplete failed stages emit no report. Clean standalone modifiers report
on release. A completed older fallback report survives a later fresh-handler
fault, and identifies the buffered key that actually caused the accepted action.

`report.info()` copies the actual received stroke, input preference and optional
action (`0` means none). `report.contexts(output)` and `snapshot(output)` copy
bounded context data into caller storage. Allocate the full snapshot/context path
explicitly where appropriate: the context value is about 35 KiB. Views expire
with their callback scope. The queued data stays independent of later frames,
keymap edits and focus changes.

Delivery occurs at explicit `App.flush`, after mutation scopes exit, in publication
and registration order. The publication cutoff excludes later subscriptions from
older reports. Self cancellation preserves the running capture/view until exit;
callback faults still release packets and continue other eligible recipients.
`App.discard_keystrokes` drops queued reports without cancelling subscriptions.

The queue holds at most 257 packets. Each observable dispatch reserves its
worst-case report packets, effect positions and serial budget before input
mutation. No subscribers means no report packet allocation. Registering the first
observer inside an active dispatch preflights and reserves the remaining batches
before adopting the capture. Capacity or unavailable logical-layout evidence
returns a checked fault before observable processing/admission; no US label is
invented for a layout-sensitive physical key. Buffered keys use their captured
layout and fresh keys use the supplied current map's layout.

These are bounded copied/deferred C3 adaptations. This API does not automatically
replace the Host's native acknowledgement loop or introduce an OS clock. Global
interception is available through the [registered interceptor API](key-interception.md).
Broader routing-policy/API closure remains unfinished under T211; full GPUI
API/implementation parity remains open.
