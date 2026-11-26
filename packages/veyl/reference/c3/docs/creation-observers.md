# Queued entity creation

`gpui::creation_observation{Type}::observe_new(app, callback)` returns an explicitly
cancellable `Subscription`. Its callback receives a checked mutable entity Context
and an expiring `gpui::creation::Context`. The latter exposes `app()` and
`has_window()`; the UI extension exposes `window()` with `NO_CREATION_WINDOW` when
the captured creation window is unavailable.

High-level common new/adopt/builders and VisualContext new/root builders reserve
queue capacity before construction and queue an independent strong entity lease
after publication, even if no observers are currently registered. Raw Store
creation and reserved insertion emit no creation event. Failed construction
releases private admission; external reservations and caller candidates retain
their documented ownership.

Call `App.flush()` explicitly. Each packet snapshots listeners at delivery, so
registration after creation but before delivery can observe it. Registration
inside a callback cannot receive that same packet. Cancellation, slot reuse and
self-cancellation are checked. The first callback fault is returned after other
admitted listeners and effects finish. Creation inside delivery waits for the
next flush batch.

The captured creation-window route is separate from the current-window map.
Later rendering can change current association without changing creation history.
Window removal or registry closure clears pending and in-flight route references;
delivery then receives an absent window. No saved native pointer is exposed.

Pending packets retain entities. Release caller owners, then flush or explicitly
`App.discard_created()`, then close stores, then close the App. Discard drops
queued creation leases without callbacks and rejects active scopes or flushing.
The queue and observer registry are bounded at 64 slots, with shared effect
admission accounting. These are checked main-thread conventions, not Rust lifetime
or automatic outermost-update draining semantics.

See [T153 evidence](validation-history.md#validation-t153).
