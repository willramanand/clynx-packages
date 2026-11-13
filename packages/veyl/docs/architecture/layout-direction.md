# Layout direction (RTL) — W2.5A

Status: design 2026-11-13 (research lane). Goes beyond pinned GPUI `f0d896f2`, which has no `direction`. Closes the RTL
half of LAYOUT-09. Blocked on W2 2A (inherited cascade). W2.5C (`writing-modes.md`) builds on these files after merge.

## Problem
Arabic and Hebrew UIs cannot be built today:
- no `direction` style and no logical (start/end) edges;
- the scroll origin is always at the left;
- the paragraph base direction is always LTR;
- `TextAlign.START` always paints at the left.

## Source facts (checked 2026-11-13)
- The kernel is Taffy `=0.15.0` (`native/layout/Cargo.toml`), and it implements CSS `direction` natively
  (`.local/cargo-probe/registry/src/*/taffy-0.15.0/src/`):
  - `Style.direction`: `style/mod.rs:727`, default Ltr at `:883`.
  - Flex main/cross reversal and start/end alignment: `compute/flexbox.rs:698-705,2792-2878`.
  - Grid column order and gutter side: `compute/grid/mod.rs:151`.
  - Block and float: `compute/block.rs:1154-1690`.
  - Absolute static position: `compute/oof.rs:558,817`.
  - self-start/end: `style/alignment.rs:735-745`.
  - The value is set per node and is not inherited.
- The packet has no slot for it:
  - `src/layout/taffy/raw.c3:8-22`: its `direction` field is the flex direction.
  - Decoded at `native/layout/src/rich.rs:115-125`.
  - ABI version 2: `rich.rs:197`, checked at `src/layout/taffy/backend.c3:87`.
- `ui::layout::Direction` already means flex direction (`src/ui/layout/style.c3:5`), so the new type needs another name.
- Bug once RTL lands: the content inset always adds the scrollbar width on the right (`native/layout/src/lib.rs:189`).
  Under RTL, Taffy reserves the gutter on the left (`flexbox.rs:636-638`).
- Scroll range: leading (negative) overflow is only allowed for reversed flex (`src/ui/elements/taffy_layout.c3:354-355`).
  Lists pin `scroll_min_x=0` (`uniform_list.c3:66`, `variable_list.c3:79`).
- Text is DirectWrite `IDWriteTextLayout`:
  - Bidi runs already work (`src/platform/windows/text_glyphs.c3:100-125`, `text_rows.c3:56`).
  - No reading-direction slot is bound (`docs/dwrite-bindings.json`, `IDWriteTextFormat`).
  - Unbounded measuring uses width 1e6 (`taffy_layout.c3:31`); glyph coordinates are guarded at ±1e6
    (`text_glyphs.c3:120`). So RTL leading alignment would put glyphs at about 1e6, at the guard and with lost float
    precision.
- The alignment enums are already logical (`src/text/row_alignment.c3:5`, `src/ui/elements/tree.c3:23`). They are
  applied as left-anchored in three places: `src/ui/elements/text.c3:46-47`, `subpixel_text.c3:106`,
  `taffy_layout.c3:262-283`.
- Editing:
  - Arrow keys move by shaped x, so they are already visual (`ui/elements/text.c3:192`).
  - The unshaped fallback and the word commands are logical (`:189`, `src/text/editing.c3:20`).
  - There is no bidi caret affinity (`src/text/visual_navigation.c3:1-3`).
- `accessibility::TextDirection` exists (`src/accessibility/values.c3:42`, setter `properties.c3:174`) but layout never
  sets it.
- The view cache key compares members by reflection (`src/ui/views/cache_key.c3:7-15`). New Element fields are keyed
  automatically; resolved (inherited) values are not.

## CSS semantics
Adopted:
- `direction: ltr | rtl`, inherited (CSS Writing Modes 4 §2.1). The window root defaults to LTR.
- What direction affects:
  - flex main start for `row` and cross start for `column`;
  - `wrap-reverse` relative to direction;
  - grid column order;
  - `start/end` (unlike `flex-start/left/right`);
  - block-level inline-start and absolute static position.
- Scroll origin at inline-start (CSSOM: x offset 0 shows the right edge and goes negative toward the left). In RTL the
  scrollbar gutter is on the left.
- CSS Logical Properties 1 for margin, padding, inset, border-width and corner radii (`*-inline-start/end`,
  `*-block-start/end`):
  - mapped with the element's own direction;
  - they share storage with the physical properties, and the last write wins.
- `text-align: start | end | left | right | center`, default `start`.
- Paragraph base direction comes from the element direction (UAX#9 higher-level protocol). Text elements can opt in
  to `dir=auto`: first strong L/R/AL character (UAX#9 P2-P3).

Not adopted:
- `unicode-bidi` embed/isolate/bidi-override/plaintext (only the auto opt-in above).
- Automatic icon/image mirroring (opt-in only).
- Cursor mirroring.
- Win32 `WS_EX_LAYOUTRTL` or mirroring of native chrome.
- Flipping anchored-popover corners.
- Split bidi carets or caret affinity.

## Approach
Resolve direction in C3, pack it per node, let Taffy lay out natively, and receive physical boxes. There is no
post-layout mirroring pass. This overrules the wave note: a mirroring pass cannot reproduce auto margins, explicit
grid lines, mixed-direction subtrees, or physical `left/right` insets.

1. Cascade:
   - `LayoutDirection` lives on Element and Refinement.
   - It is resolved in 2A's inherited-property walk, next to text style, and stored in NodeData.
   - The window root default is `Window.set_layout_direction`, default LTR.
2. Logical edges:
   - Element records physical and logical edge writes with a per-edge write sequence.
   - `request_frame_node` (`taffy_layout.c3:130`) resolves them to physical before packing (`layout_values.c3:7`).
   - Mapping table, horizontal-tb: inline-start = left (ltr) or right (rtl); block-start = top.
3. Kernel:
   - `RichStyle.layout_direction:u32` is appended.
   - `rich.rs style()` sets `taffy::Direction`; values >1 are rejected.
   - The gutter side at `lib.rs:189` follows direction.
4. Scroll:
   - At `taffy_layout.c3:354-355`, x is reversed when the flex-relative reversal XOR rtl is true.
   - List rows anchor at the right.
   - `RevealAlign.START/END` on x follow the inline direction.
   - Saved offsets are re-clamped when direction flips.
5. Text:
   - Call DWrite `SetReadingDirection(RTL)` for RTL paragraphs.
   - Unbounded measure layouts use `DWRITE_TEXT_ALIGNMENT_TRAILING`, which is the physical left under RTL, so
     coordinates stay small and ≥0.
   - C3 keeps owning row alignment through one helper, `text::physical_alignment(TextAlignment, bool rtl)`, used at
     all three call sites.
   - Base direction and the auto flag join the line-cache key.
6. Editing:
   - Shaped arrow keys stay visual.
   - The unshaped fallback swaps LEFT/RIGHT in RTL.
   - WORD_LEFT/RIGHT swap in RTL paragraphs (an approximation of visual word movement).
   - Home/End stay logical.
   - The IME caret rect is already physical.
7. Icons and accessibility:
   - `mirror_in_rtl` applies the flip `SpriteTransform{-1,0,0,1,w,0}` (`src/ui/sprite_transform.c3:8`) to
     `Element.picture` (`tree.c3:181`) and SVG paint (`src/ui/svg_paint.c3:7`).
   - Text nodes publish the resolved `TextDirection` unless the semantic description sets one.
8. `dir=auto`: first-strong scan over a Bidi_Class table generated from `UnicodeData.txt`, which is already pinned
   (`tools/bindings/unicode.py:19`). No new download.

## API (C3 values only)
- `enum LayoutDirection : uint { INHERIT, LTR, RTL }` in `ui::elements`.
- Element: `.layout_direction(LayoutDirection)`, `.rtl()`, `.ltr()`.
  Refinement: `.with_layout_direction` (extended bit 13; provisional, see the extended-bit registry in
  [engine-materials.md](engine-materials.md) §Conflicts).
- Logical edge setters:
  - `Element.margin_inline_start/end`, `margin_block_start/end`;
  - the same four for `padding_`, `inset_` and `border_`;
  - `corner_start_start/start_end/end_start/end_end`;
  - Refinement equivalents use extended bits 14-33 (provisional; 2.5A/C reservation moved to 15-39, numbers
    assigned at landing, see the registry in [engine-materials.md](engine-materials.md) §Conflicts).
- `TextAlign` gains `LEFT, RIGHT`, appended so existing ordinals do not change.
- `Element.text_direction_auto(bool=true)`, `Element.mirror_in_rtl(bool=true)`.
- `Window.set_layout_direction(LayoutDirection)`.
- `Tree.resolved_direction(ElementId) -> LayoutDirection?`.

## File map
Existing files:
- `src/ui/elements/`: `tree.c3`, `margins.c3`, `layout_values.c3`, `layout_style.c3`, `taffy_layout.c3`, `text.c3`,
  `subpixel_text.c3`, `uniform_list.c3`, `variable_list.c3`, `scroll_handles.c3`
- `src/ui/style/`: `values.c3`, `builders.c3`, `merge.c3`, `element.c3`
- `src/ui/layout/style.c3`, `src/layout/taffy/{raw,backend}.c3`, `native/layout/src/{rich,lib,retained}.rs`
- `src/text/row_alignment.c3`, `src/text/editing.c3`
- `src/platform/windows/{dwrite,text}.c3`, `src/platform/windows/generated/dwrite_slots.c3`
- `docs/dwrite-bindings.json`, `tools/bindings/{dwrite,unicode}.py`
- `src/ui/svg_paint.c3`, `src/ui/accessibility/description.c3`

New files:
- `src/ui/elements/logical_edges.c3`
- `src/text/base_direction.c3`, `src/text/generated/bidi_strong.c3`
- `native/layout/src/direction_tests.rs`
- `tools/check-layout-native-tests.ps1`: offline `cargo test` with `CARGO_HOME=.local/cargo-probe`
- `tests/{unit,focused}/layout_direction.c3`, `text_direction.c3`, `editor_rtl.c3`
- `tests/renderer/direction_pixels.c3`, `tools/check-direction-pixels.ps1`

Lead-only: `tests/unit/runner.c3`, `config/targets.json`, `docs/port-progress.json`, `docs/validation-*`,
`docs/human-check-backlog.md`. Workbench changes go to 4A.

## Steps (cap 8; one session each)
1. [S] Direction style and cascade: enum, setters, Refinement bit, 2A-walk resolution, window default, query.
   - Check `tests/focused/layout_direction.c3`: `inherit_resolves_from_root`, `child_override_wins`,
     `view_cache_misses_on_ancestor_flip`.
2. [S] Kernel ABI v3: append the field, map it to Taffy, fix the gutter side.
   - Check `direction_tests.rs`: flex row/column/wrap-reverse, grid explicit lines, auto margins, absolute
     left/right, block, nested LTR in RTL, each against hand-mirrored LTR expectations.
   - `rejects_direction_2`.
   - `rtl_scrollbar_gutter_left`, shown failing on the old `lib.rs:189`.
3. [O] Logical edges and corners, last write wins; `TextAlign.LEFT/RIGHT`.
   - Check `layout_direction.c3`: `logical_margin_maps_by_own_direction`, `physical_then_logical_last_wins`,
     `logical_corners_rtl`.
4. [O] Scroll origin: reversal XOR rtl, lists, `RevealAlign` on x, re-clamp on flip.
   - Check `tests/unit/scroll_handles.c3` additions: `rtl_offset_zero_shows_right_edge`, `rtl_min_x_negative`,
     `rtl_reveal_start`, `rtl_list_anchor`.
   - Plus a 1.5A `is_hovered` hit on a scrolled RTL child.
5. [O] Text base direction: DWrite slots, TRAILING measure, `physical_alignment` at the three sites, cache key.
   - Check `text_direction.c3`: `hebrew_start_aligns_right`, `arabic_wrap_rows_right`, `mixed_digits_caret_x`,
     `rtl_trailing_space_row_width`, `coordinates_below_guard`.
   - Missing font: explicit skip, never reported as a pass.
6. [O] RTL editing and `dir=auto`: fallback swap, word swap, Home/End, generated bidi table.
   - Check `editor_rtl.c3`: `left_moves_logical_forward_rtl`, `word_left_rtl`, `home_is_logical_start`,
     `auto_first_strong_hebrew`, `auto_neutral_only_inherits`, `selection_regions_rtl`.
7. [S] `mirror_in_rtl` for picture and SVG; publish a11y direction.
   - Check `layout_direction.c3::icon_flip_transform`; a11y property test `rtl_text_node_direction`.
8. [S] Pixel gate and Q10 hooks.
   - `direction_pixels`: RTL row, scrolled RTL list, right-aligned Hebrew paragraph, flipped icon.
   - Ink bounding-box checks on Vulkan and D3D12. Write the 4A demo brief.
   - Check `pwsh tools/check-direction-pixels.ps1` plus the full wave suites.

## Format bump, security
- Layout ABI 2 → 3:
  - `RichStyle` gets one u32 at the end; `abi(0)=3`; new `abi(18)` = field offset.
  - `compute_v2/v3/cached_v4` all validate version 3; the C3 check is `backend.c3:87`.
  - Retained style equality (`retained.rs:77`) covers the field.
  - No persisted format changes.
- DWrite manifest: add `IDWriteTextFormat.SetReadingDirection` and `SetTextAlignment`, then regenerate the slots.
  Header hashes are unchanged.
- Unicode: the new generated table gets provenance in `docs/unicode-data.json`.
- Security review at the ends of steps 2 and 6:
  - Packet enum bounds are rejected and tested.
  - The first-strong scan is bounded by admitted text length and does not allocate.
  - No new trust boundary.

## Risks
- Taffy 0.15 RTL bugs. Step 2 tests every container type; a failure is fixed in the kernel or reported upstream, never
  patched with a C3 post-mirror.
- RTL trailing whitespace and the paragraph-end caret under TRAILING alignment (step 5 tests).
- Cached views replayed under the other direction. The resolved direction must join 2A's inherited-context key.
- Equal-x carets at bidi run boundaries fall back to byte order (`visual_navigation.c3:1-3`). Known; Q10 reviews it.

## Interactions
- 2A: `direction` is one more inherited value. 2A's walk must accept non-text inherited values; this is a request to
  the 2A design.
- 1.5A / 1.5B: hitboxes, element offsets and content masks stay physical, so they are unchanged.
- 2.5C: extends the logical-edge table with vertical rows and bumps the ABI to v4.

## Verification
- Every step: its focused test with `-Fast`, then without; `check-portable`.
- Steps 2-3: `check-layout-native-tests.ps1` and `check-taffy.ps1`.
- Merge: frozen wave suites, `build-prototype --headless --hidden-verify`, pixels. Each new regression guard is shown
  failing on the old code.
- Human check Q10a (in `docs/human-check-backlog.md`). At 100/150/200%, in the 4A workbench RTL panel:
  - Arabic and Hebrew mixed with Latin and digits in a label, paragraph and editor;
  - arrows, Ctrl+arrows, Home/End, drag selection, IME (Arabic keyboard);
  - an RTL list starts at the right edge and wheel scroll reveals content on the left;
  - mirrored back icon; Narrator reads RTL.

## Open calls (defaults taken)
- D1: Native Taffy direction, not a post-mirror pass. Overrules the wave note.
- D2: Cursors are not mirrored (there are no mirrored Windows IDC cursors and CSS does not mirror them); icons are
  opt-in. Overrules the wave note.
- D3: Root default is LTR. A default taken from the system UI language (`LOCALE_IREADINGLAYOUT`) is a follow-up.
- D4: `RevealAlign` START/END on x are inline-relative. LTR is unchanged.
- D5: The word-movement swap is an approximation; true visual word movement is a follow-up.
- D6: The RTL scrollbar gutter is on the left.
