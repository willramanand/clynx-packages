# T65: reversed row and column layout

Executed headlessly on Windows x64, 2026-11-10. Containers now support reversed
main-axis placement through reverse(bool), row_reverse and column_reverse.
Sizing and wrap line membership still follow declaration order. Vertical
scrolling exposes a negative minimum when reversed columns overflow above
their initial content edge, making that content reachable.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. These run shared
core/UI checks with test platform adapters, without project window, DirectWrite
or wgpu backends; their success does not establish native macOS/Linux support.
`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private fake native-adapter checks, optimized checked/unchecked C3 suites
and the existing 31 intended compile-time rejections. Native application/check
binaries are rebuilt with compiler checks enabled at the end.

`tests/unit/reverse.c3` executes:

- Both axes, nonzero viewport origin, padding/gaps and start/center/end/space-
  between justification. START/END remain flow-relative in this C3 API; cross
  alignment remains physical and independent of main-axis reversal.
- Weighted grow/shrink, constrained freezing, percentage bases and unshrunk
  overflow. Sizes are resolved before positions are assigned from the far edge.
- Source-order wrap line formation in each axis, unchanged cross-line direction,
  and responsive intrinsic height propagation through a nested reversed wrapper.
- Relative offsets after flow placement; absolute children retain physical
  insets and remain excluded from intrinsic/flex/gap calculations.
- Declaration paint order, overlapping topmost hits and Tab order. Direction
  changes preserve keyed identity/focus while committed hit geometry changes.
  Aborted changes, invalid noncontainer reverse flags and reverse coordinate
  overflow preserve the prior committed paint/hit/focus/identity state.
- Negative leading scroll bounds, initial zero offset, signed clamp/residuals,
  complete content reachability and exact clipped hit geometry. Negative offsets
  persist through keyed rebuilds; candidate clamps publish only on commit.
  Content shrink and switching to forward flow clamp into the new valid range.
- Nested reversed/forward scrollers consume the same signed physical distance
  from deepest target outward. Negative and positive residual routing execute;
  stale hit maps reject between motion and rebuild.

Existing layout/wrap/position/scroll/input, resource and task suites also run.
No interactive window/input/GPU review, broad stress/performance, accessibility,
IME or other-platform qualification is claimed.

## Direction and scroll contract

The existing row/column axis is retained, with a copied reverse flag. Normal
row/column selection clears that flag; call reverse after selecting an axis, or
use the explicit row_reverse/column_reverse helpers. Reverse is only admitted on
a container. The original bounded flex/line sizing algorithms are reused;
placement subtracts each resolved main size from a cursor at the content end.
Justification consumes free space measured from that end. Relative positioning
then applies its physical offsets; absolute positioning is unchanged.

Children are not reordered. Paint/hit precedence, focus order, key paths and
per-line membership retain their existing declaration order. Reverse affects
neither cross-axis line stacking nor text direction. RTL, wrap-reverse, grid,
margins, broader flex sizing and full CSS/Taffy behavior remain open.

ScrollInfo now includes minimum alongside offset and limit. Positive vertical
distance still moves content up. A reversed column may have a negative minimum;
negative distance moves content down toward leading overflow. Ordinary forward
containers retain minimum zero. Existing positive overflow remains independently
represented by limit. Signed offsets/ranges are candidate state until commit,
and the same translated/clipped bounds feed paint and hit testing. Horizontal
scrolling is still unimplemented; reversed-row horizontal overflow is not
claimed reachable through vertical scrolling.
