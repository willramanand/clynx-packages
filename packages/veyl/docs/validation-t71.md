# T71: scroll position queries and logical anchors

Executed headlessly on Windows x64, 2026-11-10. Scroll handles now expose physical
edge-item indices, signed logical anchors and strict local visible indices.
Queued anchor restoration keeps an item-relative edge position across layout
changes, using the existing commit-only request path.

## Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters and no project window/DirectWrite/wgpu backend linkage. They do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and the existing 32 intended compile-time
rejections. Native application/check binaries are rebuilt with compiler checks
enabled at the end.

`tests/unit/scroll_queries.c3` executes:

- Top/bottom and left/right queries with nonzero viewport origin, both axes and
  reverse flow. Logical anchors report the signed child-edge displacement from
  the viewport edge. Maximum offsets retain physical signed range conventions.
- Strict rectangular local visibility in declaration order, partial children,
  opposite-edge contact exclusion, overlapping and cross-axis-offscreen children.
  A short caller slice retains every previous element; unused output tail stays
  untouched on success.
- Empty unbound/committed lists return zero edge index/offset and no visible
  writes. Unsorted absolute children use interval coverage and physical following-
  child fallback in gaps, independently of declaration order.
- Leading and trailing anchor restore across preceding size changes on both axes
  and reversed flow. The orthogonal axis stays unchanged. Aborted frames retain
  old offsets/anchors and pending restore requests; commit preserves the saved
  item-relative position. Future indices wait, and impossible positions clamp.
- Stale geometry rejects edge/logical/visible queries without touching caller
  output. Forged axes/edges, nonfinite anchors and wrong app thread reject with
  runtime guards; invalid restore retains request revision and pending state.

Existing ownership, layout, handle, input and native text suites continue to run.
No live window/input/GPU review, gesture/touch, accessibility, real IME, broad
stress/performance or other-platform qualification is claimed.

## Query and restoration rules

edge_item(axis,edge) reads committed local geometry. top/bottom/left/right_item
are convenience methods. Leading coverage uses [start,end), trailing coverage
uses (start,end]. Multiple covering children choose the first declaration index.
In gaps, the physically closest following child is chosen; if none follows, the
furthest preceding edge wins. Empty content returns index zero. This bounded
scan supports unsorted/reversed/wrapped/overlapping layouts without assuming the
sorted child geometry used by the pinned upstream binary search.

visible_items fills a caller-owned uint slice with indices whose positive-area
border rectangles intersect the full local viewport in both axes. Capacity is
checked before writes. This is local rectangular visibility, not occlusion,
ancestor clipping or global window visibility. Edge queries can identify a
following child outside the viewport when the physical edge lies in a gap.

logical_position and its top/bottom/left/right convenience methods return a
copied ScrollAnchor { index, offset }. Offset is signed child edge minus viewport
edge, computed with double intermediates and checked float range. restore_anchor
queues an index/offset plus axis/edge; fresh prepaint geometry restores that
relationship on the selected enabled axis before commit. It follows index
semantics, not keyed identity; use keyed reveal for identity-based targeting.
Missing future indices retain the request and range clamps can prevent exact
restoration. Virtualized list models, scrollbars, gesture policy and broader
scroll facade behavior remain open.
