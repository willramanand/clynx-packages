# Accessibility — F16/F17 engine-owned tree (PROPOSAL)

Status: proposal 2026-11-13 (research lane). Scope phased (user 2026-11-13): **NOW** = engine hooks built with
FW-D/FW-F (ids, semantic fields, actions as engine events, OS-free snapshot tests). **FW-A11Y** = later milestone
after FW-F, blocks FW-I + public release: UIA provider integration, text pattern, IME interplay, qualification.
Inputs: F15-F17 ([framework-direction.md](framework-direction.md)), FW-B §Accessibility attributes
([framework-language.md](framework-language.md)), FW-A threading/events ([framework-abi.md](framework-abi.md)),
existing [portable model](../accessibility.md), [element integration](../../src/ui/accessibility/README.md),
[native bridge](../../native/accessibility/README.md). Nothing here is qualified; no AT result is reported passed.

## Problem
- Engine draws every control (F15) → screen readers see only pixels unless engine builds the tree (F16).
- GPUI core already has a bounded portable model + AccessKit/UIA bridge, but framework runtime (FW-D) has no
  mapping markup nodes → semantics, no shared node identity with keyed patches/inspector, and only Click/Focus/Blur
  builtin actions. Missing hooks now → retrofit through every control later.
- F17: text input needs UIA TextPattern + IME interplay (FW-A11Y; NOW keeps the hooks).

## Source facts (checked 2026-11-13)
Exists:
- Portable model: all 182 AccessKit 0.24.1 roles (`src/accessibility/values.c3:24`), 22 actions (`:25`), fixed
  `NODE_LIMIT=256` (`:14`), value `Snapshot` ~780 B/node copied by value (`:58,79`). Builtin fallback only
  `NONE,CLICK,FOCUS,BLUR` (`:95`); Click fallback = pointer pair at node center (`actions.c3:88-97,104`).
- Stable ids: checked ElementId generations → monotonic NodeId (`src/ui/accessibility/semantics_projection.c3:13`);
  remove/reintroduce → new incarnation; action stamps {tree,revision,id,incarnation}.
- Semantics staged with the scene; semantic failure aborts scene commit (`src/ui/elements/tree.c3:958,995`;
  `semantics_projection.c3:73,101`; element README).
- Element authoring: `SemanticRef` on Element (`tree.c3:47`), `Semantics` spec (`ui/accessibility/values.c3:12`),
  fluent `role/aria_label/...` (`builders.c3:6-17`). Editor projection: synthetic TextRun, grapheme lengths,
  selection; `Control.edit` handles SetValue/ReplaceSelectedText/SetTextSelection (`editor.c3:38`).
- Action routing: `ui::accessibility::window::dispatch` → `Tree.dispatch_accessibility` → custom handler or builtin;
  Click → ordinary pointer dispatch, Focus/Blur → focus ops (`window.c3:8-33`, `semantics_dispatch.c3:22`).
- Native: Rust cdylib `native/accessibility` on exact Zed-pinned `accesskit 0.24.1` / `accesskit_consumer 0.38.0` /
  `accesskit_windows 0.34.0` (`pin.json`; MIT OR Apache-2.0, notices in `third_party/accessibility/`). Private ABI2
  fixed packet (`include/accessibility.h`, `A11Y_NODES=256`). Full TreeUpdate per publish (`model.rs:96,125`;
  `bridge.rs:117-123`). UIA threads only enqueue into a 128-entry FIFO → posted wake → owner drains
  (`bridge.rs:60-72`); every FFI entry checks owner thread (`ffi.rs` `hold`).
- Platform plumbing: `src/platform/windows/accessibility/window.c3:6-47`, renderer forwarders
  (`src/render/wgpu/renderer.c3:437-441`), `Host.enable_semantics` (`src/ui/accessibility/desktop.c3:27`).
- Real-UIA evidence: C++ `IUIAutomation` client (`tests/native-smoke/host_accessibility.cpp:77`) exercises
  Value/TextPattern Select/Invoke on a hidden window. Not AT qualification (gate A11Y-02, `windows-gate-waves.md:35`).
- Upstream fidelity: pinned GPUI sends a **full** TreeUpdate per frame; AccessKit diffs
  (`.local/gpui-pinned/crates/gpui/src/window/a11y.rs:45-49,544-583`). It repairs bad trees and logs; never fails a
  frame. Platform seam = `a11y_init/a11y_tree_update/a11y_update_window_bounds`
  (`gpui/src/platform.rs:1043-1050,1441-1447`).
- `accesskit_windows` 0.34.0 patterns: Toggle, Invoke, Value, RangeValue, ScrollItem, SelectionItem, Selection, Text,
  ExpandCollapse, Window (`node.rs:1332-1495`); LiveRegionChanged (`adapter.rs:262`). **No** ItemContainer /
  VirtualizedItem / TextEdit pattern.

Missing: framework node → semantics lowering; shared node key; Expand/Collapse/ScrollIntoView builtins; virtual row
set position; snapshot dump/goldens; capacity beyond 256; text bounding rects (no character positions/widths); IME
composition policy; platform seam interface in C3.

## Goals / non-goals
- Goals (NOW): every framework element gets a stable NodeId shared with keyed patches + inspector; markup a11y
  attributes lower to `Semantics`; Invoke/Focus/SetValue/Toggle/Expand/Collapse/ScrollIntoView enter as engine events
  through the pointer/keyboard path; deterministic OS-free tree snapshot goldens for the FW-F slice.
- Goals (FW-A11Y): minimal UIA tree proven by a real UIA client (roles, names, focus, invoke, value, text pattern;
  F16/F17); capacity for real apps; platform seam for future macOS / AT-SPI adapters; human Narrator/NVDA rows.
- Non-goals: full AT qualification (never reported passed); other-OS adapters (seam only); own UIA provider rewrite
  (A1); memory-safety or sandbox claims; host-language a11y APIs beyond markup attributes.

## Tree model (NOW)
- **Identity.** FW-D `NodeKey = {instance slot+generation, template site u32, row key u64|none}` = one identity for
  keyed patches, inspector, a11y. NodeKey → element Path → ElementId → NodeId (existing monotonic map). Keyed move
  keeps NodeId + incarnation (UIA element survives reorder). Remove/reinsert, `@if` remount → new incarnation.
  `AUTHOR_ID` (UIA AutomationId) = markup `id` attr (wins) else `Component/<site_key hex>#key`, stable across runs
  and template edits (framework-bundle.md B6).
- **Pruning.** Layout boxes → GENERIC_CONTAINER → flattened (existing `Frame.push` rule). `aria-hidden` → subtree
  omitted. `@if` false → absent. Offscreen/clipped nodes stay; scroll containers set `CLIPS_CHILDREN` so AccessKit
  computes UIA IsOffscreen.
- **Fields.** role (FW-B default table), LABEL (name), DESCRIPTION, VALUE, toggled (`aria-checked`), expanded,
  selected, DISABLED/READ_ONLY flags, numbers (value/min/max), live, actions bitmask from handlers + builtins.
- **Name.** `aria-label` > `aria-labelledby` (LABELLED_BY relation + copied name) > text contents. Name-from-contents
  roles (button, link, list-item, tab, menu-item, check-box, switch, radio): descendant text flattened into the name,
  plain text children not exposed (A4).
- **Keyed rows.** `list<Record>` rows: role list-item, POSITION_IN_SET (1-based), SIZE_OF_SET = row count.
- **Virtual rows.** Only materialized rows (visible + overscan) exist; each carries POSITION_IN_SET/SIZE_OF_SET of the
  full model count → "item 5003 of 10000". Off-screen rows have no node (AccessKit lacks ItemContainer/
  VirtualizedItem; L8). Focused row pinned on screen until focus leaves (A5).
- **Focus.** Real focus = committed focus node (tabindex/focus-scope order from FW-B). Focus on element without node
  → nearest exposed ancestor (upstream `note_focus_without_node`). Active-descendant rule unchanged.
- **Live.** `aria-live` → Live. `role=status` → polite, `alert` → assertive unless explicit (A7).
- **Capacity.** NOW keeps 256 exposed nodes/window; FW-F slice budget asserted in N8. Overflow → A6.

## Actions (NOW): same event path as pointer/keyboard
UIA pattern → AccessKit Action → engine. Validated request becomes a `SemanticEvent` in the same per-window input
queue as pointer/key events → shared ordering, F12 `origin=USER`, handler scopes.

| UIA | Action | Engine event / effect |
|---|---|---|
| Invoke | CLICK | element-addressed activation = keyboard Enter/Space path → `on:click` (A3) |
| Toggle | CLICK (AccessKit maps Toggle→Click on toggled nodes) | `on:click`; bound `aria-checked` updates next frame |
| ExpandCollapse | EXPAND/COLLAPSE | new builtins: `popover` writes `open` (USER); else click if state differs, no-op if equal (A8) |
| Value.SetValue | SET_VALUE | `text-input`: `Control.edit` → F12 USER commit; rejected while composing (A10) |
| (focus) SetFocus | FOCUS / BLUR | existing builtin focus ops → `on:focus`/`on:blur` |
| ScrollItem | SCROLL_INTO_VIEW | new builtin: scroll each scroll ancestor until bounds visible; virtual row → `ScrollHandle.scroll_to_item` (`scroll_handles.c3:158`) |
| Text Select | SET_TEXT_SELECTION | existing `Control.edit` |

Stale stamp, unadvertised action, bad payload → reject (existing). Custom handlers still take precedence.
RangeValue/Increment/Decrement: later, with a slider primitive.

## Diagnostics / inspector
- `accessibility::dump(Snapshot*, DumpMode, char[] output, bool geometry=false) → String?` → `a11y-dump/1` text (goldens) +
  JSON (inspector/LSP). One line per node: depth, role, name, value, states, actions, author_id, id/incarnation;
  geometry only with `geometry=true` (`--geometry`). Fields follow upstream `window/a11y/debug.rs`. Caller buffer
  (`dump_size` gives the exact need; too small → `CAPACITY`); invalid/null snapshot → `INVALID_SNAPSHOT`.
- Runtime codes (mapped through source maps): `UI5301` a11y capacity exceeded (scene still committed), `UI5302`
  interactive element evaluated to empty name, `UI5303` focus on element with no node, `UI5304` AT action rejected
  (stale/unsupported, counter only), `UI5305` AT edit rejected during IME composition.
- FW-G inspector: a11y pane = JSON dump + live counters (dropped/unsupported/failed wakes from `ProviderStatus`).

## Update path (reference → FW-A11Y)
- Keep upstream shape: full TreeUpdate per semantic publication; AccessKit consumer diffs → only changed UIA events.
  Engine skips publication when semantic revision unchanged.
- Delta packets (changed nodes + removed ids) only if L3 shows full publish > 0.5 ms p95/frame or > 1 MiB/s at the
  10k-list scroll. Measure first (A2).

## Threading (reference; existing bridge answers it)
- UIA calls arrive on UIA/RPC threads; they read AccessKit's own copied tree inside `accesskit_windows`; no C3
  Store/App/model touched off-thread.
- Actions → bounded 128 FIFO → identity+generation-checked posted wake → owner drains bounded prefix → main-thread
  `Store.dispatch` → SemanticEvent queue. WM_GETOBJECT/focus messages arrive on owner thread via message hook. No
  Arc/Send claim for C3 values.

## Text pattern + IME (FW-A11Y, F17)
- Exists: one synthetic TextRun with grapheme character lengths + selection; real-UIA Select/SetValue proven headless.
- Add: one TextRun per visual line (AccessKit line unit = run boundary); `character_positions`/`character_widths` from
  shaped glyph positions (GetBoundingRectangles, caret tracking for Narrator/Magnifier); `word_starts` from ICU
  segmenter (`native/text`); `text_direction` per run (bidi, 2.5A).
- IME (A10): exposed text = displayed text (committed + preview); caret inside preview. AT SetValue/
  ReplaceSelectedText/SetTextSelection rejected while composing (`UI5305`). TSF/IME UI voices candidates. UIA
  TextEditPattern absent in AccessKit → L5 decides patch vs upstream PR after Q14b.

## Platform seam (FW-A11Y)
`platform::accessibility` interface (C3 values, typed handles; raw ABI private): `install(window) → ProviderStatus`,
`publish(window, Snapshot*)`, `status`, `drain(window, ActionRequest[])`, `clear`, message hook. Windows impl =
existing `src/platform/windows/accessibility/*`. Future adapters on the same AccessKit graph: `accesskit_macos`
0.26.3, `accesskit_unix` 0.22.1 (AT-SPI over D-Bus, async-io deps — own security/dependency review). Matches
upstream `a11y_init/a11y_tree_update/a11y_update_window_bounds`.

## Security
UIA clients are other processes → untrusted input. Any same-user medium-integrity process can drive patterns (UIPI
blocks lower integrity only).
- Existing bounds: request text 2048 B, queue 128, payload kind + advertised-action checks, stale stamp reject,
  owner-thread FFI checks, panic catch at FFI boundary (`ffi.rs`).
- **Finding (affects the shipped GPUI-core port today):** `accesskit_windows` SetValue does
  `value.to_string().unwrap()` (`node.rs:1350`) inside a COM method on a UIA thread, outside our `catch_unwind`.
  Unpaired-surrogate BSTR → panic → process abort. Full BSTR allocated before our 2048 cap applies. Fix (L4, pulled
  forward into the port as 1.5S): patched crate (reject with E_INVALIDARG, length check before conversion) +
  upstream PR. Existing smoke check deliberately avoids malformed UTF-16 (native-smoke README).
- L1 packet growth: every count/offset bounded and checked at the C3→Rust boundary; caps ±1 tests.
- Security review points: L1, L4, L6 (probe touches only own process/window).

## Format bumps
- NOW: no native ABI2 change. FW-A function table gets one appended dev/test entry
  `debug_a11y_dump(inst, mode, buf, cap)` → minor (A12). Metadata JSON `a11y` key already minor (FW-B). New golden
  format header `a11y-dump/1`.
- FW-A11Y: private native ABI2→3 (variable-length nodes, text-run positions/widths/word starts, optional delta).
  `veyl_accessibility_fact` lists ABI3 facts. ABI2 packet fails closed (existing pattern
  `empty_close_reinstall_and_old_abi_fail_closed`). C3 `accessibility::Snapshot` becomes owned handle (clone/release):
  pre-1.0 internal API break, noted in api-audit.

## File map
NOW (engine; can start before FW-D):
- New `src/accessibility/dump.c3`. `src/accessibility/{values,actions}.c3`: Builtin += EXPAND, COLLAPSE,
  SCROLL_INTO_VIEW; element-addressed CLICK mode.
- `src/ui/accessibility/{window,semantics_dispatch,semantics_projection}.c3`: routing, overflow policy (A6).
- `src/ui/elements/{uniform_list,scroll_handles}.c3`: row set position, scroll-into-view, focused-row pin.
  `tree.c3`: N2 commit hook only, after 1.5H merges (1.5H owns `tree.c3`).

NOW (FW-D/FW-F lanes): `src/framework/runtime/{a11y,node_key,semantic_events}.c3`; FW-A table entry.
Tests: `tests/unit/accessibility_{dump,actions}.c3`, `tests/platform/windows/element_semantics.c3` additions,
`tests/framework/a11y/{lowering,ids,actions}/` goldens, `tests/framework/a11y/slice.golden`.

FW-A11Y: `native/accessibility/{include/accessibility.h,src/*.rs,Cargo.toml}` (+ `[patch.crates-io]` vendored
`accesskit_windows` with provenance), new `src/platform/accessibility.c3` seam, `src/platform/windows/accessibility/*`,
`tests/native-smoke/uia_slice.cpp`, `docs/human-check-backlog.md` rows.

## Steps NOW (one session each; cap 8)
1. [S] `accessibility::dump` text + JSON (`a11y-dump/1`), deterministic order, geometry opt-in. Check: goldens over
   existing `element_semantics` fixtures; two runs byte-equal; invalid snapshot → `INVALID_SNAPSHOT`.
2. [O] Overflow policy (A6): semantic `CAPACITY` keeps previous snapshot, scene commits; counter + `UI5301`; invalid
   topology stays strict. After 1.5H. Check: 257 exposed nodes → scene revision advances, snapshot revision
   unchanged, counter 1; test shown failing on old code.
3. [O] Builtins EXPAND/COLLAPSE/SCROLL_INTO_VIEW + element-addressed CLICK (A3). Check: per-action unit + platform
   tests: handler runs once via input path; occluded button activates (point mode misses); stale/unadvertised
   requests reject; scroll ancestors bring bounds inside viewport.
4. [O] Virtual/keyed row semantics: POSITION_IN_SET/SIZE_OF_SET, `CLIPS_CHILDREN` on scroll, focused-row pin (A5).
   Check: 10k uniform list dump at top/middle shows "n of 10000"; visible rows keep NodeId+incarnation across scroll;
   focused row still exposed after scrolling 5000 rows.
5. [O] FW-D lowering: FW-B attributes → `Semantics`, default roles, name computation (A4), `aria-hidden` prune,
   implicit live (A7), AUTHOR_ID. Check: lowering golden per attribute from FW-B corpus; `UI5302` on empty runtime
   name.
6. [O] Shared `NodeKey` → Path → NodeId; inspector + patch log print same key. Check: keyed move keeps
   NodeId+incarnation; remove/reinsert and `@if` remount → new incarnation; template-only hot reload keeps ids for
   unchanged site paths.
7. [O] SemanticEvent in shared input queue: click/toggle/expand/collapse/focus/blur/set-value → markup handlers, F12
   USER commit, popover `open`. Check: from C3 and C++ hosts handler counts equal pointer/keyboard path;
   `UI_EVENT_SLOT_CHANGED origin=USER` once; no echo; set-value during composition → `UI5305`.
8. [S] FW-F slice golden + `debug_a11y_dump` ABI entry. Check: `slice.golden` identical from C3 and C++ hosts;
   counter click changes only the value line; theme switch = zero tree diff; both `@if` branches; list top/middle;
   exposed nodes ≤ 200 (budget under 256).

Steps 1, 3, 4 touch only GPUI-core files → can run before FW-D. Steps 5-8 ride FW-D/FW-F.

## Steps FW-A11Y (later; after FW-F, blocks FW-I/public release; cap 8)
1. [O] Capacity: sparse property storage, growable node table (hard cap 16384 nodes, 1 MiB text), owned `Snapshot`
   handle, native ABI3 packet. Security review. Check: 10k-node publish; each cap ±1; ABI2 fails closed; memory
   recorded.
2. [O] `platform::accessibility` seam; Windows impl behind it; framework Host enables provider per window. Check:
   `tests/native-smoke/check-provider.ps1` unchanged green; null-adapter stub compiles on portable lane.
3. [O] Measure full publish at the slice (ms p95, bytes/s); delta only past A2 threshold. Check: A/B numbers in doc;
   UIA event probe unchanged.
4. (pulled forward as port step 1.5S — see Security.)
5. [O] Text pattern: per-line runs, positions/widths, word starts, bidi direction, IME policy (A10). Check: probe
   DocumentRange text; Move char/word/line; GetBoundingRectangles non-empty and inside element; selection follows
   caret; edits rejected while composing.
6. [O] `tests/native-smoke/uia_slice.cpp` (A11): find by AutomationId; Invoke counter, Toggle, ExpandCollapse popover,
   SetValue, ScrollIntoView row; FocusChanged/LiveRegionChanged/TextChanged subscriptions. Security review (own
   process only). Check: probe green inside hidden or own visible window.
7. [S] Inspector a11y pane + overlay `UI53xx` + human-check rows Q14-Q16. Check: inspector JSON = dump JSON; rows
   present.
8. [O] Off-screen rows: ItemContainer/VirtualizedItem via AccessKit PR or patch, only if Q14 shows Narrator/NVDA need
   it (A9). Check: probe `FindItemByProperty` finds row 9000; `Realize` scrolls it in.

## Verification
- NOW: per step focused `-Fast` → optimized with lifetime checks → `check-portable`; goldens OS-free; new guards
  shown failing on old code. No UIA, AT or IME claim.
- FW-A11Y automated: native smoke + `uia_slice.cpp` C++ IUIAutomation probe (A11), cargo tests, Axe.Windows CLI scan
  of the slice (MIT, Microsoft; pinned download hash, separate untrusted dir) → zero errors recorded, not
  qualification.
- Human (`docs/human-check-backlog.md`, never reported passed until run): Q3 exists. Rows added: **Q14** Narrator on FW-F
  slice (counter, typing/caret/selection reading, "item n of 10000", popover, theme switch silent); **Q14a** NVDA same
  incl. browse/focus mode; **Q14b** Narrator + MS Japanese IME composition in `text-input`; **Q15** Magnifier/Narrator
  caret tracking at 100/150/200%; **Q16** Windows Voice Access invoke-by-name.

## Risks
- `accesskit_windows` gaps (TextEdit, virtualization) or pin bump (Zed upstream moves) → patch carry cost; upstream
  PRs; Zed pin stays reference.
- Name-from-contents choices may differ from Chromium expectations → `UI5302` + inspector + Q14.
- Overflow policy (A6) can hide a11y regressions → counter in overlay; slice budget gate.
- Full-tree publish cost on big apps → L3 measurement decides.
- Element-addressed click diverges from upstream point click → GPUI-core path unchanged; framework only.
- IME + AT interplay untested until Q14b.

## Open calls (defaults taken)
- A1: keep `accesskit_windows` via existing Rust bridge (already pinned, same graph has macOS/AT-SPI adapters,
  MIT/Apache) over hand-written C UIA provider. Revisit only if patches exceed a small carry.
- A2: full TreeUpdate (upstream shape); delta only past 0.5 ms p95 or 1 MiB/s measured.
- A3: framework Invoke = element-addressed activation; GPUI-core point-click fallback kept for port fidelity.
- A4: flatten text into name for name-from-contents roles; text children not exposed.
- A5: virtual list pins focused row on screen.
- A6: a11y capacity overflow → scene commits, previous snapshot kept, `UI5301`; topology errors stay strict.
- A7: `status`→polite, `alert`→assertive implicit live.
- A8: Expand/Collapse fallback = click if state differs; popover writes `open`.
- A9: no ItemContainer/VirtualizedItem until Q14 evidence.
- A10: AT text edits rejected during IME composition; displayed text includes preview.
- A11: UIA probe in C++ (extends existing `IUIAutomation` harness; no global Python/pip installs).
- A12: `debug_a11y_dump` appended to FW-A table (minor), dev and test only.

## Implementation notes
- 1.5S (SetValue hardening, 2026-11-13): `accesskit_windows` 0.34.0 vendored at
  `native/accessibility/vendor/accesskit_windows-0.34.0` (`[patch.crates-io]`, pristine import commit `d1f8c23`,
  provenance + full change list + swept-unchanged reasoning in its `PROVENANCE.md`). SetValue scans ≤ 2048+1 UTF-16
  units of the `PCWSTR` (IDL `LPCWSTR`, not a guaranteed BSTR → no `SysStringLen`), `from_utf16`, else `E_INVALIDARG`
  + `RejectedRequests` counter → bridge adds to `Status.unsupported`; provider cap == `REQUEST_TEXT` (const assert).
  Sweep also fixed stale pattern getters, `ClientToScreen` after destroy, `Move(i32::MIN)`, two text unwraps.
- Review fixes: `text.rs` client range args (`Compare`/`CompareEndpoints`/`MoveEndpointByRange`) unchecked
  `as_impl()` → `cast_object_ref::<PlatformRange>()`, foreign in-process range (file dialog, TaskDialog) →
  `E_INVALIDARG` instead of type confusion; same-range compare takes one read lock (recursive read could block
  behind queued writer). Vendored-crate tests: `text::gpui_c3_foreign_range_tests` (foreign
  `#[implement(ITextRangeProvider)]` dummy; `Compare` test fails on `as_impl`), `util::gpui_c3_bounded_wide_tests`.
- Evidence: native smoke (`tests/native-smoke/provider.cpp`) surrogate / 1 MiB / 2049-unit → each `0x80070057`,
  unsupported +3, nothing queued, child alive. 1025 × U+00E9 (≤ 2048 UTF-16 units, 2050 UTF-8 bytes) → provider
  `S_OK`, bridge `normalize` rejects → unsupported +1 (total 4), nothing queued. Unpatched crate: surrogate → child abort `0xC0000409` (panic
  `node.rs:1350`); 1 MiB → `S_OK`.
- 1.5S2 consumer guards (sweep `docs/reviews/accesskit-consumer-sweep-2026-11-13.md`): vendored `upgrade_range`
  rejects a range whose endpoint run left its root → `UIA_E_ELEMENTNOTAVAILABLE` (local change 9); `move_position`
  capped at `MAX_TEXT_MOVE_STEPS` (16384, bridge const-asserts ≥ CHARACTERS + NODES + 1), stops on no progress or
  index past run (change 10); `move_forward_to_end` keeps its start when the consumer returns an index past an
  empty run, so ExpandToEnclosingUnit / Move never store an invalid end (change 11). Bridge `validate`: TextRun ⇒
  characters + leaf; empty TextRun only last run (preorder) in every text-root ancestor. C3 `data_valid` mirrors
  characters + leaf. Empty-run rule: C3 editor projection (`plan_editor_runs`) omits each empty editor run that a
  later run follows inside a shared Label/Document/Terminal/input ancestor; editor node + VALUE stay, its text
  selection drops, editor actions compare against empty text. Bridge still rejects that shape (`INVALID` →
  `PROVIDER_FAILED`) from any other producer. Tests: `text::gpui_c3_consumer_guard_tests`, bridge `text_run_*` /
  `empty_text_run_*` / `c3_editor_shapes_*` (consumer navigation under 10 s timeout), `custom_editor_semantics`
  (sibling / nested / trailing empty editors; real bridge `veyl_accessibility_create` accepts each projection).
- Open: poisoned tree lock → later UIA calls abort (needs fallible `read_tree`). COM/RPC still marshals the full client
  string into the process before the provider's cap. Upstream PR draft: `docs/upstream/accesskit-setvalue-pr.md`
  (not sent; user decision 2026-11-13: no upstream PR, fix stays vendored).
- Wave freeze rejects a worktree whose `.local` is a junction (`gpu_instance.c` includes `.local/wgpu`), so worktree
  runs of `check-provider.ps1` need the main tree or a non-wave runner.
- A11Y-N1 (`accessibility::dump`, 2026-11-15): `src/accessibility/dump.c3`. Preorder: nesting from parent links, siblings
  in array order (`data_valid`: parent before child); runs `Snapshot.valid()` first so bad text/char/relation refs fail closed.
  Text: `a11y-dump/1` + `revision= nodes= focus= real_focus=` header, then `ROLE #id.incarnation` + present
  string props (`LABEL` prints as `name`), `states=[..]`, `actions=[..]`, `numbers=[..]`, `indices=[..]`, `chars`,
  `selection`, `relations`; strings escape quote, backslash, `\n \r \t`, other C0/DEL as `\u00xx`, UTF-8 passes
  through. JSON: one node object per line; every u64 is its exact decimal (parsers using doubles lose precision
  above 2^53); doubles are the shortest of 15-17 significant digits that round-trip, `-0` prints `0`. Store/tree
  identity omitted (global counter); `revision` kept. Goldens `tests/goldens/a11y-dump/*` (`eol=lf`, `$embed`ded) over
  the `accessibility.c3` model fixture, an escape fixture (`"`, `\`, 0x1f, 0x7f) and the `element_semantics` button/focus/focus-scope
  fixtures; focused entry `tests/focused/accessibility_dump.c3`, run with `-Include` = `tests/unit/{accessibility_source_facts,accessibility,desktop,
  element_semantics,accessibility_dump}.c3` + every `src/testing/*.c3` (pass as `@(...)` via `pwsh -Command`).
