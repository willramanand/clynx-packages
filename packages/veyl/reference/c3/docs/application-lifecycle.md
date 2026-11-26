# Application lifecycle and menu commands

`platform::application::Runtime` owns one address-stable main-thread context tied
to a checked App identity. Explicitly close or dispose it before closing the App.
Assignment does not retain or transfer its allocation; generic implicit entity
copying is rejected by its disposal marker.

The caller keeps its existing Host/Renderer loop. `start` delivers launch once
before entering that loop. `request_quit` schedules the private Windows quit
operation through foreground deferral, so it does not post during a mutable
callback. After leaving the loop, `finish` delivers quit once. The scoped `@run`
helper preserves an original loop fault while attempting final cleanup. Windows
quit callback results do not introduce an application-level veto.

Menu models are copied bounded trees: at most 128 nodes, 16 root menus and eight
levels. Labels, checked/disabled flags and optional OS action metadata are values.
Command tokens include runtime identity, menu revision and node identity. Stale
tokens and disabled ancestors reject before action delivery. Validation and
will-open callbacks are explicit. Copied storage reflects pinned Windows GPUI
support; this increment does not create a native menu bar or dock menu.

Typed callbacks support explicit resource adoption, checked scoped views,
replacement and generation-checked unsubscribe. Replacing a callback during its
delivery retires its old capture after return and preserves the replacement.
Keep the Runtime and App headers alive while their non-owning tokens exist.

The portable backend reports unavailable native quit transport. Tests inject the
Windows posting function and exercise cleanup/order/fault paths without posting
actual quit messages or manipulating desktop windows. Restart, reopen/open-URL
callbacks and power notifications remain separate work.
