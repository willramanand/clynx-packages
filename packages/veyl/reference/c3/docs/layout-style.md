# Layout styles and device pixels

The checked `ui::layout` engine executes Taffy 0.15.0 through a private ABI.
T87 maps the layout fields used by pinned GPUI's Taffy adapter; T88 selects it
for default element-frame layout. GPUI's full paint/style-refinement facade
remains open. Source identities and gaps are in the [audit](api-audit.md).

## Copied style values

All values below are C3 descriptions. They hold no text/image/native resources.
Constructors preserve authored logical values; compute resolves a private
device-space candidate without changing `Engine.style(id)`.

| Fields | C3 values and meaning |
|---|---|
| display | Flex/grid/block or `Display.HIDDEN` (Taffy display-none); Element exposes `display_none(bool=true)` |
| width/height, min_size/max_size, basis | `Dimension`: auto, pixels, percentage fraction, rem; `pixels`, `percent`, `rem`, `auto_size` helpers |
| position/inset | Relative/absolute placement; four signed Dimension edges, auto means unset |
| margin | Four signed `Margin` values: pixel/percent/rem/auto; zero defaults to pixel zero |
| padding | Uniform pixel convenience; `has_padding_edges` selects four `Metric` edges instead |
| gap | Pixel width/height convenience; `has_gap_lengths` selects two Metric values instead |
| border/scrollbar_width | Absolute pixel/rem Metrics; percentage strokes/gutters reject |
| intrinsic | Copied logical intrinsic measurement for ordinary leaves |
| grow/shrink | Nonnegative flex weights; `flex_style()` supplies shrink 1, zeroed Style supplies 0 |
| wrap/direction | No-wrap/wrap/wrap-reverse and row/column with independent reversal |
| align_items/align_self | Default, physical start/end, flex-relative start/end, center, baseline, stretch |
| align_content/justify_content | Default, physical/flex start/end, center, stretch, between/evenly/around |
| overflow_x/overflow_y | Visible, clip, hidden, scroll; scroll reserves the specified gutter |
| has_aspect_ratio/aspect_ratio | Optional positive width-to-height ratio |
| columns/rows, column_min/row_min | Repeated grid tracks: zero-min fractional, min-content fractional or zero-min/max-content; count zero leaves the template implicit |
| grid_column/grid_row | Auto, signed line index, or span at each start/end |

`Metric` supports pixel/percentage/rem lengths; border/gutter fields admit only
absolute kinds. A percentage is a ratio: 0.5 means 50%. Minimum size can win a
conflicting maximum, following CSS/Taffy behavior. Ordinals, canonical auto
payloads, finite values and field-specific signed/nonnegative rules are checked
before native construction, including unchecked builds.

Current bounds remain 4096 nodes, depth 256, 64 explicit tracks per axis, spans
1–64 and nonzero line indices −65…65. These limits and the executed fixtures are
not full CSS/grid or performance qualification.

`Element.layout_style(intrinsic)` copies existing Element layout fields into this
description: dimensions/constraints, row/column reversal, wrap, main/cross gaps,
alignment, weights, signed margins and insets. It retains no element resources.
Existing inward borders remain paint-only; they do not become layout borders
through this translation. Pure `clip()` maps to layout Clip so it preserves
automatic minimum sizing; scroll axes map independently to Scroll with zero
gutter unless a Style explicitly requests one. T88 selects the checked engine
for default frame/text/image/list layout. See [frame migration](validation-history.md#validation-t88).

## Device-space pipeline

`Engine.compute` and typed `measured::compute{ContextType}` accept a final optional
`LayoutOptions` argument. Defaults are `{scale=1, rem_size=16, snap=true}`. Scale
and logical rem size must be finite and positive. Explicit `snap=false` is a raw
comparison mode that disables the three rounding phases below; it is not the
default application behavior.

1. Resolve authored rems in logical space, then scale absolute lengths into
   device pixels. Round to nearest integer with midpoint ties toward zero.
   Percentage ratios remain unchanged. Nonzero border strokes retain at least
   one device pixel. Definite available space is scaled without this rounding.
2. Taffy requests leaf measurement in device space. The C3 boundary converts
   known/available dimensions to logical units before invoking the typed
   callback, then rounds its measured size up in device space. Available space
   is finite and signed: padding can exceed an authored box and produce a
   negative content constraint. Known and returned sizes remain nonnegative.
3. Taffy's own rounding stays disabled. Accumulate raw absolute device origins,
   then snap each absolute near/far edge and divide by scale. Shared edges close
   globally; rounded parent positions are never accumulated into child origins.
   Published relative bounds are derived from the final absolute positions.

For a 101-pixel root split equally at 1x, raw children are 50.5 wide; the final
edges produce widths 50 and 51. At 1.25x, the root first snaps to 126 device pixels
and returns width 100.8 logical pixels. A nested child's raw position of 75.75
device pixels snaps to 76 even if its parent independently snaps from 50.5 to 50.

Invalid options, scaled arithmetic, native packets or callback results preserve
previous valid geometry. Original callback faults remain visible and suppress
later user callbacks. Caller callback side effects are not rolled back. Runtime
ownership/busy/epoch checks remain active in unchecked builds.

The executed scope is CPU layout at selected scales, recorded in
[T87 validation](validation-history.md#validation-t87). Actual monitor/DPI changes, text raster/GPU
integration, broad numeric/platform/performance qualification and macOS/Linux
execution remain unrun.

## Element-frame defaults (T88)

Frames use the default checked engine at scale 1 with snapping enabled. The root
viewport and rebased virtual-row allocations remain authoritative; child layout
uses native authored and absolute-edge rounding. The Element facade still exposes
its existing row/column fields; the standalone richer Style/grid API does not
imply a complete public frame styling/refinement facade.

Taffy replaces prototype-specific clamping: center/end overflow can have negative
origins; absolute anchors use the parent padding box; distributed line modes use
the pinned safe physical-start fallback on overflow. Clip preserves automatic
minimum size, while a scroll axis permits shrinking text in that dimension.
Cross-axis auto margins can absorb negative free space. Inferred content-height
lists default to shrink 1 when no shrink weight was explicitly selected;
`shrink(0)` opts out. Fixed-size C3 elements keep their explicit sizing policy.
The inferred callback fills definite available width and preserves natural row
width separately for indefinite measurement and horizontal content metadata.

The C3 mixed-content container overlays own text/image and child flow using
private native grid/flex nodes. Absolute children keep the outer containing
block. Its own content contributes a maximum extent, not an extra child row.
List logical positions/extent retain double precision and are rebased before
native row-subtree solves. Source text slices are restored from copied frame
bytes only during descriptor validation. Paint/input/cache publication stays
commit-only. Runtime numeric guards reject unrepresentable coefficient sums and
resolved dimension/inset/margin arithmetic before publication. This remains a
bounded C3 adaptation, without a complete CSS or upstream element facade claim.
