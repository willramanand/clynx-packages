# T76: keyed uniform-list decorations

Executed headlessly on Windows x64, 2026-11-10. Uniform lists can declare ordinary
element overlays and build them after model scroll/range resolution. Incremental
prepaint preserves identities while decoration children are appended. This does
not complete the list facade or the full port.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
Application/check binaries are rebuilt with compiler checks enabled at the end.

tests/unit/uniform_decoration.c3 executes:

- Strict logical visible range excluding overscan, padded viewport geometry and
  unchanged million-row model count/extent. Clipped negative/overflowing overlay
  rectangles paint and hit after rows; uncovered row input remains available.
- Large-offset local row bounds and retained decoration IDs while the materialized
  row set changes. Existing row/root IDs remain stable across incremental prepaint.
  Flipped logical ranges and empty-list callback suppression/retirement also run.
- Deferred reveal of an old decoration child, omission/stale authority and new
  generation on reappearance. A normal tracked outer ancestor reveals the overlay
  without subtracting the uniform owner's large model offset.
- Exact inset-child model reveal changes the final visible range and offset before
  decoration computation; context uses that result rather than the coarse row plan.
- Multiple roots built in different orders preserve child IDs and declaration
  paint/hit order. Shared image copies and text atlas entries survive repeated
  layout. Native Windows runs use actual DirectWrite here; portable runs use the
  bitmap fallback and do not claim native shaping.
- Nested scrollers and a virtual list inside a decoration, followed by its own
  decoration. Pending nested subtree slots preserve identity after the outer scope
  completes. Nested handle binding/offsets publish at commit; owner extent/count
  remain unchanged.
- Failed callbacks, painted abort and caught failure retain prior scene/identity/
  offset/pending request. A failed root cannot reenter and publish partial children.
  Unbuilt roots, out-of-scope mutation, duplicate keys and callback layout entry
  reject. Two-node namespace/root admission preflights capacity without consuming
  the final available node on failure.

Existing ownership, frame, text/image, layout and scrolling suites also run.
No interactive window/input injection, clipboard access or GPU presentation is
used. Real IME/accessibility, live scrolling, broad correctness/performance and
native other-platform qualification remain unrun.

## Scope

Declare a root during BUILD, construct rows, prepaint the model, run its scoped
decoration builder, then prepaint again before paint/commit. The context uses
viewport-local geometry and a double-subtracted model row helper. Decorations
clip to the content viewport, follow ancestors and paint/hit after model rows.
The uniform owner's own model translation is represented through the context,
not applied twice to the decoration group.

Candidate allocation reserves old descendants under pending declared roots and
matches paths before issuing new IDs. Nested pending roots retain reservations;
omitted children retire. Final snapshots and request consumption publish only at
commit. Failed/early roots cannot reopen. Callback application side effects still
have no general rollback or purity guarantee.

Internal groups/roots, actual elements and pending slot reservations share the
64-node/4096-byte/16-level prototype budgets. Public offsets remain floats, with
normal runtime numeric/phase/thread/identity checks in both optimized modes.
Retained trait/entity callback facades, richer strategies, variable-height lists
and complete upstream parity remain.
