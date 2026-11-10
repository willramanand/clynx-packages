# T66: reversed wrap-line direction

Executed headlessly on Windows x64, 2026-11-10. wrap_reverse places the first
source-order line at the content cross end and later lines toward the cross
start. It composes with either main-axis direction. Physical and flex-relative
cross alignment are distinct, and no_wrap explicitly clears wrapping state.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with the test
platform adapters. They do not link project window, DirectWrite or wgpu backends
or establish native macOS/Linux support. `tools/check.ps1 -Headless` passes
generated-source/data/ABI checks, five tooling tests, private fake native-adapter
checks, optimized checked/unchecked C3 suites and the existing 31 intended
compile-time rejections. Final native application/check binaries are rebuilt
with compiler checks enabled.

`tests/unit/wrap_reverse.c3` executes:

- Both axes with nonzero viewport origin, padding, item/line gaps and independent
  main reversal. Source-order membership and sizing are preserved while line
  placement starts at the far cross edge. wrap restores forward cross direction;
  no_wrap clears both wrap flags and line gap.
- Physical START/END, FLEX_START/FLEX_END, CENTER and fixed-size STRETCH fallback
  on both axes. Per-item overrides remain independent of inherited alignment.
  Content stretch clamped by a maximum aligns at reversed flex start. Ordinary
  nonwrapped flex-relative alignment also executes.
- Per-line weighted growth, nested responsive intrinsic height and transposed
  intrinsic width with both axes reversed. A constrained content wrapper retains
  its bounded height while exposing only its actual leading overflow to scroll.
  Relative offsets apply after placement; absolute children keep physical insets
  and do not affect line planning.
- Declaration paint and Tab order, final paint/hit agreement and keyed identity/
  focus across wrap-direction changes. Aborted changes preserve committed output.
  Forged flags, noncontainer wrapping, negative line gaps and cross-coordinate
  overflow fail without publishing new geometry, identity or focus.
- Reversed-row-wrap negative scroll minimum, physical signed movement, exact
  clipped hits, full leading-content reachability and same-sign clamp residuals.
  Keyed offsets persist through rebuilds. Candidate shrink clamps publish only
  on commit; switching to normal wrap/no_wrap updates the range transactionally.
  Nested reversed-wrap and forward scrollers consume negative and positive
  residuals from the deepest visible target outward.

Existing reverse-main, layout/wrap/position/scroll/input, ownership and task
suites continue to run. No interactive window/input/GPU review, broad stress/
performance, accessibility, IME or other-platform qualification is claimed.

## Direction and alignment

Copied container flags represent main reversal and wrap reversal independently.
The bounded source-order line/flex planner is unchanged. Placement begins at the
cross end and subtracts each natural line extent and gap. The existing responsive
intrinsic reconciliation still propagates natural cross extents through content
ancestors before publication.

Align.START/END retain physical cross-edge meaning. New FLEX_START/FLEX_END
follow the wrap cross direction. CENTER is unchanged. STRETCH first applies
existing content-only constrained sizing, then any remaining space falls back
to flex start. This distinguishes a bounded stretched child from a child that
actually fills its line. Justify.START/END remain flow-relative on the main axis.

Vertical leading overflow is enabled for reversed-row wrapping as well as the
existing reversed-column main flow. It uses the same finite signed minimum,
candidate clamps and translated paint/hit bounds. Positive distance still moves
content up. No new platform ABI or native input behavior is introduced.

Line membership, declaration paint/hit precedence, keyboard traversal and keyed
paths are not reordered. RTL, align-content distribution, horizontal scrolling,
margins/grid and full CSS/Taffy flex sizing remain open. The pinned GPUI style
types motivate selected behavior; their layout engine is not copied.
