# Stored line splits and forward cursors

`TextLine.split_at(uint)` and `StyledTextLine.split_at(uint)` return prefix and
suffix owners. `TextLineSplit.dispose()` / `StyledTextLineSplit.dispose()` release
both; use each field's `take()` to transfer an individual owner. Splits preserve
captured glyph IDs, run order, physical fonts, baseline/size and the source
boundary advance. Suffix glyph X positions and UTF8 byte indices are rebased;
styles/decorations are partitioned, including zero-length runs. No fragment is
reshaped, so a split inside a ligature can leave its full glyph in the prefix
and a suffix with text but no glyph. Signed source advances are preserved.

`StyledTextLine.cursor()` creates a checked `StyledLineCursor` owner.
`take_until(uint)` returns bytes since the previous boundary, and `x_offset()`
reports the original boundary X. Boundaries must be increasing or equal,
within the original text and on UTF8 scalar starts. A distinct logical length
from `with_len` rejects cursor creation with `ADJUSTED_LINE_CURSOR`, matching
the source precondition; direct splits preserve valid adjusted suffix lengths.
Ordered glyphs advance through runs/glyphs/decorations without rescanning
emitted glyphs. Visually reordered runs use sequential splits of the remainder.
Zero decorations at a cursor boundary are emitted once, including a repeated
zero-byte boundary. Output allocation/publication failure leaves progress
unchanged for retry.

Assignment aliases one checked lease. Explicit cursor `clone()` retains an
independent lease sharing the same forward progress; it does not fork traversal.
Use explicit `take`, `release`, `dispose` and checked weak upgrades. Cursor and
fragment owners pin original native/font resources through source/service
release and font-cache reset. The parent TextSystem must stay alive and refuses
shutdown while children remain. These conventions do not imply automatic
retains/destructors, compiler-enforced moves, memory safety or OS sandboxing.

Fragments render through `Scene.prepare_line_glyphs` or
`Scene.prepare_styled_line_glyphs`, sharing root raster masks and Atlas identity.
Native paragraph-only C3 extras (snapshot/projected cluster geometry, native
caret/hit/selection, wrap and legacy whole-line bitmap Atlas preparation) return
`STORED_LINE_GEOMETRY_UNAVAILABLE` for fragments. A stored glyph fragment is not a
new native paragraph; substituting reshaped substrings would alter its glyphs.
Source stored-glyph X/index/font queries and GlyphScene paint remain supported.

Source: pinned GPUI line.rs and line_layout.rs,
f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
C3 uint ranges, bounded owner/storage capacity, explicit lifecycle and optional
fault results adapt source usize/Arc/borrow/panic behavior.

Transforms preserve the current C3 captured-glyph value domain. Wider emoji/
glyph-format metadata and text-service/application integration remain open.
