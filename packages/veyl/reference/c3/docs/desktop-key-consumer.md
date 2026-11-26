# Scoped desktop key consumption

`gpui::desktop::keys<Target>` connects Host-routed input to the existing checked
Window consumer. Use `@dispatch(&host, batch, index, target, &keymap, now)` or
`@dispatch_when` for named maps. The lexical body receives the same `KeyStep`,
`KeyControl`, typed model context and event Window context as `ui::window::keys`.
It runs actual interception, binding actions, raw listeners/defaults and optional
editor dispatch. An accepted action or raw/default completion supplies the native
consumed decision; callers do not submit a handled result.

`@expire(&host, window, target, &keymap, now)` and `@expire_when` run the same
explicit-clock chord expiry without inventing a native key. Expiry rejects while
that Window has a published undecided native key. Packet dispatch reads a copied
logical Host batch entry; it validates bounds, event kind and a present ticket
against that Window's live pending ticket. This is checked routing, not proof
that caller-owned batch bytes were never changed. Ticket-free events remain
ordinary input and do not trigger native acknowledgement.

The adapter pins the typed target and holds Host/Window scopes through native
acknowledgement. Requested Window retirement runs afterward. A pre-admission
fault leaves the ticket pending for corrected input/map/target admission. A fault
or early lexical escape after admission conservatively consumes the native key.
Completed application work remains completed; this is an explicit C3 failure
policy, not an OS transaction or automatic rollback.

A failed native send retains the exact decided boolean privately. Re-entering
the consumer rejects with `KEY_PENDING` before callbacks. Call
`Host.retry_key_decision(window)` to resend that result. The existing manual
`key_decision` may also retry the same boolean, but rejects an attempt to override
the saved result. A successful send clears the ticket and saved decision. Driver
failures must leave the ticket undecided, as the existing native protocol does;
this does not make an arbitrary side-effecting driver transactional.

If both a callback and its cleanup acknowledgement fail, the callback fault
remains primary and the conservative decision stays retryable while the Window
lives. Explicit window destruction retires its native transport. Host close,
poll/draw reentry and direct Window removal are guarded during application and
driver callbacks. C3 owners remain explicit clone/release values with optimized
runtime lifetime checks.

This is an opt-in Host API. Existing standalone Tree applications and the current
prototype retain their explicit dispatch/acknowledgement loops until migrated.
See [headless evidence](validation-desktop-keys.md); live input/IME qualification
and the broader T211 API review remain open.
