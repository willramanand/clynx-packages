# Fixed Window entity observation

`ui::window_observation{SourceType,PayloadType}` and
`ui::window_subscription{SourceType,EventType,PayloadType}` implement the
selected `Window::observe` / `Window::subscribe` contracts in pinned GPUI
`window.rs:2831/2860` (`f0d896f2c18a543335eb155f729d36b624695591`, Zed
Industries, Apache-2.0).

Registration takes an App, source entity, checked `VisualOrigin`, explicit
capture and callback. The origin identifies the registration Window. It does
not follow the source entity's current Window and does not publish a current
Window association. Replacing the root, including its type, preserves the
Window identity; removal and slot reuse cannot redirect an old subscription.
The existing `gpui::window_observation` / `gpui::window_subscription` operations
remain the distinct Context adapters that follow their target's current Window.

`observe` / `subscribe` copy only captures without `dispose`; `adopt` transfers
an explicit caller owner after admission; `clone_owned` uses the capture's
explicit clone operation. The callback receives the existing checked capture
view, weak source, Window context, and typed event view for event delivery.
A temporary checked source upgrade pins the emitter through the callback.
The capture scope grants capture access only; it creates no mutable borrow of
the emitter's state. Captures, Window contexts and event views expire at their
respective existing scopes. No Window or source owner is retained between
callbacks. App storage must outlive copied origins and subscription values.

Both registrations use existing ordered pending activation, excluding earlier
notifications/events. A busy or unavailable fixed Window cancels delivery and
the registration, matching pinned `window_handle.update(...).unwrap_or(false)`.
Window removal eagerly cancels matching registrations, an explicit C3 cleanup
adaptation to the source's cancellation on attempted delivery. Source retirement
also cancels both active and pending registrations. Cancellation during execution
keeps the capture alive until callback cleanup. Fallible callback errors propagate
through the existing flush and preserve active registrations unless cancelled;
this fallible callback convention is a C3 adaptation.

`tests/unit/fixed_window_observations.c3` checks activation, source-current B
versus fixed A, root replacement, expiry, explicit capture ownership, callback
fault cleanup, unavailable Window policy, source/Window retirement, generation
reuse and ordinary observer reuse of a former fixed slot. Its focused entry is
`tests/focused/fixed_window_observations.c3`. These retained CPU checks establish
no native, GPU, broad platform, IME, accessibility or performance qualification.
