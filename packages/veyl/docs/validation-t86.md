# T86: production layout engine boundary

Historical checkpoint: [T88](validation-t88.md) supersedes the former element-frame path and portable fake layout provider.

T87 later extends the initial style subset and changes the engine default from
unrounded bounds to GPUI device-pixel snapping. See
[T87 validation](validation-t87.md) for the current pipeline and evidence.

Executed headlessly on Windows x64, 2026-11-10. Public `ui::layout` now provides
an App-bound checked engine and node identities. Its Windows backend executes
the pinned Taffy kernel. This does not switch the existing element-frame layout
or complete full GPUI style/DPI/text/list integration.

## Production boundary

The Rust kernel, Cargo manifest/lock and package pin move from the experiment to
`native/layout`. The crate is now `gpui-c3-layout`; Taffy 0.15.0, the seven enabled
features and four compiled registry-package versions/checksums are unchanged.
Windows selects only the private adapter in `src/layout/taffy`, links its import
library and copies `gpui_c3_layout.dll` beside the executables. Application startup
performs no package fetching. Normal builds use `--locked --offline`, verify the
four cached archive hashes and restore build environment changes. Explicit setup
is `tools/bootstrap-layout.ps1`; no global installation occurred.

The C3 engine owns copied styles and a child-before-parent single-parent forest.
Registry/App/thread checks, explicit leases and owner/clear-epoch/index LayoutIds
guard access. Native IDs never escape. A solve takes an independent lease pin,
borrows the callback synchronously, rejects mutation/release while busy and
stages native output. Finite parent-relative and accumulated absolute bounds
publish together after whole-tree validation. Failed recompute leaves previously
valid geometry available. Model changes invalidate old geometry until recompute.
Other roots at the same model revision retain their computed geometry.

## Executed evidence

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. Their new
`tests/support/layout.c3` backend is a deterministic test-only provider for
ownership behavior, not a Taffy implementation or layout correctness claim.

`tests/unit/layout_engine.c3` verifies:

- App/registry live-owner close rejection, moved-registry, wrong-App/thread
  rejection, assignment alias retirement, explicit clone/take, checked weak
  upgrade, final release and slot reuse.
- Duplicate/already-parented and foreign IDs rejected before graph mutation,
  including foreign IDs whose indices/epochs would otherwise be in range.
- Clear retiring IDs even when the exact index is reused at a new epoch.
- Invalid styles preserving model/revision/geometry, successful style edits
  invalidating old bounds and recompute restoring them.
- Measured-leaf callback admission; busy guards rejecting callback attempts to
  mutate/clear/release the engine; callbacks seeing only prior published bounds.
- Original callback faults and invalid results preserving old geometry,
  releasing busy/pin/scratch state and allowing later successful recompute.
- Depth admission preserving independent computed-root geometry and node-capacity
  rejection preserving the accepted forest/revision.

`tests/platform/windows/layout.c3` executes the actual production Taffy backend:

- Independent expected flex growth/gap/padding and reversed-flow rectangles.
- Equal fractional grid columns, column gaps and second-row placement.
- Nested block geometry, parent-relative versus absolute bounds and sibling
  ordering after a nested subtree.
- Typed measured-leaf identity through native packet reordering, known width and
  measured height propagation, and ordinary intrinsic leaves avoiding user code.
- Root auto-size fill preserving explicit dimensions and no-op revision/geometry.
- Independently computed roots retaining their own geometry.

An initial native fixture incorrectly demanded known width on every intrinsic
pass. Taffy also legitimately requests unknown/min/max-content measurements.
The fixture now checks explicit width when known and confirms a known pass
occurred; the production callback contract did not change.

`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked suites, both V118 ownership/native geometry suites and **34** intended
compile-time rejections. The added rejection prevents copying the owned layout
allocation through generic `Owner.read`. Final application/check binaries are
rebuilt with checks enabled.

`tools/check-taffy.ps1` and `-Unchecked` also pass against the promoted shared
kernel; the final proof executable is rebuilt with checks enabled. Experimental
C3 frontends remain excluded from production selection. Architecture checks now
also reject common-module imports of the private Taffy ABI. No windows, input
injection, clipboard interoperability or GPU presentation ran.

## Remaining scope

The engine style currently covers pixel/auto dimensions, flex direction/growth/
shrink, uniform padding, two gaps, equal-column grid, block/hidden display and
constant or dynamically measured intrinsic leaves. Bounds are unrounded logical
values. Broader sizing/min/max/percentage, wrap/alignment, per-edge margins/insets,
GPUI authored-metric/device-edge snapping, production font/text/image routing,
incremental native caching and element-frame/list rollback integration remain.
The old frame layout is still the active application path. Custom elements/views
and the other full-port work streams remain open. Final static/shared packaging,
real IME/accessibility, broad performance/platform qualification and macOS/Linux
implementation are unclaimed. Explicit ownership does not imply implicit retain,
compiler-enforced moves, Arc semantics, memory safety or OS sandboxing.
