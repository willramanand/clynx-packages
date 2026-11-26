# TEXT-07 Windows closure review

T250–T253 resolve the previously listed pinned-Windows functional blockers.
The bounded Windows raster/paint slice passed its final combined frozen gate:
1,201 selected inputs, full optimized Windows checked and portable unchecked
suites, plus both optimized group GPU modes. The original TEXT-07 criterion is
earned without changing its scope or the 100-milestone denominator: 62% overall,
69% Windows. This is a planning estimate; global API coverage remains unset.
See [executed validation](validation-group-actions.md) and
[hashed results](group-action-results.json).

| Previous blocker | Delivered scope |
| --- | --- |
| Renderer-selected raster policy and physical glyph integration | T235–T243 add RGB0 extraction, native recommendation/settings, renderer capability/opaque-target checks, checked grayscale fallback and inherited Window/Tree policy. Built-in plain/rich labels, paragraphs, overflow and editors use retained physical glyphs. |
| Emoji origin and monochrome behavior | T244 uses whole-device rounding with half ties toward zero, phase zero, palette colors and foreground-independent black current-color/no-COLR fallback. T252 releases partial color work before one original monochrome recovery attempt. |
| Source correction inputs | T246 adds distinct grayscale contrast and scalar correction; T251 reconstructs encoded ink for RGB helper input while preserving C3 linear output. |
| Overlapping COLR layers and opacity | T253 corrects copied planes, composes ordered layers into one cached polychrome bitmap and applies element opacity once to that group in plain/styled retained paint. |

T253 stages bitmap bytes, image shelf reservations, derived-cache metadata and
Scene quads transactionally. Settings participate in cache reuse; image reset
rebuilds from copied masks, while stale/foreign atlas authority is rejected.
Clipped and unused styled instances still validate their raw sprite contract;
only executed visible glyph operations allocate derived image tiles. Native
font/line owners are unnecessary once copied masks have been captured.

The focused T253 actual-SDK/GPU probe passes eight frames and 163,840 channel
comparisons with zero mismatches and maximum ideal error 1/255. It uses authored
overlapping COLR planes, independent DirectWrite masks and double-precision
composition, including correction, clipping, scale, opacity and source-owner
retirement. Portable checks exercise cache identity/settings/reset and late
failure rollback. The combined frozen gate repeats the GPU probe in checked and
unchecked modes: 16 frames, 327,680 comparisons, zero mismatches, max 1/255.

The source comparison retains these boundaries:

- C3 composes colors in linear space, then encodes straight RGBA into its sRGB
  image atlas. The pinned Windows implementation accumulates encoded color.
  Matching group-opacity behavior does not imply encoded swapchain byte parity.
- Ordinary negative-X placement uses a floor split with nonnegative raster
  phase. The source uses truncation/fract and an unsigned cast; exact negative-X
  placement parity is not claimed.
- Explicit raw Atlas/sprite and whole-line APIs remain C3 routes outside the
  renderer-selected Window policy. Their continued availability does not
  establish that every raw entry point adopts automatic emoji/correction policy.
- The platform raster contract's dilation field is ignored by pinned Windows
  DirectWrite. It is not an additional Windows functional requirement.
- Pinned `direct_write.rs` rasterizes COLR and falls back to black monochrome
  RGBA. Embedded SVG/bitmap glyph images and COLR paint trees are extensions
  beyond that path; image-format classification alone does not render them.

No further pinned-Windows functional blocker was identified in this bounded
review. macOS/Linux adapters, broad font/script/DPI/compositor correctness,
IME/accessibility and performance/release qualification remain deferred and
have not passed. Earlier milestone statements that bitmap/COLRv1 support alone
keeps this Windows slice open should be read with the pinned-source distinction
above.

See [ClearType policy](cleartype-text.md), [emoji group paint](emoji-text.md),
[grayscale correction](grayscale-text.md) and
[RGB inputs/native recovery](active-actions-and-emoji.md). Source basis: Zed GPUI
`window.rs`, `platform.rs` and Windows `direct_write.rs` at
`f0d896f2c18a543335eb155f729d36b624695591` (Apache-2.0), with Microsoft Terminal
MIT correction-helper attribution retained in source.
