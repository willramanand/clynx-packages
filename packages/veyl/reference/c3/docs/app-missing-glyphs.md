# App missing-glyph callbacks

`App.bind_text_system(&system)` establishes one checked App/TextSystem binding. Binding is lazy: it does not create the report channel or start a worker. The first accepted callback registration acquires the exclusive missing-glyph receiver and starts one persistent, detached foreground task. `App.unbind_text_system()` explicitly closes that service; App close also cleans it up. Bind and unbind reject unsafe App mutation/borrow states. The `TextSystem` must remain alive and valid for the binding lifetime; its checked identity/thread/lifetime is validated when the service is used. Do not close it while bound.

Register with `gpui::missing_glyphs::on_missing_glyphs{Payload}(&app, payload, callback)` for non-disposable payloads. Use `adopt` to transfer a caller-owned payload, or `clone` to explicitly clone a payload before transfer. `adopt` consumes the caller's payload only after registration succeeds; a failed registration leaves it available. Disposable payloads require `adopt` or `clone`. The callback receives a typed capture view, a `MissingGlyphReportView`, and the foreground `App*`.

Both views are checked and ephemeral. The report view exposes `count`, indexed `get`, and bounded `copy`; a too-small copy buffer fails without partial writes. Capture views expose `read`/`set` for non-disposable values, or `clone_owned` when the payload has explicit clone support. Access is validated against the active callback, subscription, binding, and delivery generation. Views become stale when the callback returns, including after self-cancellation; do not save them for later use.

Registering a replacement makes it current before canceling the old subscription. A queued report is delivered only to the current callback. Canceling a stale subscription does not disable reporting or reset history. Canceling the current subscription disables the sink and resets its generation. Replacement and self-cancellation during delivery preserve the in-flight capture until callback exit, then dispose it exactly once through its explicit `dispose` hook.

The receiver waits for notification and has no periodic polling or idle work. If foreground wake admission is temporarily unavailable, pending work is retained and retried during normal App work. Callback or receiver faults surface through `App.flush`; a callback fault is consumed once and does not itself close the receiver. Explicit task-executor shutdown closes the service, and it cannot be reopened with the consumed receiver; unbind and App close release the binding and receiver resources.

C3 has no implicit destructors or copy hooks. Use explicit `clone`, `adopt`, `dispose`, `cancel`, `unbind_text_system`, and `close` operations as appropriate. Assignment does not retain ownership, and moves are not compiler-enforced. These lifecycle checks do not establish memory safety. On Windows the native sink is currently a no-op; callback tests inject reports into the reporting channel and do not demonstrate actual glyph detection.

Development: `tools/check-portable.ps1 -Entry tests/focused/app_missing_glyphs.c3`
runs the focused optimized checks. Optional `-Fast` selects O0 in a separate
output case; default full-suite O1 and frozen milestone checks remain required.
Focused live O1 took5.5s and O0 took5.1s on the measured run; this is turnaround
evidence for those entries, not a general implementation-speed guarantee.
