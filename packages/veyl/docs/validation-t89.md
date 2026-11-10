# T89: typed custom leaf phase lifecycle

Executed headlessly on Windows x64, 2026-11-10. Application-defined leaf payloads
now participate in request-layout, native measurement, prepaint and paint through
typed C3 callbacks with separate owned layout/prepaint state. This is a scoped
Element contract adaptation, not full custom-element/view or AnyElement parity.

Reference: pinned Zed `f0d896f2c18a543335eb155f729d36b624695591`,
`crates/gpui/src/element.rs`, blob `c9ec80acfa97f33def66f5361b22015871960aa3`.
The request/prepaint state relationship and transient element lifetime follow
that source; C3 admission, scoped contexts and reverse disposal are explicit.
Public callbacks use typed C3 data; private erased payloads stay internal.

`ui::custom::{adopt,add,Callbacks,Layout}` integrates with the default checked
Taffy frame route. Request runs once per node across repeated/sample layout;
optional native measurement receives copied logical known/available constraints.
Prepaint waits for final decoration geometry. Paint runs at most once for visible
nodes in declaration order under inherited clipping, with local quad/rounded
primitives. Normal keyed actions/hit/focus still use the admitted description.
See [custom API](custom-elements.md).

## Executed focused coverage

`tests/unit/custom_element.c3` runs in checked and unchecked portable and Windows
headless suites. Its normal runtime checks cover:

- Explicit adopted source clearing, failed duplicate/unsupported admission
  preserving caller ownership, and plain value copying without disposal hooks.
- Typed owned request and prepaint state carried to actual native layout/paint;
  borrowed known constraints, copied candidate IDs/final rectangles and normal
  clipped scene/hit publication.
- Scope expiry immediately after callback return, expiry during later callbacks
  and disposal, App-thread validation and frame mutation reentrancy rejection.
- Faults in request, measure, prepaint and partially painted output; malformed
  request/measure sizes; poisoned-frame retry/commit rejection; previous committed
  scene, hit target and keyed identity preserved.
- Reverse element and phase disposal, exactly once, only for successfully
  admitted states; abort before request, after failures and normal commit.
- A measured uniform sample plus three visible custom rows, with one request per
  node despite natural/definite repeated solves; sample state cleanup independent
  of visible-frame cleanup.
- Custom nodes inside incremental list decorations: old request state retained,
  all prepaint callbacks delayed until final geometry, and each paint once.
- Fully clipped custom nodes skipping paint while releasing both phase states.

A negative regression reproduced scope revival during cleanup: setting the busy
flag for disposal while retaining the most recent paint serial/phase allowed a
copied context to become valid again. Cleanup now selects a distinct DROP phase
before invoking any disposer. The regression fails without that guard and passes
with it, including unchecked builds.

`tools/check-portable.ps1` and `-Unchecked` pass with real CPU Taffy and fake project
window/text services. `tools/check.ps1 -Headless` passes generated/data/ABI checks,
seven tooling checks, fake native adapters, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked suites and 35 intended compile-time rejections. The
new `custom_resource_copy.c3` fixture rejects copying a disposable payload through
generic `add`. Final Windows application/check executables are rebuilt checked.

No native window, input injection, clipboard interoperability or GPU presentation
ran. The existing keyboard snapshot remains read-only. General custom child/layout
graphs, dynamic element conversion/downcasts, entity-backed/stateless views,
retained dependency caches, accessibility and window contexts remain open. Native
DPI/GPU, real IME, broad performance/platform/release qualification and macOS/Linux
execution remain unrun. Typed callback pointer conventions provide no C3 memory
safety or panic cleanup guarantee; external callback side effects are not rolled
back.
