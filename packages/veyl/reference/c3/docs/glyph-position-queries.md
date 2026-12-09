# Queries over captured glyph positions

`TextLine.index_for_x`, `closest_index_for_x`, `x_for_index` and
`font_id_for_index` follow the pinned `LineLayout` scans over captured run/glyph
order. Existing native caret/hit/selection APIs remain separate operations.

Index and font results use an explicit `found` value; ordinary absence differs
from a checked lifetime, input or backend fault. X inputs must be finite but may
be negative. Byte-index queries accept every `uint`, including UTF8-interior and
past-end offsets. Ligature interiors do not interpolate native carets.

The scans preserve stored order, including mixed RTL and duplicate origins.
`index_for_x` scans backward and returns absent at or beyond the original width.
`closest_index_for_x` scans forward with ties choosing the previous index; its
single-byte final midpoint rule differs from the multibyte/general final case.
Index-to-X/font queries select the first stored glyph whose index is at least the
requested offset, otherwise original width/absence. Forced lines use effective
glyph positions while retaining their original width.

Font results are checked weak `ShapedFontId` values for actual physical faces,
including fallback faces. They add no retain. An independently cloned line keeps
them usable through font-cache clear; the final line release expires them.
Assignment does not retain ownership.

These bounded C3 values preserve the selected source scans, with explicit finite-X
admission. They do not implement cursor/splitting, native editing semantics or
full text-paint parity. Execution evidence is recorded in
[T160–T162 verification](validation-history.md#validation-t160-t162).
