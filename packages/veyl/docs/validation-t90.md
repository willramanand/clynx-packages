# T90: scoped component and typed view composition

Executed headlessly on Windows x64, 2026-11-10. Consumed stateless component
payloads and typed entity-backed View handles now build keyed subtrees through
checked nested ComposeContext scopes. Built-in elements, custom drawing leaves
and measured-list samples share the existing Taffy/paint/input pipeline. This is
eager uncached composition, not full AnyView/AnyElement/window/cache parity.

Reference remains Zed `f0d896f2c18a543335eb155f729d36b624695591`:
`element.rs` blob `c9ec80acfa97f33def66f5361b22015871960aa3` defines Render/RenderOnce;
`view.rs` blob `733373aac182f14cbd4d3c119a59d2386f173e4d` distinguishes stateless
component construction from entity-keyed rendering and cached boundaries.
The C3 implementation uses explicit source adoption, entity leases and checked
scopes. API details and remaining differences are in [composition](composition.md).

## Implementation

`ui::component` consumes/disposes an explicitly adopted payload once its root is
admitted. Plain value add rejects disposable types. `ui::view` owns a typed entity
lease and callback, with clone/take/release and checked weak upgrades. Mount
validates/pins an exclusive model Context before root admission and returns the
composed Node after scope cleanup. Model writes on a failed render are retained
under the existing entity API; staged UI data remains atomic.

Composition scope/namespace logic lives in `src/ui/elements/composition.c3`.
Exact component type and full EntityId values map to monotonic tree-local namespace
tokens. Key paths carry namespace segments; identity matching and ancestor routing
compare them, while public keyed find resolves the current live path. Namespace
descriptions publish only with the frame. Expired tokens and copied contexts cannot
revive on reuse. No hash approximation or native handle enters this identity layer.

## Executed coverage

`tests/unit/view_composition.c3` verifies with normal runtime branches:

- Owned and plain component admission, source preservation on root/callback
  validation failure, exactly-once consumed cleanup after scope expiry, and frame
  mutation rejection during disposal.
- Nested scopes suspending/restoring outer authority and expiring inner authority;
  subtree confinement across child and keyboard-context APIs; layout reentrancy
  rejection; bounded recursive failure
  unwinding every scope and admitted/caller-retained payload.
- Scratch text copied before component return, actual native layout and paint/hit
  output, same-type keyed identity/focus retention and type replacement retirement.
- Failed renderer/namespace change preserving prior scene, keyed identity and
  focus; poisoned-frame publication rejection; committed omission retiring a
  namespace and reappearance receiving a fresh one.
- View adoption, explicit independent clone, ordinary copied-lease retirement,
  take clearing, weak upgrade/expiry and thread/App validation.
- Exclusive model borrow rejection before root mutation, expired model Context,
  failed-render borrow cleanup, explicit model writes persisting after render fault,
  and reused entity slot/generation never inheriting old view focus/control IDs.
- Final entity scope pinning while the external View is released inside render,
  with owned model disposal only after that renderer returns.
- Consumed components in isolated natural-width samples and three actual virtual
  rows, and component-built custom drawing leaves retaining their own phase state
  after the component builder is disposed.

A further negative regression found that guarding only Frame.add left another
Node API able to mutate a builder's ancestor keyboard context. The central
validate_node path now confines every build-time Node operation to the active
subtree. The regression first failed, then passed with that shared guard; the
same callback can still set context on its own root.

`tools/check-portable.ps1` and `-Unchecked` pass with real CPU Taffy and fake project
window/text services. The existing IME composition test remains separate; the new
fixture has its own filename/module. `tools/check.ps1 -Headless` passes generated/data/
ABI checks, seven tooling checks, fake native adapters, actual DirectWrite/WIC CPU
checks, optimized checked/unchecked suites and 37 intended compile-time rejections.
New fixtures reject disposable component copying and copying an owned View through
generic entity reads. Final Windows application/check binaries are rebuilt checked.

No native windows, input injection, clipboard interoperability or GPU presentation
ran. The existing keyboard snapshot is read-only. Dynamic view/element type erasure,
arbitrary custom child layout graphs, retained window dependencies/caches, broader
text/drawing/window/accessibility/platform work and real DPI/IME/performance/release
qualification remain open. C3 assignment does not retain, moves are not enforced,
and these checks do not establish memory safety or panic cleanup.
