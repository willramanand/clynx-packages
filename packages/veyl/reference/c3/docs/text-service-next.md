# Remaining text-service work

T155–T162 deliver fractional shaping, retained styled single/multiline
WindowTextSystem services, isolated-character wrapping/truncation pools and
provider-aware prewarm dispatch, captured-glyph queries, reporting transport and
fractional Element/editor sizes. See [API](window-text.md),
[31-operation review](text-service-parity-review.md) and
[latest combined verification](validation-history.md#validation-t160-t162). Selected operation labels are
not a global completeness denominator.

Current status and remaining packages:

1. Automatic per-window integration is implemented in T228–T230: App binding,
   Tree-owned services, frame begin/abort/commit and cached-view usage replay.
   Built-in labels, paragraphs, color text and editable regions consume the
   retained service. See [automatic window text](automatic-window-text.md).
   Complete optimized Windows/portable checks pass the corrected 1,123-input
   [frozen milestone](validation-automatic-window-text.md). App callback binding and delivery
   are documented in [App reporting](app-missing-glyphs.md).
2. Backend missing-grapheme detection according to platform support. The pinned
   Windows sink remains no-op; reporting transport and injected callback tests
   do not establish actual detection. Broader platform reporting remains open.
3. Retained styled wrapping and wider painting integration. Single-line
   GlyphScene painting has independent SDK-origin/mask and authored-decoration
   pixel checks, including forced positions, alignment and logical length views.
   T233/T234 add [paint-width overrides](wrapped-paint-width.md) and independent
   SDK-mask/offscreen multiline comparisons, including a corrected fractional
   row-rebasing phase bug. Broader phase/scale/script/platform qualification
   remains separate. Packet caching is a C3 optimization opportunity, rather
   than a requirement of the pinned paint method itself.
4. Wider raster formats and integration. T235–T243 add copied ClearType RGB0,
   optional dual-source GPU blending, source-default Window/Tree mode policy,
   checked grayscale fallback and real prototype integration. See
   [subpixel text](cleartype-text.md). T244 adds source whole-pixel emoji origins
   and foreground-independent black no-COLR fallback; see [emoji paint](emoji-text.md).
   T246 adds [retained grayscale correction](grayscale-text.md). Legacy whole-line
   raw APIs remain available separately. T251/T252 add source RGB correction
   inputs and automatic native color-error recovery; see
   [fidelity evidence](active-actions-and-emoji.md). T253 composes corrected COLR
   planes into one cached polychrome group before element opacity; focused
   SDK/GPU validation and the final combined frozen native/portable gate pass.
   The [TEXT-07 Windows closure review](text07-closure.md) identifies no additional
   pinned-Windows functional blocker in this bounded slice. Pinned Windows
   direct_write.rs719–741 explicitly rasterizes COLR only;834–849 falls back to
   monochrome black RGBA. Embedded SVG/bitmap glyphs and COLR paint trees are
   extensions beyond that pinned Windows raster path, rather than Windows parity
   blockers. Image-format metadata alone does not implement them. T232 adds
   per-glyph `ShapedGlyph.is_emoji` classification
   on Windows, with optimized frozen native validation. Classification
   does not provide these painting formats. The source dilation field is ignored
   by Windows DirectWrite and adds no Windows functional blocker. C3 retains
   explicit raw Atlas/whole-line routes outside renderer-selected Window policy,
   linear color composition and negative-X floor-split placement; see the closure
   review for these adaptations. Broad typography,
   platform, IME, accessibility and performance qualification remain separate.

Preserve delivered source distinctions: shape_line/layout_line ignore background
changes for shaping boundaries; shape_text includes them. Global multiline clamp
counts soft boundaries, not physical rows. Automatic built-in paragraph/color
preparation now uses the retained service; its physical-row clamp remains distinct
from raw retained styled `shape_text` painting and its soft-boundary clamp.

Source basis: pinned text_system.rs, text_system/line.rs,
text_system/line_wrapper.rs, PlatformTextSystem and the Windows direct_write.rs
implementation. No replacement completion-hour estimate is supported. Fixed
planning progress is 62% overall / 69% Windows, Kit excluded; API coverage
remains unset.
