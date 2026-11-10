# T30: bounded row/column wrapping

Executed on Windows x64, 2026-11-09.

- `tools/check-portable.ps1` and `-Unchecked`: shared core/UI checks pass,
  including new row/column wrap regressions without native backend linkage.
- `tools/check.ps1`: offline generators, five Python tool tests, native ordered
  input regression, focused safe/unchecked suites, compile-time rejection
  fixtures and three presented GPU frames with zero reported GPU errors pass.
  Final application/check binaries are rebuilt with safety enabled.
- Live demo: wide buttons initially share a row; narrowing the native window
  puts each button on a line and moves following content down. Add changes the
  counter, swapping preserves its local count, and Add works in its new line.
  Maximizing restores the horizontal row with count/focus retained. Native
  Alt+F4 closes the reviewed instance; absence from the window list confirmed.

The implementation resolves bases and creates stable sibling-order lines before
per-line grow/shrink/justify. Oversized items own a line. Alignment applies within
each natural cross extent; line gaps are explicit and fixed. Root viewport size
remains authoritative. A wrapping container with content cross size measures
from its assigned main dimension, including remeasurement after main-axis flex.
Intrinsic cross percentages contribute zero; final child percentages use the
assigned box and may overflow. Single-line containers preserve prior behavior.

Checks cover exact fit, oversized/shrinking children, independent last-line grow
and justification, cross stretch/alignment, row auto-height and column auto-width,
padding/gaps, percentages, nested wrapper reflow, maximum sibling lines in a zero
viewport, nonrepresentable geometry, scroll/hit/paint clipping, retained identity
and failed-frame rollback. Runtime validation is retained in optimized builds.

Limits: no reverse wrapping, align-content, per-item alignment, grid, margins,
positioning or full Taffy/CSS sizing. Responsive intrinsic size does not yet
propagate through arbitrary intervening nonwrapping content containers in T30;
T31 adds bounded responsive reconciliation for that case. This is
an original bounded C3 engine increment, not upstream layout parity. Broad
platform/performance/IME/accessibility qualification remains deferred.
