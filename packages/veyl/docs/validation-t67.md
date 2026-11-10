# T67: wrapped-line distribution

Executed headlessly on Windows x64, 2026-11-10. Element.align_content(LineAlign)
now distributes wrapped lines within available cross space. Supported values
are physical START/END, FLEX_START/FLEX_END, CENTER, STRETCH, SPACE_BETWEEN,
SPACE_AROUND and SPACE_EVENLY. The default FLEX_START preserves prior layout.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. These checks do
not establish native macOS/Linux support. `tools/check.ps1 -Headless` passes
generated-source/data/ABI checks, five tooling tests, private fake native-adapter
checks, optimized checked/unchecked C3 suites and the existing 31 intended
compile-time rejections. Final native application/check binaries are rebuilt
with compiler checks enabled.

`tests/unit/line_alignment.c3` executes:

- All nine distributions on both axes, all combinations of main/cross reversal,
  distinct physical/flex-relative edges, unequal natural line extents and
  explicit gaps. Main placement and source-order membership remain independent.
- Empty and single-line wrapped containers, nowrap, and cross overflow for each
  distribution. A single line centers for around/evenly, while between falls
  back to flex start. Negative free space is clamped to zero under this engine's
  existing bounded overflow policy; gaps never become negative.
- Fractional between/around/evenly spacing over three unequal lines. Free-space
  shares add to explicit gaps without rounding positions to whole pixels.
- Line-box stretch before item stretch. Explicit pixel/percentage item sizes
  remain fixed; content item stretch honors max constraints and uses final
  line extent for reverse flex-start fallback. Nested natural content height
  and transposed width exclude allocated free cross space.
- Nonzero viewport origin, padding, absolute-child exclusion, final paint/hit
  geometry and declaration focus order. Committed changes preserve keyed
  identity/focus; aborted changes retain prior geometry and input targets.
- Invalid alignment from test-forged underlying storage rejects in checked and
  unchecked builds. C3's checked enum casts are intentionally bypassed only in
  this malformed-value fixture. Coordinate overflow also fails before
  publication; both paths preserve committed paint/hit/identity/focus state.
- Overfull reverse-wrapped lines retain signed leading scroll extent. Motion
  uses existing signed deltas/stale-hit rejection. A later nonoverflowing
  distribution/range change clamps its candidate offset only when committed.

Existing wrap/reverse/position/scroll/input, ownership and task suites continue
to run. No interactive window/input/GPU review, broad stress/performance,
accessibility, IME or other-platform qualification is claimed.

## Natural and allocated cross space

The line planner first resolves source-order main sizes and natural line cross
extents. Free cross space is the nonnegative remainder after those extents and
explicit line gaps. STRETCH divides it equally among line boxes before existing
content-only constrained item stretching. Other modes return a starting offset
and/or extra inter-line spacing; reverse-cross placement interprets physical and
flex-relative edges distinctly. No child links or paint/focus order change.

Intrinsic wrap measurement uses an unallocated cross dimension. Thus line
stretch does not turn assigned free space into natural content size. Existing
bounded responsive reconciliation still propagates final natural extents through
content ancestors. No-wrap ignores line distribution. Main-axis justification,
relative offsets, absolute physical insets and candidate scroll publication keep
their existing contracts.

This is an original bounded C3 adaptation of selected pinned GPUI style values.
Default placement, clamped-overflow and intrinsic rules remain explicit C3
policies. Margins/grid, RTL, horizontal scrolling, broader flex sizing and full
CSS/Taffy layout behavior remain open.
