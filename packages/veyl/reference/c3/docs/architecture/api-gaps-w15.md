# API gaps W1.5: ranked by what the foundation needs

Status: design 2026-11-13 (research lane). Fork direction applied (`31f8b78`): items are ranked by what FW-D/FW-F and the proof apps (Lumen, Ember & Ash) need, not by parity with upstream. Upstream refs are pin `f0d896f2` and are design references only. Line refs are master `5eb9022`. `w15/15h` (1.5H, still uncommitted in its worktree) edits ~60 files under `src/ui/elements/*` and `src/ui/views/*`, so builders must re-grep after it merges.

## Problem
- The W1.5 queue (1.5B/C/D/E/G, `windows-gate-waves.md:70-97`) came from the parity audit, which has now stopped. Several items are already done, several are dead on Windows, and the real needs are hidden among them.
- FW-B style programs need conditional refinements per state: `:hover :active :focus :focus-visible :focus-within :disabled` (`framework-language.md:159-165`). The engine only swaps hover/pressed background colour at paint time (`tree.c3:186-194,896-900`). `box-shadow` on states has no Refinement field (`framework-language.md:181,184,323`).
- Inline links in wrapped text (sign-in/ToS copy, "Learn more" in settings) can't be built. Text queries reject non-editable nodes (`text.c3:143-157` returns `NOT_EDITABLE`).
- The FW-B `hsl()` colour value, token tints and host-side theme math have no shared colour helpers (`render/color.c3:1-13`, linear RGBA only).

## Re-rank (KEEP = specced below; LATER = backlog with trigger; DROP = parity only; DONE = already in src)

| Item (upstream ref) | Call | Reason |
|---|---|---|
| 1.5B hover/active/focus/in_focus/focus_visible styles (`div.rs:866,1320,1330,1342,1608`; resolution `:3511-3633`) | KEEP S1 | FW-B pseudo-classes; Lumen tile/switch states |
| 1.5B group/group_hover/group_active (`div.rs:797,876,1617`; `GroupHitboxes` `:4145`) | KEEP S2 | `.tile:hover .sub`, i.e. ancestor-state selectors |
| 1.5B group_drag_over/drag_over (`div.rs:1238,1257,3583-3611`) | LATER | no `:drag-over` in FW-B; needs typed payload predicate (`drag.c3`); revisit with drop-target styling |
| (adjacent) Refinement `box_shadow` | KEEP S4 | focus ring = 2-ring shadow (`framework-language.md:184`) |
| 1.5B mouse_position, is_window_hovered (`window.rs:3598,3211`) | LATER | events carry position; state already exists (`pointer.c3:9,21`); expose when a consumer needs it |
| 1.5B modifiers, capslock (`window.rs:3637,3653`) | DONE | `Tree.modifier_state` (`elements/modifiers.c3:5`) carries `caps_lock` (`input/modifiers.c3:8`) |
| 1.5B content-mask / element-offset stacks (`window.rs:4412-4560`) | LATER | only custom paint needs them; plugin paint is later (`framework-abi.md` Plugins v1 behavior-only) |
| 1.5B scroll anchors (`div.rs:4289-4311,1602`) | DROP | covered by `ScrollHandle.reveal(ElementId)` / `Tree.reveal` (`scroll_handles.c3:166,174`) |
| 1.5B restrict_scroll_to_axis (`div.rs:1590,3450-3476`) | DROP | Windows wheel is single-axis per message (`input_wheel.h:13-15`); our chain never maps one axis onto the other (`scroll.c3:60-71`), so it is already restricted |
| (adjacent) vertical wheel → horizontal-only scroller (upstream default `div.rs:3459-3476`) | KEEP W1 (opt-in) | Lumen Shelf / Ember rows are horizontal; mouse users have no Shift |
| 1.5B OngoingScroll::filter (`gestures.rs:45-104`) | LATER | needs precise touchpad deltas and phases; Windows sends LINES only (`input_wheel.h:33`); revisit with 3A / precision touchpad |
| 1.5B first_focus / is_focusing (`interactive.rs:175,210,411`) | DROP | gpui_windows always sets `first_mouse: false` (`gpui_windows/src/events.rs:501,1079`) |
| 1.5B ClickEvent is_right/middle/secondary/standard (`interactive.rs:353-396`) | DROP | data already in `Click.down.button`; is_secondary is macOS ctrl-click |
| 1.5C to_async / Window spawn / spawn_with_priority (`window.rs:2917,2965,2981`) | DONE | `ui/window/async_window.c3:1-95`, `core/async_context.c3:42`, `platform/application/async.c3:1`; parity rows `config/api-parity-map.json:4427-4458` are stale (audit stopped, not fixed) |
| 1.5D set_selected_text_range, text_length_utf16, text_input_editable_range (`platform.rs:2235,2253,2312`) | LATER | pinned Windows never calls them (no `WM_IME_REQUEST`/`IMR_*` in gpui_windows); ours handles composition only (`window.c:388-405`). Trigger: IME reconversion / DOCUMENTFEED, a TSF port, or a Q2 finding |
| 1.5D InputHandler::paste (`platform.rs:2144`) | DROP | no Windows caller; Ctrl+V path already bounded (`platform/windows/clipboard.c3:18-34`) |
| 1.5E TextLayout index/position/bounds/line_height/len/text (`text.rs:834,868,934,939,944,949`) | KEEP T1 | links, static-text hit-testing, a11y text bounds |
| 1.5E InteractiveText on_click/on_hover (`text.rs:985-1260`) | KEEP T2 + T3 | inline links; T3 adds keyboard + a11y (upstream lacks these) |
| 1.5E InteractiveText tooltip per range (`text.rs:1055`) | LATER | 1.5A tooltips confined to own subtree; wait for tooltip-as-layout-root backlog item |
| 1.5E StyledText with_highlights / default_highlights (`text.rs:394,409`) | LATER | search-highlight overlay; static spans already via `styled_label` (`tree.c3:212`) |
| 1.5E with_font_family_overrides (`text.rs:464`) | DROP | per-run fonts already via `Element.font_runs` (`tree.c3:211`) |
| 1.5E line_layouts / line_layout_for_index / wrapped_text / paint_bg/fg (`text.rs:899,922,961,779,784`) | DROP | expose internal layout objects; T1 queries cover the uses |
| 1.5G Hsla + conversions + blend/fade/opacity/grayscale/constants, Rgba blend/opacity, hex parse (`color.rs:58,95,126,194-222,224,334,424-484,525-680`) | KEEP G1 | FW-B `hsl()`/hex values in the C3 compiler (`framework-language.md:196`, planned `framework/compiler/style/css_parse.c3`); host theme tints |
| 1.5G Background/ColorStop opacity, `colors::Colors`, Style::has_opaque_background (`style.rs:621`) | DROP | layer opacity covers; tokens replace Colors; has_opaque_background has no pinned caller |

## Approach (KEEP)
- **H0 hooks.** One small, behaviour-neutral change to `tree.c3` (plus one call each in `hitbox.c3` and `views/cache_nodes.c3`). It adds every Element field and admission call site this doc needs, pointing at stubs in new files. All later steps then live in files the 1.5H2/H3 chain doesn't touch. The lead lands H0 at an H2 step boundary.
- **State styles (S1/S2).** `Element.state_styles(StateStyle[] entries)`, with `StateStyle {StateMask when; ulong group; style::Refinement patch;}`.
  - Resolved inside `Frame.add` before validation (`tree.c3:683-695`). Each entry is applied in slice order via `Element.refine` (`style/element.c3:99`) when all of its `when` bits hold.
  - This matches the FW-B compile target "base + ordered (condition mask, Refinement)" one to one. No upstream-shaped builder sugar.
  - Conditions read committed state for the node's keyed path:
    - hover: committed mouse test via `hovered_in` (`hitbox.c3:86-93`; keyboard modality already suppresses it); false while dragging (`interactivity.c3:97`, upstream `div.rs:3542`).
    - active: pointer down and the press-time hit test contained the node.
    - focus: focused path == path.
    - focus_within: path is the focused path or one of its ancestors.
    - focus_visible: focus && `last_input_was_keyboard` (`hitbox.c3:292`, upstream `div.rs:3534-3539`).
    - disabled: `element.disabled` before resolution.
    - group_hover / group_active: nearest ancestor in the new frame with `Element.group(key)`, then its committed hover/active state. No such ancestor → false.
  - All patches are validated up front, matched or not, so faults never depend on state.
  - Layout-affecting patches are allowed (as upstream).
  - Re-render triggers already exist: pointer move (`pointer.c3:20`), modality flip (`hitbox.c3:195`), focus change.
  - Group keys are kept in a count-bounded side store, not in `NodeData`, to respect the H2 size budget.
- **S3 cached views.** Clone and compare the new slices in `dynamic::Description`. Each cached record stores the per-node matched condition bits; when the current bits differ, replay misses. Until S3 lands, H0 refuses these slices inside cached views (pattern of `TOOLTIP_UNSUPPORTED`, `hitbox.c3:7-8`).
- **S4 SHADOW.** Refinement field `SHADOW` (enum appended, extended bit 13). `Style` gets an inline `ui::BoxShadow[4]` plus a count (Style stores no slices, `values.c3:6`). `Element.refine` copies into inline `refined_shadows`. Admission uses the inline list when the count is non-zero. Never point a slice into the Element's own array, because copying the Element by value moves the array.
- **W1 wheel mapping.** `Element.wheel_to_x()`, copied to `Slot`. In `scroll_by` (`scroll.c3:50-73`), a region that scrolls only horizontally and has the flag takes the remaining vertical delta as horizontal. Whatever it doesn't consume continues to the parents as vertical, so the page scrolls once the row hits its end (browser-like chaining). Opt-in.
- **T1 static text queries.** Built over the committed layout of label, shaped, styled, wrapped and paragraph nodes, using existing primitives: `WrappedLine.hit_text` (`text/line/wrapped_geometry.c3:60`), `StyledWrappedLine.hit_text` (`styled_wrapped_owner.c3:56`), `ParagraphNavigation.hit_text` (`paragraph/navigation.c3:109`). Results are borrowed until the next commit, like `text_value` (`text.c3:159`). Existing editable-only queries stay as they are.
- **T2 text ranges.** `Element.text_ranges(TextRange[])` with `TextRange {uint start,end; ui::Action action; cursor::Style cursor;}`. Ranges must be sorted, non-overlapping and non-empty, on UTF-8 boundaries, at most 64.
  - Click fires when press and release land in the same range (upstream `text.rs:1027-1040`).
  - `Tree.hovered_text_range(id) -> uint?`; a change invalidates the frame.
  - The range cursor wins while hovered.
- **T3 keyboard + a11y for ranges.** Each range becomes a Tab stop. Enter/Space activates it. The focus ring is drawn from the range rects. Each range is projected as a Link semantics node with Invoke mapped to its action. Upstream lacks this; it is needed for a11y.

## Ownership + lifetime (main thread; explicit; no memory-safety claim)
- `state_styles` and `text_ranges` slices are borrowed by `Frame.add` for the call only. Admission consumes `state_styles` (nothing kept) and copies `text_ranges` into a frame side store. Cached descriptions clone both (S3) and free them in `drop_description`.
- T1 results are borrowed until the next `begin`/commit. A stale read returns `FRAME_BUSY`/`STALE_LAYOUT`, never a dangling read.
- G1 types are plain values.

## Format / API
- Nothing is persisted. No native ABI change. Public C3 additions only: Element fields/builders, Tree queries, `render::color` helpers. Element is a source-level value and the FW-A C ABI isn't built yet, so no bump.
- **Bump plan:** `StateMask` bit values (`HOVER=0, ACTIVE=1, FOCUS=2, FOCUS_VISIBLE=3, FOCUS_WITHIN=4, DISABLED=5, GROUP_HOVER=6, GROUP_ACTIVE=7`) and the `TextRange` click/hover semantics become a FW-D bundle contract, so they are frozen now and append-only. Their first encoding gets versioned under the FW-D bundle section. The G1 hex grammar equals the FW-B token grammar.
- Refinement field `SHADOW` is appended after `VISIBILITY` (`values.c3:23-27`, `FIELD_COUNT` 77→78, `EXTENDED_FIELDS` 13→14 bits). Whichever of S4 and 2A lands second renumbers.

## Security review
- No runtime trust boundary in G1/H0/S1-S4/W1/T1/T2. Callers author trees, and caps are enforced at admission (`STATE_STYLE_LIMIT` 32, `TEXT_RANGE_LIMIT` 64, `REFINED_SHADOW_LIMIT` 4) with cap+1 tests.
- G1 hex parsing treats input as untrusted anyway: at most 9 bytes after trim, ASCII hex only, no allocation.
- **Review point T3:** UIA Invoke on Link ranges is input from another process. Validate the committed range index and generation and reuse the element-addressed action path (`accessibility.md` N3). Review effort high.
- FW-D review must re-check the three caps for bundle-authored trees.
- LATER 1.5D note for whoever picks it up: offsets from `IMR_RECONVERTSTRING`/`IMR_CONFIRMRECONVERTSTRING` are untrusted UTF-16. Clamp them to `text_length_utf16`, reject split surrogates, keep `TEXT_LIMIT` 65536 (`input_handler/values.c3:7`).

## File map
New:
- `src/render/color_hsla.c3`
- `src/ui/elements/{state_styles,text_ranges,text_queries}.c3`
- `tests/unit/{color_hsla,state_styles,state_style_cache,wheel_axis,text_queries,text_ranges}.c3` + matching `tests/focused/*.c3`
- `tests/platform/windows/text_range_semantics.c3`

Modify:
- H0: `src/ui/elements/{tree,hitbox}.c3`, `src/ui/views/cache_nodes.c3`
- S3: `src/ui/views/{cache_key,cache_nodes}.c3`, `src/ui/dynamic/element.c3`
- S4: `src/ui/style/{values,merge,element,builders}.c3`
- W1: `src/ui/elements/scroll.c3`
- T1: `src/ui/elements/text_service.c3` (read accessor only)
- T2: `src/ui/elements/{pointer,cursors}.c3`
- T3: `src/ui/elements/focus_tab_order.c3`, `src/ui/accessibility/semantics_projection.c3`

Lead-only: `tests/unit/runner.c3`, `tests/support/main.c3`, `docs/windows-gate-waves.md`, `ROADMAP.md`.

## Steps, Phase A (one session each; cap 7)
1. [S] **G1 colour helpers.** Module `render::color`.
   - API: `struct Hsla {float h,s,l,a;}` (h in turns, 0..1); `hsla()`; constants `black/white/red/green/blue/transparent_black`; `Hsla.to_linear()` (upstream `color.rs:194-222` in sRGB, then `decode_channel`); `Linear.to_hsla()` (`:677-710` on encoded values); `is_transparent/is_opaque`; `opacity/alpha/fade_out`; `grayscale`; `blend`; `Linear.opacity/alpha/blend`; `parse_hex(String) -> Linear?` for `#rgb/#rgba/#rrggbb/#rrggbbaa` (`:224`).
   - Blend: source-over in sRGB-encoded space (D3).
   - Check: `tests/unit/color_hsla.c3` covers primaries, greys and hue wrap at h=1 (`:209`), round-trip error ≤ 1/255 per channel over a 4096-colour grid, blend at a = 0/1/0.5, fade clamping, and hex rejects (`"#12345"`, non-hex, 10+ bytes, non-ASCII, empty). Run focused `-Fast` + full, then `check-portable -Entry tests/focused/color_hsla.c3 -Fast`. These are new APIs, so there is no red-on-old guard; the mutation check is that swapping r/b in `to_linear` turns the primaries test red.
2. [S] **H0 hooks** (after 1.5H merge; lead slots it before H2 step 2).
   - `Element` gains `StateStyle[] state_styles; ulong group; ui::BoxShadow[4] refined_shadows; uint refined_shadow_count; bool wheel_to_x; TextRange[] text_ranges;`.
   - Types and no-op stubs go in `state_styles.c3` / `text_ranges.c3`.
   - `Frame.add`: `element=resolve_state_styles(state,owner,element)!` before `valid_element`. The shadow source is `refined_shadow_count ? refined_shadows[:count] : shadow_styles` in validation, the cap check (`:715`) and the copy (`:577`). Call `admit_text_ranges(...)` after the node is created.
   - `Slot` copies `wheel_to_x`.
   - `track_hit_event` (`hitbox.c3:189`) calls `record_press_states`.
   - `capture_cache_description` (`cache_nodes.c3:25`) faults `STATE_STYLE_UNCACHED` on non-empty `state_styles`/`text_ranges`.
   - Check: full `check-runtime` + `check-portable -Fast` stay green with no behaviour change; `$assert` NodeData size unchanged (H2 `node_budget`); Element size delta printed; the cached-view refusal test is red without the refusal.
3. [O] **S1 own-element conditions.** Per §Approach: up-front patch validation, empty `when` → `INVALID_ELEMENT`, more than 32 entries → `CAPACITY` with the previous commit intact. Legacy `hover_bg`/`pressed_bg`/`focus_ring` stay and win at paint time (documented).
   - Check (`tests/unit/state_styles.c3`):
     - hover patch changes bg + padding, so child bounds shift on the next frame;
     - LEAVE clears hover;
     - active only for a press that started inside;
     - focus vs focus_within on an ancestor;
     - focus_visible after Tab but not after a click, and it clears on the next press;
     - disabled;
     - AND (hover+focus_visible);
     - order (later wins);
     - drag suppresses hover;
     - cap 32/33;
     - patch-fault determinism (an invalid unmatched entry still faults);
     - modality flip sets `app.dirty`.
   - Mutation check: H0 stub restored → hover/focus/active cases red.
4. [O] **S2 groups.** `Element.group(ulong)`, `group_key(String)` (FNV-1a 64, never 0), count-bounded side store, nearest-ancestor lookup, `GROUP_HOVER`/`GROUP_ACTIVE`.
   - Check: row hover tints descendant text; nested same-key → nearest wins; sibling group not matched; missing group → false; group_active while pressed; group+own hover AND; 10k nodes with 1k grouped, admission time vs no groups ≤ 5% (`-O1`, mean of 5).
5. [O] **S3 cached views** (after H2 step 4; see lanes).
   - Clone/compare/drop both slices in Description. Per-record matched bits; a mismatch on replay is a miss. Remove the H0 refusal.
   - Check (`tests/unit/state_style_cache.c3`):
     - cached view with a hover entry updates on hover without a view notify;
     - 3 replays with no state change → 0 rebuilds (counter);
     - caller buffer overwritten after build → replay unchanged;
     - drop frees (TrackingAllocator 0 live);
     - `views/cache_*` + retained-view-cache suites green.
   - Red-on-old: the hover-update case fails with the refusal removed but no bit check.
6. [O] **S4 Refinement SHADOW** (not concurrent with 2A/2.5A edits to `style/*`). Field, inline storage, `with_shadows` (more than 4 → `CAPACITY`), merge replaces the whole list, `Element.refine` / `style_values` round-trip.
   - Check: focus_visible + SHADOW ring painted (quad count + bounds); 5 shadows → `CAPACITY`; style_values round-trip; refined Element copied by value then admitted → correct shadows (guards against the dangling-slice mistake); cache key distinguishes the two lists; `shadows`/`style_refinement` suites green.
7. [S] **W1 wheel → x** (after H0).
   - In `scroll_by`, inside the chain loop: if `slot.scrollable_x && !slot.scrollable && slot.wheel_to_x && remaining_y` and the region did not consume x, then `moved=scroll_step(offset_x,…,remaining_y,&offsets_x[i])`, `consumed_y+=moved`, `remaining_y-=moved`. Leftover vertical delta goes to the parent. Shift+wheel is unchanged (platform already maps it, `input_wheel.h:35`).
   - Check (`tests/unit/wheel_axis.c3`):
     - flag off → x row ignores the vertical wheel and the page scrolls (matches old behaviour);
     - flag on → row scrolls right on wheel-down;
     - at the row's end the remainder scrolls the page;
     - x+y-scrollable region unaffected;
     - `scroll`, `scroll_xy`, `scroll_input`, `uniform_scroll` suites green.
   - Red-on-old for the "flag on" case: proven by dropping the mapping branch.
   - **Phase-A gate in this step:** `check-runtime`, `check-portable -Unchecked -Fast`, `build-prototype --headless --hidden-verify`, implementation notes.

## Phase B (after H2 step 6 merges; cap 3)
- B1 [O] **T1 static text queries.**
  - API: `Tree.text_layout(id) -> TextLayoutInfo? {ui::Rect bounds; float line_height; uint len, line_count;}`; `text_index_at(id,x,y) -> TextIndexHit? {uint index; bool inside;}` (upstream Ok/Err); `text_position(id,uint) -> ui::Point?`; `text_content(id) -> String?`; `text_range_rects(id,start,end,ui::Rect[] out) -> uint?` (new). Faults: `NOT_TEXT`, `INVALID_TEXT` on a non-boundary index; headless without shaping → logical fallback, flagged.
  - Check (`tests/unit/text_queries.c3`): label, 3-line wrap, styled runs, centre align, end-truncation (index inside the ellipsis maps to the cut point), hard-line paragraph, stale-after-begin fault, editable node agrees with `text_hit`.
- B2 [O] **T2 text ranges.** Validation per §Approach plus cap 64, press/release dispatch, hovered query + invalidate, range cursor (`cursors.c3`), refusal lifted via S3 clone.
  - Check (`tests/unit/text_ranges.c3`): click in range fires the action once; press in range A and release in B → none; wrapped link across a line break hit on both lines; hover change invalidates; cursor switches; overlapping/unsorted/split-UTF-8/65 ranges rejected with the frame intact; cached view replay keeps the ranges.
- B3 [O] **T3 keyboard + a11y.** Tab stops inside text, Enter/Space activation, focus ring from rects, Link semantics node per range, Invoke over a validated index.
  - Check: Tab order node → range1 → range2 → next; Enter fires; `tests/platform/windows/text_range_semantics.c3` + `check-native-accessibility` show Link nodes with names/bounds; a stale index from Invoke after a rebuild is rejected (unsupported counter +1, no dispatch).
  - Security review here. Phase-B gate in the same command set.

## Lanes (3 build lanes; one active agent each)
- **Now:** all three lanes are busy (15h, 15s2, 3b3). G1 takes the next free lane. Its files are new only, so it conflicts with nothing. `builder-sonnet`.
- **After 1.5H merges:** H0 (lead-slotted). Then lane A = H2 → H3 chain (owns `tree.c3`, storage, `views/cache_*`, `text_service`, `semantics_*`). Lane B = S1 → S2 → S4. Lane C = W1, then back to the roadmap (2A, 1.5L).
- **Overlaps:**
  - H0 touches `tree.c3`/`hitbox.c3`/`cache_nodes.c3` → only at an H2/H3 boundary.
  - S1/S2 own `state_styles.c3` (H2 step 5 PathId conversion may edit it; whoever lands second converts).
  - S3 shares `cache_key`/`cache_nodes`/`dynamic/element.c3` with H2 steps 4-7 → lead slots S3 at the first H2 boundary after step 4, else after step 7.
  - S4 shares `style/*` with 2A and 2.5A → never concurrent.
  - W1 owns `scroll.c3` (no H2/2.5A overlap).
  - B1 reads `text_service` after H2 steps 3/6.
  - B3 shares `semantics_projection.c3` with H2 step 6 and a11y N2 → after both.

## Verification
- Each step: focused `-Fast` while editing, then full (`pwsh tools/check-focused-runtime.ps1 -Entry tests/focused/<x>.c3 -Include tests/unit/<x>.c3`).
- New features prove their guards with a mutation check (hook stubbed → red). Every cap is tested at limit and limit+1 with the previous commit intact.
- No IME, a11y-client, touch or visual qualification is claimed. B3 adds a Narrator/NVDA link check to human check Q3.

## Risks
- Layout-affecting hover patches can oscillate (hover changes bounds, which un-hovers). Upstream has the same risk. Document it; test a stable case.
- Admission cost on large trees. Measured in S2.
- Two hover paths (legacy paint-time and state styles). Lowering `hover_bg` onto state styles is in the backlog.
- H2 path API churn under S1/S2/T*.
- Truncated/ellipsis index mapping in T1.

## Interactions
- **FW-B spec:** "Conditions: … toggles (own + ancestor `class:`)" (`framework-language.md:164`) should also allow ancestor interaction states, compiled to S2 group entries. Research lane to edit; default accepted here.
- 3A adds a `last_input_was_touch` suppression to S1 hover (upstream `div.rs:3546,3565`).
- 2.5A maps W1 to the inline-end direction under RTL.
- FW-D `@foreach` rows rely on S2 + S3.
- a11y N3 SCROLL_INTO_VIEW reuses `Tree.reveal`.

## Open calls (defaults taken)
- D1 State styles are one ordered list with AND masks, not upstream fixed-order builders (matches the FW-B target).
- D2 Group key is a `ulong` (FNV-1a helper), not a string.
- D3 Blend is source-over in sRGB-encoded space; result alpha follows source-over, where upstream keeps base alpha (`color.rs:58-69`).
- D4 Wheel → x is opt-in, default off (browser chaining), where upstream maps by default.
- D5 Text ranges are sorted and non-overlapping; upstream fires every containing range.
- D6 Caps: 32 state entries, 64 ranges, 4 refined shadows.
- D7 Focus conditions are path-based and need no focus handle; upstream requires `tracked_focus_handle`.
- D8 Legacy `hover_bg`/`pressed_bg` stay and win at paint time.
- D9 1.5D stays LATER even though Q2 exists.

## Follow-ups (LATER backlog)
drag_over / group_drag_over · mouse_position / is_window_hovered queries · content-mask / element-offset for plugin paint · OngoingScroll dominant-axis lock (3A) · IME reconversion / DOCUMENTFEED / TSF (1.5D items + security note) · per-range tooltips · range highlights · lower `hover_bg`/`pressed_bg`/`focus_ring` onto state styles · selectable static text (copy) on T1.

## Implementation notes
- G1 (branch `w15/g1`): `src/render/color_hsla.c3`; tests `tests/unit/color_hsla.c3` + `tests/focused/color_hsla.c3`. Constants are uppercase (`BLACK/WHITE/RED/GREEN/BLUE/TRANSPARENT_BLACK`, C3 const rule); `GREEN` is pure green (h 1/3, s 1, l 0.5), not upstream's darker `green()`. `hsla()` clamps all components to 0..1 (NaN becomes 0). Methods return new values (`fade_out/opacity/alpha/grayscale/blend` do not mutate). `a.blend(b)` = b over a, via a private sRGB-encoded straight-alpha `Encoded`; Hsla and Linear blend share it. `parse_hex` needs a leading `#`; fault is `render::color::INVALID_COLOR`; RGB bytes are sRGB-decoded to linear, alpha stays unencoded, so it equals `srgb()`. No upstream checkout in-tree, so the maths follows `color.rs` as described in this doc. Mutation (swap r/b in `Hsla.to_linear`) turned `primaries` red, restored.
