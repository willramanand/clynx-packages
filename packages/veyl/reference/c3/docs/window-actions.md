# Persistent and deferred Window actions

`ui::window::actions::{on_action,adopt,clone}{Model,Payload}` installs one
Window-owned typed consumer targeting a checked weak model. Value captures use
`on_action`; disposable captures require explicit adoption or cloning. The
returned `ActionBinding` cancels the consumer. Window removal releases it.
Assignment retains nothing.

Each committed Element action entry invokes the consumer inside fresh model and
Window scopes. Capture propagates by default; bubble stops by default. Scoped
`ActionControl` can propagate or stop and expires after the callback. Read/set
copy operations reject disposable captures; `clone_owned` requires an explicit
clone. Self-cancellation keeps the running capture valid until return, and a new
registration receives a new generation.

Keyboard delivery uses an installed consumer instead of yielding the same entry
to the compatibility lexical visitor. Accepted actions complete the ordinary
command/report/Host key acknowledgement exactly once.

`Context.dispatch_action` and `AnyWindowHandle.dispatch_action` enqueue a checked
`Deferred` in the existing App FIFO. Requests capture the Window generation and
weak logical focus identity. `App.flush()` delivers against the current committed
tree: replacement bindings are visible, later focus changes do not redirect the
request, and a missing captured binding falls back to the root. Element handlers
run before App-global bubble handlers. Programmatic requests create no keyboard
resolver activity, raw/editor events, native key tickets or keystroke reports.

Availability queries read committed current/explicit-focus paths and global
registrations without invoking callbacks. Element delivery requires an installed
consumer. Missing consumers or expired model targets produce checked failed
deferred status; removed Window generations cancel delivery without redirecting
to another Window or globals. Callback faults unwind scopes and owned captures.

The normal explicit App flush loop remains in use. Native-active App-level
selection is documented in [App routing](active-actions-and-emoji.md).
Source: Zed GPUI window.rs at
`f0d896f2c18a543335eb155f729d36b624695591`, Apache-2.0.
