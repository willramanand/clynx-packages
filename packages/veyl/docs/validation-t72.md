# T72: fixed-height uniform list virtualization

Executed headlessly on Windows x64, 2026-11-10. This slice adds an actual element
that constructs visible/overscan row subtrees after viewport layout. It reuses
the existing owned scroll handle and transactional frame pipeline. The caller
supplies a fixed row height; this is not full upstream UniformList parity.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project window/DirectWrite/wgpu
backend and do not establish native macOS/Linux support. tools/check.ps1 -Headless
passes generated-source/data/ABI checks, five tooling tests, private fake native
adapter checks, native DirectWrite/WIC CPU tests, optimized checked/unchecked C3
suites and 32 intended compile-time rejections. The final application/check
binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_list.c3 runs in both portable and Windows suites:

- A million logical rows build four or five row wrappers/subtrees for a 60-pixel
  viewport. Full model count/range/child geometry and visible indices remain
  available. Overscan stays outside strict visible indices, and short output
  capacity leaves caller data unchanged.
- Direct jumps to index 500000, physical top/bottom, missing future indices,
  flipped order and resize with trailing anchor restoration. Retained visible
  indices preserve ElementId; omitted rows retire it. Wheel-like tree scrolling
  invalidates geometry until a rebuild selects the updated range.
- Shared paint/hit geometry at distant indices, nested tracked normal/virtual
  keyed reveal, and virtual lists admitted within other virtual rows then
  materialized independently. Their scroll origins, clipping and hit results
  account for cumulative rebased ancestor offsets.
- Inset-child START reveal with configured overscan zero reserves adjacent guard
  rows for exact alignment, so the final viewport remains fully materialized.
- Eight million fractional-height rows with a fractional world origin near a
  ten-million-pixel offset. Only three rows build; adjacent row hits preserve
  the fractional geometry. A nonrepresentable exact maximum rounds down while
  retaining the final row.
- Callback failure, caught failure and a painted-but-aborted frame retain old
  output/metadata/binding/offset and pending requests. Successful retry consumes
  the request only on commit. An old-tree key is consumed with a stale diagnostic
  after rebinding, without redirecting the replacement tree.
- Unmaterialized/directly populated lists and callback writes outside the row
  subtree reject. Callback layout entry is blocked. Visible-row and overscan
  capacity failures, zero height, sub-float-step row spacing and extreme finite
  extent/viewport precision reject through runtime guards.

Existing ownership, frame, layout, input, text and image regressions also run.
Large counts here are focused geometry checks, not stress/performance benchmarks.
No native window/input injection, clipboard access or GPU presentation is used.
Live scrolling, broad performance/correctness, accessibility, real IME and native
other-platform qualification remain unrun.

## Scope

Frame.uniform_list admits the container and captures its handle. Initial layout
resolves the actual viewport and full extent. @uniform_rows resolves logical
requests and constructs only the selected physical range plus overscan, using
index-derived wrapper keys. After successful row layout, prepaint checks coverage
and publishes through the usual paint/commit path. Failed scopes remain
uncommittable; abort releases frame pins without consuming requests.

Materialized content still shares the prototype's 64 nodes, 4096 text bytes and
16-level path limit. Public offsets remain float values with explicit precision
limits. Rows fill the viewport width and have caller-supplied fixed height.
Representative measurement, variable heights, decorations, richer width/sizing
modes, scrollbar/gesture behavior and full upstream facades remain.

Pinned upstream source identity and adaptation scope are recorded in
[the port map](port-map.md#t72-fixed-height-uniform-lists).
