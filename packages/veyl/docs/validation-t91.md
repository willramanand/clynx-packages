# T91: checked AnyView and weak type erasure

Executed headlessly on Windows x64, 2026-11-10. Mixed model types can now share
AnyView collections, mount through the typed component/view path, expose copied
type/entity metadata and convert back through checked typed downcasts. AnyWeakView
upgrade follows entity lifetime, including after the final erased strong wrapper
has gone away while another typed/entity owner remains. Cached Window/reactive
boundaries, AnyElement and full ViewElement parity remain open.

Reference: Zed `f0d896f2c18a543335eb155f729d36b624695591`, `crates/gpui/src/view.rs`,
blob `733373aac182f14cbd4d3c119a59d2386f173e4d`. Strong/weak type introspection,
downcasting and entity-backed rendering follow the selected source contracts.
The C3 ownership/admission/control design is original; retained Apache-2.0
attribution and the pinned audit remain unchanged.

## Implementation

`src/ui/view/any.c3` provides an App/thread-bound Registry with checked strong and
weak control leases. `erasure.c3` supplies private typed payload drop, mount and
weak-upgrade operations. Generic erasure validates the typed entity against the
registry App before admission; source clearing occurs only after success. Type
tags are checked before downcast payload casts. Downcasts admit a new typed entity
lease before consuming the erased source, so mismatch/capacity preserve it.

Strong and weak controls hold separate references to private metadata. Final
strong control drops the typed model lease. Weak control retains only a typed weak
identity and render metadata, and can recreate a strong control if that entity
still exists. It never prevents model disposal. Both controls retire safely if
model disposal reenters weak metadata cleanup. Public weak metadata ownership is
explicit; no ordinary assignment retains. See [AnyView API](any-views.md).

## Executed focused coverage

`tests/unit/any_view.c3` runs normal runtime checks for:

- Heterogeneous model types rendering actual native CPU layout and scene/hit
  geometry in order, with typed-to-erased identity/focus retention.
- Exact type/entity metadata; independent erasures comparing the same entity;
  mismatch rejection before cast; nonconsuming typed clones, consuming View/entity
  downcasts, copied-lease retirement, independent clones and source-clearing take.
- Failed erased render preserving prior scene/focus, clearing reentrancy state
  and permitting the next render.
- Weak upgrades after final erased strong release with another typed owner alive;
  recreated wrappers cannot revive old erased leases. Final model release disposes
  owned payload exactly once while weak metadata remains available.
- Expired typed weak erasure, model slot reuse rejection, explicit weak metadata
  clone/take/release, and registry-close rejection with weak metadata owners.
- Final model disposal releasing its last erased weak owner reentrantly, without
  metadata use-after-disposal or model resurrection.
- Mount pinning through external strong release, recursive same-wrapper render
  rejection, final model disposal after callback return and independent staged UI.
- Foreign/moved registry, wrong App/thread and source-preserving foreign erasure.
- Strong object/lease, weak object/lease and entity-lease exhaustion; failed erasure
  and weak recreation reverse temporary model owners; render-pin failure; downcast
  retaining source when a typed lease cannot be admitted; weak-capacity faults
  cannot allocate a second metadata control or alter reference counts.

The initial heterogeneous paint fixture omitted the four ordinary focus-ring edge
quads when focus correctly survived conversion. Its golden now includes the focus
paint order while preserving identity/focus and second-view hit assertions. C3
compile fixes for optional catch syntax and explicit cross-module generic Type
arguments are recorded in SPEC.md; no runtime fallback was introduced.

`tools/check-portable.ps1` and `-Unchecked` pass with CPU Taffy and fake project
window/text services. `tools/check.ps1 -Headless` passes generated/data/ABI checks,
seven tooling checks, fake native adapters, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked suites and 39 intended compile-time rejections.
New fixtures reject generic entity-read copying of disposable AnyView and
AnyWeakView. Final Windows application/check executables are rebuilt checked.

No native window, input injection, clipboard interoperability or GPU presentation
ran. The keyboard snapshot remains read-only. Cached/reactive view dependencies,
dynamic element phase/child graphs, Window contexts, accessibility, real DPI/IME,
broad correctness/performance/platform/release qualification and macOS/Linux
execution remain unrun. These conventions do not establish C3 memory safety,
compiler-enforced moves, Arc semantics or panic cleanup guarantees.
