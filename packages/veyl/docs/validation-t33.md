# T33: relative and absolute positioning

Executed on Windows x64, 2026-11-09.

Portable checked and unchecked suites pass. Positioning regressions cover
interleaved absolute children excluded from flex weights/gaps/line splitting and
intrinsic sizes; end/percentage/signed insets; constrained opposing-edge fill;
leading-edge precedence; relative descendant translation with retained sibling
flow; all-absolute lists; anchored wrapper measurement; final scroll/hit/paint;
invalid descriptors and failed-frame rollback.

`tools/check.ps1` passes offline generators, Python tool tests, native ordered
input, focused safe/unchecked suites, ownership compile-fail fixtures and three
presented GPU frames with zero reported GPU errors. Final binaries are checked.

Live review: the LIVE badge anchors to the padded counter panel's right edge,
keeps the same inset after narrowing the native window, and does not move the
Clicks label/value. Existing controls wrap below it, and mouse Add still updates
the count. Alt+F4 closes the reviewed instance; window-list absence confirmed.

Public styling uses `.absolute()` / `.relative()` and typed `.left/top/right/
bottom(px(...)/percent(...))`. Setting an edge on a flow descriptor opts into
relative placement. Insets allow finite signed values, reject content/constrained
lengths and resolve percentages against the direct parent's content dimension.
Opposing edges fill a content dimension subject to min/max; explicit dimensions
keep their size. Leading edges win when both are present. Root viewport remains
authoritative. Absolute children retain declaration paint order, ordinary keyed
identity, clipping/focus/action ancestry and vertical scroll extent contribution.

This is not full CSS containing-block/stacking-context positioning. No z-index,
fixed/sticky positioning, margins/grid, transforms or broad platform/performance/
IME/accessibility qualification is claimed.
