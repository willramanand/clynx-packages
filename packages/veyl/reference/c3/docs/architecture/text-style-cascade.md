# Inherited text-style cascade — W2 2A

Status: design 2026-11-13 (research lane). Ports pinned GPUI `f0d896f2` `with_text_style` / `text_style()` / rem stacks
onto the retained Tree. Closes the inheritance part of LAYOUT-07. Unblocks W2.5A/C (`layout-direction.md`,
`writing-modes.md`): they add non-text values to the same walk. 2A owns the text-style and rem-size stacks (D4).

## Problem
- There is no automatic cascade (`docs/styles.md:16-20`, `src/ui/style/values.c3:3`, `src/ui/typography/README.md` last
  paragraph). A container's `font()` or `text_align` does nothing for its children. Every label repeats size and color
  (`shaped_label(value,px,color)`, `src/ui/elements/tree.c3:196`).
- rem is a constant 16 (`tree.c3:34`, `layout.c3:15`, `margins.c3:25`, `position.c3:17`, `src/ui/layout/device.c3:6`).
  There is no `set_rem_size`, `with_rem_size` or `with_text_style` (`docs/api-audit/missing-batch1.md:83-87`).
- The only inherited text value (rendering mode) is an ad-hoc scan over all nodes for each text node
  (`src/ui/elements/subpixel_text.c3:36-43`), keyed per ancestor (`src/ui/views/cache_key.c3:55`, `cache_values.c3:40`).
- The view cache compares the authored Element by reflection (`cache_key.c3:7-15,34-46`). Resolved inherited values
  are not keyed, and 2.5A/C need inherited direction and writing mode keyed.

## Source facts (checked 2026-11-13)
Pinned (`.local/gpui-pinned/crates/gpui/src`):
- `text_style()` folds the whole `text_style_stack` over `TextStyle::default()` (`window.rs:2682-2688`).
  `with_text_style(Option<TextStyleRefinement>)` pushes and pops (`:4359-4369`). Deferred draws clone the stack
  (`:4137,4283,4766`).
- The default is black, `.SystemUIFont`, 1 rem, line height phi (`style.rs:485-505`). Line height in pixels is rounded
  (`:554`). `Style.text` is a refinement (`:296`), exposed only when set (`:628`).
- Div pushes its refinement in request_layout, prepaint and paint (`elements/div.rs:2050,2481,2644`). Lists do the same
  (`uniform_list.rs:291,316`, `list.rs:1480,1535`). The text element reads the folded style and rem at layout
  (`elements/text.rs:609-614`) and builds runs from it (`:540,546`).
- rem: `rem_size()` returns the top of the override stack, else the window value (`window.rs:3340-3346`). Also
  `set_rem_size` (`:3349`), `with_rem_size` (`:3386-3399`) and `line_height()` (`:3403`).
- The view cache key holds the resolved text style, bounds, content mask and opacity, but not rem (`view.rs:539-547`).

C3:
- `ui::typography` already ports TextStyle and its refinement: an 18-field mask (`typography/values.c3:16-34`),
  `merge`, and `inherit`, which drops CLIP (`typography/refinement.c3:33-39`). `Element.typography` bakes the style in
  immediately (`typography/element.c3:9-24`).
- `ui::style::Refinement` text bits are 40-49 and 59 (`style/values.c3:30`). `inherit` takes an explicit parent from
  the caller (`style/merge.c3:90-94`). Extended bits 13-35 were reserved by 2.5A/C;
  reservation moved to 15-39, see the extended-bit registry in [engine-materials.md](engine-materials.md) §Conflicts.
- Element stores text as resolved scalars with no presence flags (`tree.c3:89-93`, plus `foreground`, `wrap_text`,
  `text_alignment`, `overflow`, `max_text_lines`). About 40 readers use `node.style.<scalar>`
  (`taffy_layout.c3:31-57,95-116,262-314`, `text.c3:26`).
- A parent is admitted before its children, so `Frame.add` sees the resolved parent (`tree.c3:677-742`). Validation
  (`:688-696`) runs before cache capture (`:718`). The root is admitted in `begin` (`:579`).
- Cache replay re-admits descendants through `frame.add`, then overwrites NodeData with the saved copy except for a
  preserve list (`src/ui/views/cache_nodes.c3:41-66`).

## Semantics
Adopted:
- Pinned fold order: window root refinement, then each ancestor's refinement, then the element's own. Later present
  fields win. Font sub-fields refine independently (existing `merge`).
- Inherited fields: color, font (family, weight, slant, features, fallbacks), size, line height, background, underline,
  strikethrough, white-space, overflow, align, clamp, rendering. CLIP is not inherited.
- Sizes and line heights given in rem resolve against the element's own resolved rem.
- rem is inherited: the window value, overridden per subtree by `Element.rem_size` (pinned `with_rem_size`).
- One inherited context per node. It also carries the later non-text values (direction, writing mode, text
  orientation); enum ordinal 0 means INHERIT.

Not adopted / deviations:
- Values resolve once at admission, not per phase (D1). They are the same in layout, prepaint and paint.
- Hover and active text refinements (pinned `.hover(|s| s.text_color(..))`) are out of scope; C3 hover only changes
  the background.
- A field set nowhere keeps today's Element default (backend line height, wrap off, default font). Only text that
  leaves size or color unset falls back to 1 rem and black (D2).
- Bitmap `label()` (`tree.c3:192`) is not part of the cascade. rem joins the view cache key, unlike pinned (D5).

## Approach
1. `struct InheritedContext { typo::TextRefinement text; float rem; }` lives in the new `inherited.c3`. NodeData gains
   `inherited`, which is what the node passes to its children. Values of absent fields are zeroed so reflection keys
   stay stable.
2. Element gains `typo::TextRefinement text_style` (pinned `Style.text`) and `rem_override`. Unify the setters (D3):
   every text setter writes its scalar, as today, and also its refinement bit. This covers `shaped_label` and
   `text_field` (size and color), `font`, `line_height`, `text_align`, `text_wrap`, `text_overflow`, `text_rendering`,
   `typography()`, and the text bits of `Element.refine`. Own explicit values keep precedence.
3. `resolve_inherited(InheritedContext parent, Element* e)` runs at the top of `Frame.add`, before `valid_element`
   (`tree.c3:688`), and in `begin` with the Tree root context.
   - rem = the override if set, else the parent's rem.
   - text = `e.text_style.inherit(parent.text)`.
   - Resolved scalars are written back for every present field, converting rem to px and rounding line height as
     pinned does.
   - Validation then checks the resolved values: an inherited 10 rem size fails at the child with INVALID_ELEMENT.
   - The authored copy goes to `capture_cache_description` (`:718`), so replay resolves again.
4. All readers stay unchanged because they read resolved `node.style` scalars.
5. Rendering mode comes from `node.inherited.text`, which replaces the scan at `subpixel_text.c3:36-43` (O(n²) → O(n)).
6. rem: `resolve_length`, `margin_value`, `inset_value` and the Metric conversions use the node's rem through a
   node-local copy of `LayoutOptions`. `DEFAULT_OPTIONS.rem_size` only seeds the window default.
7. Cache: `CacheKey.inherited` holds the cache root's `inherited`. That is enough because descendants derive from it
   plus their own keyed authored values. Drop the rendering-mode members from `CacheAncestor`. The restore preserve
   list (`cache_nodes.c3:58-63`) keeps the fresh `inherited` and debug-asserts that it equals the saved one.
8. Scoped stacks for code ported from GPUI elements: `Frame.@with_text_style(typo::TextRefinement; @body)` and
   `Frame.@with_rem_size(float; @body)`.
   - The layer applies only to nodes added in the body whose parent was admitted before the scope opened, so replayed
     descendants are not layered twice (D6).
   - Depth is capped at `DEPTH` (16).
9. Extension contract for 2.5A/C: one Element enum field (0 = INHERIT), one `InheritedContext` member and one line in
   `resolve_inherited`. Reflection keys it automatically.

## API
- `Element.text_style(typo::TextRefinement)` merges into the element's own refinement. Shorthands:
  `.text_size(typo::TextSize)`, `.text_color(ui::Color)`, and `.shaped_text(String)` (shaped text with no own size or
  color).
- `Element.rem_size(float)`, finite in (0,256]. Refinement `with_rem_size` uses extended bit 36
  (provisional; see the registry in [engine-materials.md](engine-materials.md) §Conflicts).
- `Frame.@with_text_style`, `Frame.@with_rem_size`, `Frame.text_style(Node) -> typo::TextStyle`,
  `Frame.rem_size(Node)`, `Frame.line_height(Node)`.
- Window: `set_text_style(typo::TextRefinement)`, `text_style()`, `set_rem_size(float)`, `rem_size()`.

## File map
Existing:
- `src/ui/elements/`: `tree.c3`, `subpixel_text.c3`, `layout.c3`, `margins.c3`, `position.c3`, `taffy_layout.c3`
- `src/ui/style/`: `values.c3`, `builders.c3`, `element.c3`
- `src/ui/typography/`: `element.c3`, `README.md`
- `src/ui/views/`: `cache_key.c3`, `cache_values.c3`, `cache_nodes.c3`
- `docs/styles.md`

New:
- `src/ui/elements/inherited.c3`, `src/ui/window/text_style.c3`
- `tests/focused/text_cascade.c3`, `tests/renderer/text_cascade_pixels.c3`, `tools/check-text-cascade-pixels.ps1`

Lead-only: `tests/unit/runner.c3`, `config/targets.json`, `docs/port-progress.json`, `docs/api-audit/*`. Workbench
changes go to 4A.

## Steps (cap 8; one session each)
1. [O] Context, setter unification, admission resolution (text only; rem still 16).
   - Check `text_cascade.c3`: `child_inherits_container_color_size`, `own_setter_wins`,
     `font_subfields_refine_independently`, `clip_not_inherited`, `inherited_size_too_large_rejects_child`.
   - `absent_everywhere_layout_identical`: node bounds and quads byte-equal to a pre-change fixture.
   - Grep `examples/`, `tests/` and the workbench for containers that now cascade; list every diff.
2. [S] Replace the rendering-mode scan; add `CacheKey.inherited`; trim `CacheAncestor`; restore rule.
   - Check `tests/unit/view_cache_key.c3`: `misses_on_ancestor_text_color`, `hits_when_inherited_equal`,
     `poisoned_absent_fields_still_hit`.
   - Existing rendering-mode tests pass unchanged.
3. [O] Per-node rem at the three length sites and Metric conversion.
   - Check `rem_width_follows_subtree`, `rem_margin_inset_metric`, `rem_text_size`,
     `window_rem_change_relayouts_and_misses_cache`; `check-taffy.ps1`.
4. [O] Paint and layout text fields cascade: background, underline and strikethrough are copied by value into the
   TextRuns path (no borrowed pointer); white-space, overflow, clamp, align. Explicit FontRun/TextRun spans keep
   their own values.
   - Check `underline_inherits`, `explicit_runs_keep_own_color`, `clamp_inherits`, `nowrap_inherits`.
5. [S] Scoped stacks and queries.
   - Check `scope_layers_admitted_nodes`, `scope_applies_once_through_cache_replay`, `scope_depth_cap`,
     `line_height_query_rounds`.
6. [S] Window facade; update `docs/styles.md`, the typography README and the audit rows.
   - Check `window_text_style_root_default`, `set_rem_size_rejects_nonfinite_and_zero`.
7. [S] Gate: `text_cascade_pixels` checks inherited color and size (ink bounding box and color) on D3D12 and Vulkan.
   Write the 4A workbench brief.
   - Check `pwsh tools/check-text-cascade-pixels.ps1` plus the frozen wave suites.

## Format bump, security
- No persisted format.
- No native ABI change: rem resolves to px in C3 before packing, so the Taffy packet is unchanged.
- In memory only, Element, NodeData and CacheKey grow by one `TextRefinement` each.
- No trust boundary, so no security review. The bounds are still tested:
  - rem finite in (0,256];
  - scope depth ≤ 16;
  - resolved size ≤ 128 (existing check).

## Risks
- Behavior change: containers that call `font`, `text_align` or `text_wrap` now cascade. Step 1 lists every change,
  and frozen pixel suites must stay identical unless a diff is reviewed.
- Element size grows (Font is 128 B plus paint), which adds copy cost per add. 4B measures it. The fallback is to keep
  the refinement on NodeData only.
- Weak font handles inside cached contexts: the key compares bits, and an expired font still fails `canonical()` at
  admission.
- Double application on replay: covered by the step 5 test.

## Interactions
- W1.5B ships first. It drops the text-style and rem-size stacks and keeps content mask, element offset, input
  queries and group hover. Both stacks sit in the same admission walk, cache key and rem sites, so one owner avoids
  editing `Frame.add` and `CacheKey` twice.
- 2.5A and 2.5C add direction, writing mode and text orientation through the extension contract. Their
  `view_cache_misses_on_ancestor_flip` tests rely on `CacheKey.inherited`.
- 2.5B: the group flag stays in `CacheAncestor`, and its grayscale override applies after the rendering-mode
  resolution here.
- The batch 2 geometry helper sweep is batched with 2A per the waves note; it is outside this doc.

## Verification
- Every step: its focused test with `-Fast`, then without; `check-portable`. Step 3 also runs `check-taffy.ps1`.
- Merge: frozen wave suites, `build-prototype --headless --hidden-verify`, pixels on both backends. Each new guard is
  shown failing on master, for example `child_inherits_container_color_size`.
- No new human check. The 4A workbench visible review covers it.

## Open calls (defaults taken)
- D1: Resolve once at admission, not with a per-phase stack.
- D2: A field set nowhere keeps the Element default; size and color fall back to 1 rem and black. Pinned defaults
  (phi line height, wrap normal) would change every label.
- D3: Unify the setters, so existing text setters cascade from containers. The alternative is own-only scalars plus a
  separate set of cascade setters (no behavior change, but two APIs).
- D4: 2A owns the text-style and rem stacks; 1.5B owns content mask and element offset.
- D5: rem is keyed in the view cache, unlike pinned.
- D6: A scoped layer applies only to nodes whose parent was admitted before the scope.
