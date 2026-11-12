# Registered App key interception

`gpui::keystroke_interception<Payload>` provides `intercept`, `adopt` and `clone`.
Registration takes an App, capture and typed callback; it requires no entity,
store or registration Window. The App owns the capture until explicit
cancellation or App close. Disposable values require explicit adopt/clone.

Callbacks run synchronously before the consumer's local interceptor, binding,
action and raw/default paths. Each receives an expiring capture, copied-event
view, checked `KeyControl`, App and actual event Window context. The event view
contains the received keystroke, initial input preference and captured contexts,
with no resolved action. Ordinary key-up/text do not invent a keystroke;
standalone modifiers are recognized on clean release.

Registered callbacks run in captured registration order, including after an
earlier callback stops propagation, matching the pinned GPUI interceptor set.
Final propagation decides whether the remaining pipeline runs. A later callback
can explicitly restore propagation. New registrations join the next
interception. Stopped input emits no post-resolution report.

Capture, event and propagation control expire after the callback. Self
cancellation preserves the running values until exit. A callback fault ends
input processing and unwinds its frame/running state; actual native modifier
evidence remains recorded so a later release cannot create a phantom shortcut.
Window retirement ends remaining processing but leaves App-global subscriptions
available for replacement Windows. Capture disposal runs exactly once.

Recursive registered interception returns `KEY_INTERCEPT_BUSY` before nested
input mutation; it cannot alias a mutable running capture. Same-Window consumer
reentry already rejects. Serial exhaustion and missing logical keyboard evidence
also reject before callbacks. These are explicit checked C3 adaptations, without
implicit retain/move/destructor or memory-safety guarantees.

This opt-in retained consumer does not replace the native Host acknowledgement
loop or change OS clocks. Broader captured-focus routing policy/API closure is
still tracked under T211; broad input/IME qualification remains deferred.

The next routing check is concrete: pinned Window dispatch captures its node/path
before invoking interceptors, then reevaluates character-input preference after
interception/replay. The current C3 consumer resolves its focused path after the
interceptor stage. Preserve the original route across interceptor-driven focus
changes, with the new input preference, before claiming that Window behavior
matches upstream. Registered callback order/stop/ownership is tested separately.
