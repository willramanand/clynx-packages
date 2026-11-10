# T80: variable-height row frames

Executed headlessly on Windows x64, 2026-11-10. Known/hinted variable-height models
now construct cached or freshly measured viewport rows using the shared element,
scroll, hit and paint pipeline. The full list facade and full port remain open.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not prove native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapter checks, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked C3 suites and 33 intended compile-time rejections. Final application/
check binaries are rebuilt with compiler checks enabled.

tests/unit/variable_list.c3 covers:

- A thousand varying rows with only three viewport row builders, full count/range,
  half-open visibility, partial edges, prefix-derived child bounds and actual hits.
  A distant logical jump constructs no preceding rows. Physical endpoints, signed
  anchors, keyed child centering and a future index resolve through queued requests.
- Live scroll invalidates world geometry and the next frame uses current offsets.
  Short caller-owned visible output rejects atomically.
- Insertion/deletion before the viewport preserves the surviving logical row,
  intra-row distance, element ID and visible focus. Removing the anchor moves to
  its replacement range. The replacement regression first failed because the
  fallback skipped newly inserted rows; nearest surviving predecessor fallback
  fixes it. Reset returns to the start. Another model cannot reuse equal local IDs
  as old element authority.
- Shared isolated sample/visible measurement publishes one model revision with
  the frame. Painted abort and failed sample/actual builders preserve old model,
  scene, scroll and pending requests; temporary App resource counts recover.
- Natural unconstrained width, independent horizontal offsets, width/mode changes
  and offscreen measurement invalidation with hints retained. Responsive wrapped
  children change from 23 to 10 pixels high as width grows; reconciliation samples
  newly exposed rows to fill the viewport.
- Pixel overdraw, known zero-height rows, Infer content sizing and visible-capacity
  rejection. Unknown models reject before capture and require supplied hints.
- Large prefixes followed by 1.25-pixel rows retain nearby fractional bounds and
  hit geometry through double rebasing. A double index that cannot resolve rows
  at float range scale rejects without replacing committed geometry. A further
  1e20-row prefix regression first failed because layout added the small viewport
  origin before subtracting the prefix. Subtraction now happens first, preserving
  a two-pixel marker at origin 20 consistently in actual hits and model queries.
- Duplicate model capture, wrong App and public mutation during a capture reject.
  Original final-owner release is safe through the frame's explicit clone; after
  commit the model registry can close while copied geometry and scene remain usable.
- Caught row failure cannot retry or publish incomplete materialization. Namespace
  admission failure after capture releases its pin on abort. Nested variable/outer
  scrolling consumes inner range then passes residual motion outward, with final
  ancestor-shifted model bounds and clipped hit geometry.

Existing uniform-list, ownership, layout, text/image and input checks continue to
run. Shared ListWidth/ListSizing values retain legacy uniform aliases. Runtime
guards execute in both optimized safety modes. No native window, input injection,
clipboard access or GPU presentation occurs. Real IME/accessibility, live list
review, broad correctness/performance and native other-platform qualification
remain unrun.

## Scope

The index stays capped at 4096 rows and actual frames at 64 nodes. Measurement
uses at most 64 isolated samples/64 reconciliation passes. Rendering requires
known heights or hints; unknown discovery is still missing. The captured cache
and staged scroll snapshot are separate owned value copies, published only after
successful frame construction. Public scroll offsets remain floats, with explicit
renderability admission beyond the double index's precision guard.

Proportional remeasurement anchors, measurement readiness/all-item scheduling,
bottom alignment/follow-tail, offscreen focused-row retention, callbacks/scrollbars
and complete upstream facade behavior remain. Explicit C3 ownership conventions
do not imply compiler-enforced moves, implicit retain or memory safety.
