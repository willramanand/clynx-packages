# Dynamic elements and custom subtrees

T92 adds `ui::dynamic::{Registry,AnyElement}` for prepared heterogeneous elements.
The registry is address-stable, App/thread-bound and must outlive its handles.
Close rejects while owners remain. Each element owns a copied description, up to
4096 text bytes and explicit image/scroll-tracker clones where present. Preparing
a description never borrows its caller's text or implicitly retains a handle.

| Preparation | Payload ownership |
|---|---|
| `registry.element(description)` | Copies built-in descriptor and owns resource snapshots |
| `ui::element::adopt{Type}(registry,description,&value,render)` | Consumes component payload after successful admission |
| `ui::element::value{Type}(...)` | Copies plain component value; disposable types rejected |
| `ui::custom::prepare{Type,Layout,Prepaint}(registry,description,&value,callbacks)` | Consumes custom payload; lifecycle starts during frame layout |
| `ui::view::prepare_element{Model}(registry,description,&view)` | Consumes typed View lease |
| `registry.view(description,&any_view)` | Consumes erased AnyView lease |

An array of `AnyElement` values can hold these different kinds. Call
`element.attach(frame,parent)!` on each owner to build its subtree. Successful
attachment clears that owner and retires ordinary assignment aliases. No public
element clone is provided. `take()` clears the source explicitly; `release()`
disposes an unused prepared value. C3 does not enforce unique values or moves.

Root admission or temporary lease-capacity failure preserves the prepared owner
for retry. Once a consumed component renderer fails, the element is FAILED and
must be released; its owned payload has already been disposed. Frame staging is
poisoned, so old committed scene/input/identity remain. Custom payloads transfer
to frame ownership and dispose with their admitted phase states on commit/abort.
Typed/erased views retain their model through rendering, then release the prepared
view lease. External callback/model effects are not rolled back.

## Typed payload operations

`ui::element::@downcast_mut{Type}(element; Context{Type} context) { ... }!` opens
a checked scope after exact type validation. The tag is the component/custom
payload type, or the stored View/AnyView wrapper type for view adapters. It is not
the view's model type. Callback contexts validate a private lease, serial and busy
state on every operation and expire on normal or fallible exit.

`context.read()` and `set(value)` accept plain types only. `clone_owned()` invokes
the type's explicit clone method. `take_state()` transfers and empties the payload;
attachment rejects while empty. `adopt(&replacement)` clears the source and
disposes any replaced owned value under a reentrancy guard. Refilling an empty
scope is permitted. An active scope rejects nested borrows, attachment and owner
release. Raw payload pointers are private to the implementation.

Built-in snapshots support copied type metadata and `copy_text(output)`, but their
descriptions cannot be edited through the typed scope. Descriptors with owned
image/tracker captures would need a separate checked replacement operation.

## Custom child construction

Custom descriptions can now use `.column(...)` or `.row(...)`. Inside the request
callback, open `context.@children(; el::ComposeContext builder) { ... }!` and add
ordinary children, components, views or nested custom elements. `builder.root()`
is the existing custom node. Every BUILD Node API stays within this subtree;
layout cannot start while the builder is active. CustomContext authority is
suspended until the child scope ends, including during nested payload disposal.
The builder expires before request resumes. New custom descendants receive their
request callback once, before native layout.

Zero-intrinsic containers derive their content size from the native child graph.
Nonzero intrinsic size or an optional measure callback supplies an overlaid own
content extent; native layout takes the maximum of it and child flow. This uses
the existing private Taffy composite path. During prepaint/paint,
`context.child_bounds(node)` returns copied final geometry only for strict
descendants from the current frame.

This is prepared one-shot frame composition. Independent AnyElement manual
request/prepaint/paint and root/offset/focus operations, retained view/window
dependencies, accessibility and full GPUI parity remain open. Main-thread checks
also run in unchecked builds; they do not establish memory safety, implicit
destructors, compiler-enforced moves or OS sandboxing. See
[T92 validation](validation-history.md#validation-t92) and the [contract ledger](api-audit.md).
