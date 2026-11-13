# Selected TextSystem method review

Historical T144 baseline. T155 subsequently closed the fractional `layout_width`
gap and marks that scoped operation adapted; see [fractional evidence](validation-history.md#validation-t155).
The other thirteen original status labels were not reassessed by that change.

This review compares the pinned `TextSystem` methods at text_system.rs:379–500
with `src/text/system/metrics.c3`, the authored metric-font regressions in
`tests/platform/windows/text_system.c3`, and the synthetic service regressions in
`tests/support/text_system.c3`. The latest frozen Windows and portable runtime
checks executed those cases in checked and optimized modes.

| Source methods | Executed C3 behavior | Remaining differences |
|---|---|---|
| `bounding_box`, `units_per_em` | Copied retained primary-face design metrics; scaled box through `font_measurements` | Checked epoch IDs, bounded main-thread service and explicit faults replace shared synchronized Rust ownership |
| `typographic_bounds`, `advance` | Primary scalar-to-glyph lookup, missing-glyph fault, cached design query and size scaling | Finite positive metric sizes through 128px; platform and complex-font qualification remain |
| `em_width`, `em_advance`, `ch_width`, `ch_advance` | Exact `m`/`0` contour widths versus advances; authored 20px and 15.5px cases distinguish them | Same bounded metric sizes and primary-font behavior; these are not shaped fallback widths |
| `ascent`, `descent`, `cap_height`, `x_height`, `baseline_offset` | Retained signed metrics and source baseline formula `(line_height - ascent - descent)/2 + ascent` | Explicit validation/fault contract; other-platform qualification remains |
| `layout_width` | Original whole-layout scalar width, canonical features/tracking and fallback, independently cached from primary ideal advance | C3 currently accepts integral font sizes; source accepts fractional `Pixels`. General fractional shaping remains a concrete gap |

At T144 the reviewed map kept all fourteen methods **partial**. Similar names alone do
not establish behavior: the original metric font makes `m` width/advance 18/20px
and `0` width/advance 8/10px at 20px; actual OpenType shaping makes primary A's
12px ideal advance differ from its 18px shaped width, while disabling `calt`
returns 12px. A missing primary B still shapes through fallback at 18px.
Native/cache failures, stale IDs, invalid sizes/scalars, source pins and font
clear are exercised separately.

This review does not close `prewarm_fonts`, reusable line-wrapper pooling,
complete WindowTextSystem, per-glyph raster, force-width positioning or missing
grapheme reporting. The lexical inventory remains a checklist, with semantic API
coverage unset and the fixed 52% overall / 58% Windows planning estimate unchanged.
