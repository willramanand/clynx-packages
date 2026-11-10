# T68: physical margin edges

Executed headlessly on Windows x64, 2026-11-10. Elements now accept copied margin
values for all four physical edges: signed pixels, percentages and auto. Outer
sizes participate in intrinsic measurement, flex distribution, wrap planning and
scroll extents. Painting and hits retain the visible border box.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. These do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and the existing 31 intended compile-time
rejections. Final native application/check binaries are rebuilt with compiler
checks enabled.

`tests/unit/margins.c3` executes:

- Asymmetric physical edges on rows/columns with either main direction. Adjacent
  margins add without collapsing and retain explicit gaps. Percentages on every
  edge use parent content width. Negative pixel margins allow overlap without
  changing clipping or declaration paint/hit precedence.
- Intrinsic outer main sums/cross maxima before parent padding, and responsive
  wrapped extents through content-sized ancestors on both axes. Unresolved auto
  margins contribute zero to intrinsic size.
- Grow and shrink account for fixed margins. Border-sized shrink weights and
  min freezing remain intact; fixed margins do not shrink after border sizes
  reach zero. Trailing margin overflow remains scrollable.
- One/two main-axis auto edges distribute post-flex free space before
  justification in both axes/directions. Growth precedes auto allocation;
  constrained growth leaves its residual for auto margins. Overflowing main auto
  margins remain zero.
- Cross auto overrides inherited alignment and prevents content stretch. Both
  auto sides center a natural label. Overflow fallback retains the physical
  leading edge. Line/item stretch subtracts numeric margins before constraints,
  including reverse flex-start fallback after a max clamp.
- Relative offsets move the final margin box without changing reserved flow
  space. Absolute opposing insets stretch border size inside margins; opposing
  anchors also resolve auto margins independently of parent direction. Root
  viewport geometry ignores its own margins.
- Outer main sizes drive wrapping; outer cross sizes drive line extents. Leading
  and trailing margins contribute to signed reverse/forward scroll bounds.
  Keyed offsets survive rebuilds and exact clipped border hits match final paint.
  Margin shrink clamps candidate range/offset only on commit.
- Margin space is blank/noninteractive. Committed margin changes retain keyed
  identity/focus while updating geometry; aborted changes preserve output.
  Test-forged margin kind, nonfinite values, percentage multiplication overflow
  and negative-margin stretch overflow fail before publication, including with
  compiler checks disabled. Invalid arithmetic cannot be concealed by max bounds.

Existing layout/reverse/wrap/position/scroll/input, image/resource and task suites
continue to run. No interactive window/input/GPU review, broad stress/performance,
accessibility, IME or other-platform qualification is claimed.

## Values, sizing and placement

Margin has PIXELS/PERCENT/AUTO kinds. margin_px, margin_percent and margin_auto
construct values. Element.margin sets all edges; margins accepts a Margins value;
margin_x/y and margin_left/top/right/bottom refine copied edges. Margins are
physical, independent of main/wrap reversal. All percentage edges resolve against
the direct parent's content width. Percentage/auto contributions are zero during
intrinsic measurement; cyclic percentage sizing is not a full CSS sizing claim.

Private resolved edges use double intermediates, with finite/range checks before
float geometry is published. Numeric margins are outside the existing border
size/min/max contract. Flex shrink weights remain based on border size, while
outer sizes determine line breaks and available free space. Negative margins can
reduce outer size and create overlap. Margin collapse is not applied to flex
items. Main auto edges share positive residual after flex sizing, then consume
it before justification. Cross auto excludes stretching/alignment and resolves
against the final line extent. Overflow fallback retains physical leading
readability. Numeric cross margins are subtracted before constrained stretch.

Reverse placement consumes the appropriate physical leading/trailing edges.
Relative offsets apply afterward. Absolute size/position uses the existing direct
parent content containing block, excluding margins from opposing-inset stretch;
auto margins resolve when both anchors are present and otherwise remain zero.
The existing absolute/static-position policy is not full CSS containing-block
behavior. Root viewport bounds remain authoritative.

Visible border edges and outer margin edges both contribute to direct-child
vertical scroll envelopes, so negative/auto margins cannot hide visible overflow.
Forward containers retain their existing zero minimum; reversed column/row-wrap
leading overflow uses signed minima. Margin space never enlarges a quad, hit,
focus outline or child content box. Existing candidate publication, keyed state
and declaration paint/focus order remain intact. Writing modes/RTL, grid,
horizontal scrolling and broader CSS/Taffy sizing remain open.
