# Remaining text-service work

T155–T159 deliver fractional shaping, retained styled single/multiline
WindowTextSystem services, isolated-character wrapping/truncation pools and
provider-aware prewarm dispatch. See [API](window-text.md),
[31-operation review](text-service-parity-review.md) and
[combined verification](validation-t156-t159.md). Selected operation labels are
not a global completeness denominator.

The remaining coherent packages are:

1. Missing-grapheme reporting: generation-tagged bounded producer/receiver,
   first-seen deduplication/history, a single checked receiver, enable/disable,
   successful font-change resets and eventual App delivery/subscription lifetime.
   The pinned Windows backend inherits an empty reporting-sink hook; implementing
   the channel must not claim Windows missing-grapheme detection. Its crate-private
   source methods remain visible gaps despite the exported-method review.
2. Stored-glyph line queries and transformations. Source index_for_x,
   closest_index_for_x, x_for_index and font_id_for_index scan captured glyph order;
   native caret/hit queries are different operations. Cursor/splitting/with_len
   services require separate ownership and byte-range semantics.
3. Retained styled GlyphScene painting. Combine original or forced glyph positions
   with per-glyph foregrounds, existing outline/flat-COLR layers, independent
   paint-time line height/alignment reference width, background/decorations and
   scoped underline events. Source partial-glyph/zero-width decoration rules need
   exact reconciliation. T157 styled wrapped packets remain uncached, and its
   paint route has no independent pixel oracle yet.
4. Wider raster formats and integration. SVG/bitmap formats and COLR paint trees
   are not rendered by flat-COLR support. Image-format metadata alone does not
   implement them. Element/editor fractional-size facades and broad typography,
   platform, IME, accessibility and performance qualification remain separate.

Preserve delivered source distinctions: shape_line/layout_line ignore background
changes for shaping boundaries; shape_text includes them. Global multiline clamp
counts soft boundaries, not physical rows. Existing ordinary colored paragraphs
reopen layouts and cannot stand in for retained styled shape_text painting.

Source basis: pinned text_system.rs, text_system/line.rs,
text_system/line_wrapper.rs, PlatformTextSystem and the Windows direct_write.rs
implementation. No replacement completion-hour estimate is supported. Fixed
planning progress remains53% overall /59% Windows, Kit excluded; API coverage
remains unset.
