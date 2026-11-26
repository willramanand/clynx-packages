# Vertical writing modes — W2.5C

Status: design 2026-11-13 (research lane). Goes beyond pinned GPUI `f0d896f2`. Closes the vertical half of LAYOUT-09.
Built after W2.5A merges, because it shares the layout, kernel and edge files. Three slices: C1 layout axis swap,
C2 text, C3 editing. Follow-up phase C4.

## Problem
There is no `vertical-rl` / `vertical-lr`. Layout, shaping, glyph orientation, caret, selection and hit-testing all
assume horizontal lines. CJK vertical UIs (and Mongolian `vertical-lr`) are impossible.

## Source facts (checked 2026-11-13)
- Taffy 0.15.0 has no writing-mode support (no such field in `src/`), so the axis swap is ours.
- The kernel has one retained `TaffyTree` per cache and solves once from `ids[0]` (`native/layout/src/retained.rs:10,99`).
  The measure closure has no access to the tree (`lib.rs:160-179`), so orthogonal subtrees need their own trees.
- Output boxes are parent-relative, with edges (`lib.rs:183-191`). Snapping policy is per solve (`retained.rs:96`).
- The measure packet is physical known/available (`src/layout/taffy/raw.c3:28-33`). C3 text wraps on width
  (`src/ui/elements/taffy_layout.c3:74-128`, `:253`).
- DirectWrite:
  - The renderer is plain `IDWriteTextRenderer` (`src/platform/windows/dwrite.c3:38,135`).
  - `GlyphRun.sideways` is read but not used (`:11`).
  - Glyph raster passes a null transform (`glyph_raster.c3:44,161`) and rejects sideways color runs (`:42`).
  - The raster key has no orientation (`src/text/line/glyph_raster.c3:14`, `glyph_paint_cache.c3:6`).
- Geometry is horizontal:
  - `Caret{x,y,height}` (`src/text/geometry_values.c3:2`).
  - Paragraph up/down are block moves (`src/text/paragraph/navigation.c3:79`).
- Already present: `CursorStyle.IBEAM_VERTICAL` (`src/platform/windowing.c3:14`) and a11y `TOP_TO_BOTTOM`
  (`src/accessibility/values.c3:42`).

## CSS semantics
Adopted:
- `writing-mode: horizontal-tb | vertical-rl | vertical-lr`, inherited (CSS Writing Modes 4 §3.1).
- `text-orientation: mixed | upright | sideways`, inherited (§5.1):
  - `mixed` uses UAX#50 Vertical_Orientation: U/Tu upright, R/Tr rotated 90° clockwise.
  - `upright` stacks every glyph.
  - `sideways` rotates the whole line.
- `direction` in vertical modes: the inline axis runs top-to-bottom (ltr) or bottom-to-top (rtl).
- Flex `row` follows the inline axis (vertical on screen); grid columns run along the inline axis.
- Logical properties map per WM4 §6 (the 2.5A table plus vertical rows).
- Orthogonal flows (§7.3): when the inline size is indefinite, the available inline size falls back to the viewport
  extent.
- Scroll origin at block-start: the right edge for `vertical-rl`.
- Underlines rotate with the line and sit on the line-under side.

Not adopted (C4 candidates):
- `text-combine-upright` (tate-chu-yoko).
- `sideways-rl/lr` writing modes.
- Ruby and `text-emphasis`.
- Central/vertical baseline alignment: falls back to `start`.
- Deprecated `glyph-orientation-vertical`.
- Mongolian shaping qualification.

## Approach
Everything internal works in a logical frame (inline = x, block = y). Conversion to physical happens only at the
kernel output, the text-backend boundary and paint/hit-test.

C1 layout:
1. `WritingMode` and `TextOrientation` are resolved in 2A's walk, like 2.5A. `RichStyle.writing_mode:u32` is packed.
2. The kernel splits the tree into flow segments: maximal subtrees that share an axis. Parallel flips (`vertical-rl` in
   `vertical-lr`, RTL in LTR) stay in one segment, because the mapping is relative to each parent.
3. Each segment's Taffy styles are built in logical units:
   - width↔height for size, min, max, basis and aspect ratio;
   - margin and inset are mapped by the parent's mode;
   - padding, border, gap, overflow and scrollbar are mapped by the node's own mode;
   - `direction` passes through, so Taffy RTL becomes inline reversal.
4. An orthogonal segment root:
   - appears in the outer tree as a leaf with its physical outer styles;
   - its subtree goes into a separate inner `TaffyTree` owned by the Cache;
   - the leaf's measure transposes known/available sizes, applies the viewport fallback and solves the inner tree;
   - the final inner solve uses the size the outer tree assigned.
5. Output mapping runs top-down, relative to the parent:
   - `vertical-lr`: x = ly, y = lx.
   - `vertical-rl`: x = P_w − ly − lh, with y unchanged.
   - Sizes swap; BoxEdges rotate by table.
   - Snapping happens after mapping, and scrollbar gutters are fixed back to their physical side.
   - C3 only ever sees physical BoxBounds.
6. Measure callbacks receive physical packets because the kernel transposes back. C3 measures vertical text with the
   available height as line length and returns a physical size.
7. Scroll: `vertical-rl` reverses x (extends the 2.5A helper). The wheel stays physical.

C2 text:
1. Native DirectWrite vertical layout:
   - `SetReadingDirection(TOP_TO_BOTTOM | BOTTOM_TO_TOP)` + `SetFlowDirection(RIGHT_TO_LEFT | LEFT_TO_RIGHT)`;
   - `IDWriteTextFormat1::SetVerticalGlyphOrientation(DEFAULT = mixed, STACKED = upright)`;
   - `sideways` = a horizontal layout rotated 90° clockwise.
2. The renderer callback also implements `IDWriteTextRenderer1` to get `orientationAngle`. The per-glyph transform
   comes from `IDWriteTextAnalyzer2::GetGlyphOrientationTransform(angle, isSideways)`.
3. One boundary file converts DirectWrite results to the logical frame. `text::` wrap, rows, alignment, regions, carets
   and navigation stay unchanged, in logical units. `ShapedRun` gains `orientation` (quarter turns).
4. Raster:
   - `GlyphRasterOptions.orientation` keys the raster caches.
   - DirectWrite analysis runs with the rotation matrix.
   - Rotated runs use grayscale instead of ClearType, because the subpixel order no longer matches.
   - Sideways COLR runs go through `TranslateColorGlyphRun` with the transform, which lifts the `:42` reject.
5. Paint maps logical glyph origins through `text::WritingFrame` (quarter-turn plus offset) before placing sprites.
6. Fallback if the C2 probe fails: own UAX#50 runs from pinned `VerticalOrientation.txt` (`tools/bindings/unicode.py`),
   plus `vert/vrt2` typography features and sideways design advances (`IDWriteFontFace1::GetDesignGlyphAdvances`).

C3 editing:
1. The logical caret becomes a physical horizontal bar. Hit-tests map back through the inverse frame. Selection regions
   are mapped.
2. Key mapping:
   - Up/Down = previous/next grapheme (visual inline).
   - `vertical-rl`: Left/Right = next/previous line, via `navigation.vertical()`.
   - `vertical-lr`: Left/Right = previous/next line.
   - Home/End are unchanged; Ctrl+Up/Down move by word.
3. `IBEAM_VERTICAL` cursor over editable vertical text. The IME composition rect is physical, beside the column.
4. A11y publishes `TOP_TO_BOTTOM` or `BOTTOM_TO_TOP`.

## API (C3 values only)
- `enum WritingMode : uint { INHERIT, HORIZONTAL_TB, VERTICAL_RL, VERTICAL_LR }`
- `enum TextOrientation : uint { INHERIT, MIXED, UPRIGHT, SIDEWAYS }`
- Element: `.writing_mode()`, `.vertical_rl()`, `.vertical_lr()`, `.text_orientation()`.
  Refinement: extended bits 34-35 (provisional; numbers assigned at landing, see the registry in
  [engine-materials.md](engine-materials.md) §Conflicts). Window: `Window.set_writing_mode`.
- `text::CaretRect{x,y,width,height}` via `Atlas.caret_rect(..., WritingMode)`. `Caret` stays as it is for
  compatibility.
- `Tree.resolved_writing_mode(ElementId) -> WritingMode?`

## File map
Existing files:
- `native/layout/src/{rich,lib,retained}.rs`, `src/layout/taffy/{raw,backend}.c3`
- `src/ui/elements/`: `layout_values.c3`, `taffy_layout.c3`, `text.c3`, `logical_edges.c3` (from 2.5A), `cursors.c3`
- `src/ui/style/{values,builders,merge,element}.c3`
- `src/platform/windows/{dwrite,text,text_glyphs,text_rows,glyph_raster}.c3`
- `src/text/line/{glyph_raster,glyph_values,glyph_paint_cache}.c3`, `src/text/{geometry_values,visual_navigation}.c3`,
  `src/text/paragraph/navigation.c3`
- `src/ui/{line_glyphs,glyph_sprite}.c3`
- `docs/dwrite-bindings.json`, `tools/bindings/dwrite.py`

New files:
- `native/layout/src/{segments,writing_mode_tests}.rs`
- `src/platform/windows/text_vertical.c3`
- `src/text/writing_frame.c3`
- `tests/{unit,focused}/writing_mode_layout.c3`, `vertical_text.c3`, `editor_vertical.c3`
- `tests/platform/dwrite_vertical_probe.c3`
- `tests/renderer/vertical_text_pixels.c3`, `tools/check-vertical-pixels.ps1`

## Steps (cap 8; one session each)
C1 — layout
1. [O] Style, cascade, ABI v4; kernel transposition for single-segment trees.
   - Check `writing_mode_tests.rs::transpose_identity`: on random trees,
     layout(vertical-lr, S) == transpose(layout(horizontal, T(S))), and vertical-rl == x-mirror of that.
   - Check `tests/focused/writing_mode_layout.c3`: `root_vertical_rl_boxes`, `rejects_mode_3`.
2. [O] Orthogonal segments with nested trees, viewport fallback and stats.
   - Check `writing_mode_tests.rs::{vertical_in_horizontal, horizontal_in_vertical, two_level}`.
   - Extend `retained_graph_matches_fresh_tree_through_many_reconciliations` with random modes.
3. [S] Vertical rows in the logical-edge table; block-axis scroll origin; gutter fix-up.
   - Check `writing_mode_layout.c3`: `margin_block_start_rl_is_right`, `rl_scroll_origin_right`, `rl_gutter_physical`.

C2 — text
4. [O] DirectWrite vertical probe. Record the coordinate frames of metrics, hit-test, draw callbacks, angles and the
   sideways flag in the implementation notes, then choose native or fallback (V1).
   - Check `tests/platform/dwrite_vertical_probe.c3` asserts the recorded facts.
5. [O] Bindings, `IDWriteTextRenderer1`, logical conversion boundary, `ShapedRun.orientation`, the three orientations.
   - Check `vertical_text.c3`: `kanji_upright`, `latin_sideways_mixed`, `brackets_vert_alternate`
     (different glyph id), `upright_stacks_latin`, `column_measure_physical`.
   - Missing font: explicit skip.
6. [O] Rotated raster key and matrix; grayscale for rotated runs; paint mapping.
   - Check `tools/check-vertical-pixels.ps1`:
     - sideways "A" ink box is the transpose of its horizontal render;
     - upright 漢 ink matches its horizontal render;
     - the column flows right to left;
     - run on Vulkan and D3D12.

C3 — editing
7. [O] Caret rect, hit-test inverse, regions, key map, IBEAM_VERTICAL, IME rect.
   - Check `editor_vertical.c3`: `down_next_grapheme`, `left_next_line_rl`, `hit_round_trip`,
     `selection_region_column`, `ime_rect_beside_column`.
8. [S] A11y direction; 4A demo brief; full suites; implementation notes.
   - Check the a11y property test `vertical_text_node_direction`, plus the frozen wave.

If V1 falls back to own shaping, steps 5-6 split and C2 becomes its own phase (cap kept).
C4 follow-up: `text-combine-upright` (inline atomic upright box, horizontal mini-layout compressed to 1em),
`sideways-rl/lr`, wheel remapping, logical anchors, Mongolian qualification.

## Format bump, security
- Layout ABI 3 → 4: `RichStyle.writing_mode` u32 appended, new `abi(19)`. `cache_abi(0)` 4 → 5 because the stats
  array gains segment counters. `MeasureMeta` is unchanged.
- DWrite manifest additions: `SetFlowDirection`, `IDWriteTextFormat1.SetVerticalGlyphOrientation`,
  `IDWriteFactory.CreateTextAnalyzer`, `IDWriteTextAnalyzer2.GetGlyphOrientationTransform`. The `IDWriteTextRenderer1`
  callback table is hand-written, like the existing one.
- Raster key change is in-memory only; nothing persisted.
- Security review at the ends of steps 2 and 5:
  - `writing_mode > 2` is rejected.
  - Segment count ≤ node count and depth ≤ `DEPTH_LIMIT`.
  - Transposed measurements are validated like current ones.
  - DirectWrite angles are bounded 0..3; transform entries must be finite.
  - Each mitigation is tested.

## Risks
- DirectWrite coordinate conventions are unverified. The step 4 probe settles them before any build work.
- Cost of orthogonal measures: each measure call solves an inner tree. Mitigation: Taffy's per-node cache plus segment
  stats; A/B in 4B.
- Rotated glyph quality without ClearType; fonts without vertical metrics (DirectWrite synthesizes them).
- Vertical IME candidate window placement can only be checked by a human.

## Interactions
- 2A: `writing-mode` and `text-orientation` are inherited. Both join the inherited-context cache key, and orientation
  joins the line-cache key.
- 1.5A: hitboxes stay physical. Text hit-tests map through the inverse frame.
- 2.5A: reuses the logical edges, scroll helper and ABI path.
- 2.5B: none.

## Verification
- Every step: focused test with `-Fast`, then without; `check-portable`.
- Steps 1-3: `check-layout-native-tests.ps1`. Steps 6-8: pixel scripts.
- Merge: frozen wave suites. Guards are shown failing on old code.
- Human check Q10b, at 100/150/200% in the 4A vertical panel:
  - Japanese `vertical-rl` paragraph with Latin, digits, 「」、。ー;
  - upright vs sideways orientation;
  - caret, selection and arrow keys;
  - MS-IME composition and candidate window beside the column;
  - scroll starts at the right edge;
  - `vertical-lr` sample; Narrator reading.

## Open calls (defaults taken)
- V1: Native DirectWrite vertical shaping; own UAX#50 shaping only if the probe fails.
- V2: `text-combine-upright` is out of scope here and goes to C4.
- V3: Rotated glyphs render grayscale.
- V4: The wheel stays physical.
- V5: Vertical baseline alignment falls back to `start`.
- V6: Orthogonal fallback is the viewport extent (WM4 §7.3).
- V7: Scrollbars stay physical.
