# T92: dynamic elements and custom child graphs

Executed headlessly on Windows x64, 2026-11-10. Prepared built-in, custom,
component, typed View and AnyView values share a checked owned collection and
one-shot attachment API. Custom request callbacks build scoped subtrees, whose
layout and phases run through the existing native Taffy/frame pipeline.

Reference: Zed `f0d896f2c18a543335eb155f729d36b624695591`, Element blob
`c9ec80acfa97f33def66f5361b22015871960aa3` and View blob
`733373aac182f14cbd4d3c119a59d2386f173e4d`. Heterogeneous element ownership,
typed mutation and request/prepaint/paint state relationships follow selected
contracts. C3 admission, lease and builder design is original. Upstream attribution
and Apache-2.0 notice remain. See [API contract](dynamic-elements.md).

## Focused execution

`tests/unit/custom_children.c3` checks scoped construction, custom authority
suspension/restoration, expired builder access, subtree confinement and layout
reentrancy. Actual native geometry verifies parent padding/gap, custom descendants
and zero versus nonzero own-intrinsic container sizing. Requests/prepaint/paint
run once per node. Final child bounds reject ancestors. Mid-builder and nested
request faults retain prior paint and release owned children/parents once in
reverse admission order.

A new negative regression reproduced suspended request authority reviving during
a nested component disposer. `custom_scope` now rejects any active composition
depth, even when a disposer temporarily enables the callback busy guard. The
regression passes in checked and unchecked builds. Mechanical compile/fixture
corrections are also recorded in SPEC.md.

`tests/unit/dynamic_element.c3` checks:

- Five different adapter kinds in one collection, actual layout/paint order,
  copied caller text and explicit successful source clearing.
- Component disposal before layout versus custom state disposal at frame commit.
- Image snapshot retention after original owner release and copied frame RGBA;
  tracker snapshot retention through committed binding and release at tree close.
- Exact payload metadata, mismatch-before-cast and immutable built-in snapshots.
- Checked plain read/set, explicit owned clone/take/adopt, empty-state guards,
  replacement disposer reentrancy and expired/nonreviving mutation scopes.
- Callback fault releasing scope pins/busy state, duplicate-key retry preserving
  source, and renderer fault disposing consumed state once without publishing UI.
- Moved/foreign registries, wrong thread/App, foreign tracker clone rollback,
  owners-remaining close, 64-object preparation capacity, 256-lease pin capacity
  and exhausted serial admission without partial busy state or consumption.

Portable CPU checked/unchecked suites pass. Windows `tools/check.ps1 -Headless`
passes generated/data/ABI checks, seven tooling tests, fake native adapters,
actual DirectWrite/WIC CPU checks, checked/unchecked suites and 42 intended
compile-time rejections. The three added fixtures reject copying AnyElement via
generic entity reads, copying disposable typed element state and preparing
disposable components through a value-copy API. Final Windows executables are
rebuilt checked.

No native window, input injection, clipboard interoperability or GPU presentation
ran. The keyboard snapshot remains read-only. Independent AnyElement phase/root
operations, window dependencies/caches, accessibility, real DPI/IME, broad
performance/platform/release qualification and macOS/Linux execution remain open.
No C3 memory-safety, Arc, implicit cleanup or compiler-enforced move claim follows.
