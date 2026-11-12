# Remaining text-service work

T155–T162 deliver fractional shaping, retained styled single/multiline
WindowTextSystem services, isolated-character wrapping/truncation pools and
provider-aware prewarm dispatch, captured-glyph queries, reporting transport and
fractional Element/editor sizes. See [API](window-text.md),
[31-operation review](text-service-parity-review.md) and
[latest combined verification](validation-t160-t162.md). Selected operation labels are
not a global completeness denominator.

The remaining coherent packages are:

1. App missing-grapheme delivery: callback replacement, generation-aware
   subscriptions, persistent receiver/task lifetime and foreground delivery after
   layout. The channel, history and font-reset lifecycle are implemented. The
   pinned Windows backend still inherits an empty sink hook; transport does not
   imply Windows detection. C3 App currently needs an explicit TextSystem binding.
2. Application integration after stored-line transformations. Captured-glyph
   queries, logical with_len, stored split_at and forward cursors are delivered
   through checked owners and GlyphScene painting. See stored-line-transforms.md
   for native paragraph-only C3 extras unavailable on fragments. Cache frame
   hooks remain caller-driven; UI Frame/Window does not automatically invoke them.
3. Retained styled wrapping and wider painting integration. Single-line
   GlyphScene painting has independent SDK-origin/mask and authored-decoration
   pixel checks, including forced positions, alignment and logical length views.
   Broader phase/scale/platform qualification remains separate. T157 styled
   wrapped packets remain uncached, and their paint route still needs an
   independent pixel oracle.
4. Wider raster formats and integration. SVG/bitmap formats and COLR paint trees
   are not rendered by flat-COLR support. Image-format metadata alone does not
   implement them. Broad typography,
   platform, IME, accessibility and performance qualification remain separate.

Preserve delivered source distinctions: shape_line/layout_line ignore background
changes for shaping boundaries; shape_text includes them. Global multiline clamp
counts soft boundaries, not physical rows. Existing ordinary colored paragraphs
reopen layouts and cannot stand in for retained styled shape_text painting.

Source basis: pinned text_system.rs, text_system/line.rs,
text_system/line_wrapper.rs, PlatformTextSystem and the Windows direct_write.rs
implementation. No replacement completion-hour estimate is supported. Fixed
planning progress is61% overall /68% Windows, Kit excluded; API coverage
remains unset.
