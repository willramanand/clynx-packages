# Retained window text and isolated wrapping

`WindowTextSystem` is a checked, address-stable service over a caller-owned
`TextSystem` and its line cache. It needs no native window. It provides resolved
single-line layout, styled shaping, cached scalar/em widths and retained multiline
shaping. Fractional sizes remain exact cache inputs.

App `bind_text_system` enables automatic Tree-owned services. Each admitted
`Frame.text_system()` borrows its Tree's service; frame transactions commit or
roll back cache generations, and cached views replay retained usage ranges.
Built-in label, paragraph, color-text and editable-region preparation consumes
this service. See [automatic window text](automatic-window-text.md) for binding,
lifetime and clamp distinctions. Focused portable frame checks passed in Fast;
optimized frozen milestone validation remains pending.

`shape_line` returns a checked `StyledTextLine`. Its layout owns an independent
line lease; decoration snapshots contain copied colors and lengths. Foreground,
underline and strike changes split native shaping; background-only changes do not.
Decoration coalescing ignores font identity. `Atlas.prepare_styled_line` borrows
the original layout and snapshot and stages all paint before atlas publication.
Forced-width lines retain explicit unsupported status on this native Draw route;
the existing positioned-glyph route is separate.

`shape_text` preserves LF consumption, consecutive and trailing empty lines, and
returns a disposable collection of independent `StyledWrappedLine` owners. Its
background boundaries split shaping, as in the pinned source. An optional clamp
counts soft-wrap boundaries across physical lines; zero or an exhausted budget
still keeps an overflowing final row and does not omit subsequent physical lines.
Failed admission restores the previous raw/wrapped cache maps and use lists.
Retained wrapped paint borrows original native layouts and wrap plans; these
styled wrapped paint packets are currently uncached.

Assignment aliases checked leases. Use explicit `clone`, `take`, `release` and
checked weak upgrades where supplied; these conventions do not implement automatic
destruction, compiler-enforced moves or memory safety. Keep the `TextSystem`
header alive until every child is released. Closing a service or clearing its
font cache does not invalidate independently retained layouts. Parent close
refuses live children before cleanup.

`TextSystem.line_wrapper` returns an exclusive mutable `LineWrapperHandle` for
isolated-character wrapping and truncation. Text and inline-element fragments,
grapheme starts, indentation adjustments and truncation run splices follow the
pinned wrapper semantics. Copied results own their text storage. The wrapper pool
has 16 active slots and eight idle caches, keyed by exact font identity and size.
There is no clone or weak API for this mutable handle. Release expires aliases;
font clear expires measurement authority while still permitting release. Copied
font selectors retain their existing source-lifetime requirements.

`TextSystem.prewarm_fonts` resolves and deduplicates font descriptors, then borrows
checked faces synchronously to a private backend hook. The pinned Windows backend
inherits an empty hook, so this operation performs resolution without claiming a
measured warming benefit. Later resolution failure keeps earlier cache effects
and skips the hook.

Source attribution is retained in each adapted module. The
[operation review](text-service-parity-review.md) distinguishes selected behavior
from native missing-grapheme detection, complete paint services and broader platform,
performance, IME and accessibility qualification.

`TextLine.length()` and `StyledTextLine.length()` report logical layout length.
`with_len(uint)` returns an independent checked owner overriding that metadata
only. Source text, glyph indices/positions, widths and decoration spans stay
unchanged, even for zero or a length shorter than existing glyph indices. This
follows pinned `ShapedLine::with_len` for rendering replacement/invisible text.
It does not truncate, split or reshape. C3 caret/selection and `copy_text` still
use physical source-byte bounds; stored glyph-query end fallback uses logical
length. Logical lengths use the C3 facade's uint domain.

Length views explicitly pin their root layout; chained views flatten to the
root. Releasing the source owner or clearing fonts leaves independent views
valid. Length-only views share root raster masks and immutable Atlas keys,
including when a view fills the cache before the original owner. Every view
needs explicit release and consumes bounded line registry capacity; native geometry and font pins release only with the final root owner.
Styled views preserve full original styles/decorations and return the adjusted
layout through `layout()`. Stored `split_at` and forward styled cursors now
preserve captured glyphs and root raster identity; see
[stored transforms](stored-line-transforms.md) for lifecycle, source boundary
rules and explicit limits of native paragraph-only C3 extras.

`ShapedGlyph.is_emoji` stores per-glyph backend classification. Windows uses
color-font capability plus a singleton color translation probe; stored transforms
preserve the bit. T232 passes [optimized frozen validation](validation-automatic-window-text.md).
This metadata does not add SVG, bitmap or COLR paint-tree rendering, or establish
native missing-glyph detection.

Retained wrapped painting accepts a checked optional paint width after its
alignment and phase arguments, without rewrapping or changing measurements.
Shared native row transport preserves fractional X phase while rebasing later
rows. See [API and validation](wrapped-paint-width.md).

Bound Tree text now supports copied ClearType RGB0 coverage, optional renderer
capability and inherited text-rendering modes. Host selects native policy before
preparation and uses grayscale on unsupported or transparent targets. See
[subpixel text and capacity limits](cleartype-text.md).
