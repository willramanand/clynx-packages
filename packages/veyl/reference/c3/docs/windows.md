# Retained window state and dependencies

`ui::windows::Registry` owns root views and CPU UI trees behind independent window
identities. T93 supplies the shared lifecycle; T94 adds a separate
[desktop Host](desktop-windows.md) for native renderer ownership. Registry
`create` itself does not open a native window or present a GPU surface.

Initialize an address-stable Registry against an App. Prepare an owned AnyView
and pass its address to `registry.create(&root,bounds)!`. Admission initializes
an independent Tree and clears the root source only on success. Each registry
supports 64 live records. It cannot close until explicit `remove`/`remove_all`;
the App cannot close while its registry remains attached.

`AnyWindowHandle` is a copied, nonowning registry/slot/generation identity. Copying
does not retain a window or model. `handle.remove()` explicitly retires every copy
and closes the tree/root ownership. Reused slots get a fresh generation. The
Registry and App must outlive all accesses to copied handles, including failed
ones. The registry anchor, App identity/thread and full window identity are
validated before root access, also in unchecked builds.

| Operation | Behavior |
|---|---|
| `handle.info(app?)` | Copied bounds, current root entity/type, dependency counts and dirty state |
| `handle.root_clone(app?)` | Explicit independent AnyView owner |
| `handle.refresh()` | Schedules this shared window |
| `handle.set_bounds(bounds)` | Checks finite nonnegative dimensions and marks dirty |
| `handle.replace_root(&root)` | Transfers new root; returns same window identity with new declared type |
| `handle.render()` | Builds/layouts/prepaints/paints/commits if dirty; returns whether a frame was committed |
| `handle.quads()/text_pixels()/image_pixels()` | Borrowed committed CPU scene until render/removal |
| `handle.find()/hit()/dispatch()` | Checked access to retained tree identity/input |
| `registry.handles(output)` | Copies live nonowning identities; insufficient output writes nothing |

## Typed root scopes

`ui::window::downcast{Model}(handle)!` returns `WindowHandle{Model}` after checking
both declared handle type and current root type. `root_clone` and `entity` return
independent typed owners. `@read(app; entity::Context{Model} model)` and
`@update(app; entity::Context{Model} model, windows::Context window)` use the
existing checked model scopes. Disposable model reads require explicit typed
resource operations. A changed root type invalidates prior typed handles even
though the untyped window identity remains live.

Untyped `handle.@update(app; windows::Context window)` exposes scoped metadata,
an explicit root clone, `refresh` and `remove_window`. Removal requested inside a
scope occurs when that scope exits, including a fallible exit. Scopes reject
recursive window rendering/removal and expire before later callbacks. Root
replacement/teardown blocks reentrant lifecycle mutation during owned disposal.
External model writes and explicit removal requests are not rolled back on a
callback fault.

## Dependency capture and redraw

Rendering captures full EntityIds whenever typed model read/update scopes are
entered, including the root View scope. Global scope entry captures its type
before lookup, so fallback UI that reads a missing global redraws when that global
is later installed. Each frame permits 64 distinct entity and 64 distinct global
dependencies. Repeated reads do not consume another slot. Dependencies are
nonowning identities and never extend model lifetime.

Successful scene commit replaces the prior dependency set. Omitted reads retire.
Renderer/layout/paint failure preserves the old scene and old dependencies and
keeps the window dirty. Even if a renderer catches capture-capacity failure, the
frame cannot publish an incomplete dependency set. Capture is scoped to one
window render per App; nested window rendering is rejected.

Entity notify/final retirement and global mutation/erasure/clear mark matching
windows dirty immediately, without consuming weak-observer registrations.
Unrelated windows remain clean. App-wide `invalidate` refreshes all registered
windows. Changes to values already read during drawing remain scheduled after
the frame commits. Disposal during commit does not add read dependencies, while
changes to captured values can still request the next frame.

This retains whole window trees and dependencies; it does not cache individual
view paint/layout ranges. T94 adds native renderer ownership/routing with fake
transport evidence. Live multi-window routing, OS bounds/DPI,
window observer/service breadth, complete Window/AppContext facade and broad
platform qualification remain. C3 has no implicit destructor or copy hook; the
checks do not establish memory safety, compiler-enforced moves or OS sandboxing.
See [T93 evidence](validation-history.md#validation-t93).
