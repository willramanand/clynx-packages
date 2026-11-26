# Modifier-change listeners

Attach `input::listeners::modifiers_changed()` with `Element.listen` using the
existing typed listener capture API. The specification is bubbling-only and has
no mouse-button filter. Captures require explicit clone/adopt ownership, weak
entity targets and ordinary checked callback scopes.

`Event.input` contains the actual copied modifier/caps-lock state. Both
`MODIFIERS_CHANGED` and the C3 focus-baseline `MODIFIERS_SYNC` reach this listener;
the original packet kind distinguishes them. Synchronization does not invent a
keystroke or trigger standalone-modifier interception. Notification delivery
runs from the captured leaf toward the root, in registration order at each node.
Without focus, only the root path receives the event. Stops, callback faults,
expired controls and stale committed geometry use the existing listener rules.

In the scoped key consumer, an accepted clean-release modifier binding precedes
and suppresses the raw notification. An unbound release uses the original
captured path even if an interceptor changes focus. Stopping the raw modifier
notification prevents a completed-keystroke report. Cached view hits reconstruct
fresh checked listener ownership and ancestry as for other listener kinds.

This adapts pinned GPUI `InteractiveElement::on_modifiers_changed`, Div's
paint-time registration and `Window::dispatch_modifiers_changed_event` at
`f0d896f2c18a543335eb155f729d36b624695591` (Zed Industries, Apache-2.0).
Copied synchronous packets and explicit capture lifetimes are C3 adaptations.
The existing interceptor-stop policy is still under source review in T211;
these checks do not establish live OS or broad input qualification.
