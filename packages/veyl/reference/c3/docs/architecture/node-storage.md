# Node storage slimming — 1.5H2

Status: design 2026-11-13 (research lane). Builds on 1.5H (`w15/15h`: stable VM buffers `src/ui/elements/storage.c3`,
`TreeLimits`, `DEPTH = 256`). Line refs = 15h tree; builder re-greps after 1.5H merges.

## Problem
1.5H lifts the 64-node cap, but per-node bytes are fixed-capacity inline arrays. Measured (`$echo T::size`, c3c 0.8.5_1 x64):

| Type | master | post-1.5H | Why |
|---|---|---|---|
| `NodeData` (`tree.c3:251-302`) | 29,136 | **53,136** | below |
| `CacheRecord` (`cache_nodes.c3:5-16`) | 4,672 | 24,832 | `CacheKey` 21,600 = `Path` + `CacheAncestor[DEPTH]` ×68 (`cache_values.c3:41-46`) + `Dependencies` 3,080 |
| `text::TextRuns` | 7,944 | 7,944 | 16 × `TextRun` 496 |
| `text::FontRuns` | 6,536 | 6,536 | 16 × `FontRun` 408; `Font` 400 = `char[128]` + `FontFeatures` 132 |
| `text::StyledLine` | 5,520 | 5,520 | 16 layers + 128 `PaintRect` |
| `Path` (`tree.c3:231`) | 264 | 4,104 | `DEPTH` 16 → 256 |
| `Element` (`tree.c3:44-117`) | 3,224 | 3,224 | `GridOptions` 1,048, `Font` 400, listeners 328, `ActionListener[8]` 192 |
| other `NodeData` | ~976 | ~976 | list/custom/anchored/deferred, bounds, links |

Per-node side stores (post-1.5H): `named_contexts` ×2 `KeyContext` 2,244; fields ×2 `TextField` 480; actions ×2 240;
`slot_paths` 4,104/slot; lazy banks `ListenerNode` 4,624 ×2, `SemanticEntry` 4,192 ×2, `TabEntry` 1,064 ×2;
`StateEntry` 4,664; `TextLayoutUse[512]` ×4,168 → `State` 2.6 MB; `dynamic::Description` 21,808; `layout::Record` 1,488 ×1-3.

Totals ≈ 64 KB/node (boxes) – 84 KB (all banks) → **6.4–8.4 GB committed per 100k nodes** (1.5H doc "≈3.3 GB" low:
misses `CacheKey` ×15 growth). Speed: `*node = {}` zero-fills 53 KB/add, `copy_description` passes 14.5 KB by value,
`node.path = owner.path` copies 4 KB → ≈ 7 GB memory traffic per 100k frame. Most bytes unused (typical label: 1 font run).

## Upstream (pin f0d896f2)
- Elements in per-frame bump arena (`crates/gpui/src/window.rs:337-338`, `crates/gpui/src/arena.rs:81-195`); `ArenaBox`
  asserts deref after clear (`arena.rs:218-238`) → ours: epoch-tagged spans.
- `Div` keeps `Interactivity` out of line (`crates/gpui/src/elements/div.rs:1863-1880,1905-1908`) → ours: `NodeStyle` + cold exts.
- `GlobalElementId { ids: Arc<[ElementId]>, hash }` (`crates/gpui/src/element.rs:228-231`); element state map swapped per
  frame (`window.rs:1041-1045,1200-1204`) → ours: interned `PathId`, incremental hash.
- Runs are `Vec<TextRun>`, `Font` family `SharedString` (`crates/gpui/src/text_system.rs:1074-1087,1138-1150`); shaping
  reduces to `FontRun {len, font_id}` (`line_layout.rs:781-784`); decorations `SmallVec<[_;32]>`
  (`text_system/line.rs:43-50`) → sized by use.
- View cache stores prepaint/paint ranges into previous frame (`crates/gpui/src/view.rs:315-330,553-557`); ours copies
  `NodeData` into `CacheSavedNode` (`cache_values.c3:59`). Divergence kept; range reuse = backlog.

## Approach
1. **Per-frame pools** in `State` (1.5H stable buffers: reserve to cap, commit on use, never move): font runs, text runs,
   styled lines, cache records, ancestors, tab paths, step-7 exts. Count reset at `begin`; freed at `Tree.close`.
   `NodeData` holds `Span {uint first, count}` / `uint index+1` (0 = none) + one `uint ext_epoch`.
2. **Checked access**: accessors (`node_font_runs(State*, NodeData*) -> FontRun[]?`) check `ext_epoch == state.epoch` and
   span inside pool count → else `STALE_NODE`; on in optimized builds. By-value text APIs get a stack `FontRuns` temporary.
3. **Atomic admission**: pool room checked in 1.5H cap block (`tree.c3:753-758`) before mutation → `CAPACITY`, frame intact.
4. **PathTable** (persistent per tree): interned `(parent PathId, key, ns)`, entry `{parent, key, ns, hash, depth, refs,
   slot, generation}`, `PathId {index, generation}` checked → `STALE_ELEMENT`. Equality = id; ancestor = parent walk;
   slot lookup = `entry.slot` (replaces 1.5H hash rebuild `candidates.c3:17-32,72-80`). Public `Path` unchanged;
   `materialize` only at API edges.
5. **Lists sized by count**: context/field/action/focus/hit/scroll lists `@stable_ensure` on own count; `named_contexts`
   appended list.
6. **NodeStyle split**: private `NodeStyle` replaces `Element` in `NodeData`, same field names (501 `.style.` sites mostly
   unchanged). Cold exts per frame only when present: `GridExt`, `TextExt`, `ActionExt`, `ImageExt`, `TooltipExt`. Fields
   dead after admission not stored.
7. **Snapshot/replay**: `CacheSavedNode` copies slim `NodeData` with ext refs zeroed + snapshot-owned heap copies
   (`StyledLine`, ancestors), released in snapshot drop. Replay keeps fresh spans, pushes owned copies into current pools.

## Ownership + lifetime (main thread; explicit; no memory-safety claim)
- Pools + PathTable owned by tree `State`, main thread only, no Arc.
- Pool data valid admission → next `begin`; committed snapshot reads between frames. Spans never leave the frame;
  snapshots hold owned copies. Epoch tag turns stale span into fault.
- PathTable: child retains parent; outliving stores (`slot`, element state, `CacheKey.path`/`bound_path`, snapshot text
  ranges) call `path_retain`/`path_release`; in-frame uses borrow. Commit/abort sweep `refs == 0` entries created this frame.
  `Tree.close` ends with 0 live (counter). Assignment never retains. No generation reuse within tree lifetime.
- Caps: pools reserve worst case (`limits.nodes × FONT_RUN_LIMIT`, …) address space only. PathTable cap
  `2 × limits.nodes + ELEMENT_STATE_LIMIT + 4096`.

## Targets (estimates; step 1 measures, step 7 verifies)
- `NodeData` 53,136 → **≤ 1,920** (`$assert`). Node extras 6.7 KB → ≤ 512; slot 4.25 KB → ≤ 160.
- Banks: `ListenerNode` ≤ 560, `SemanticEntry` ≤ 128, `TabEntry` ≤ 48 + span, `StateEntry` ≤ 600, `TextLayoutUse` ≤ 80,
  `State` ≤ 64 KB, `CacheKey` ≤ 256 + 68 × depth, `Description` ≤ 3.4 KB + exact text/runs.
- Per node ≈ 2.6 KB (boxes) – 4.5 KB (all banks) + layout. 100k tree-owned ≈ 0.26–0.45 GB + layout.

## Format / API
No persisted format, no native ABI change (1.5H layout fields untouched), no public API change (`Element`, `Path`, `DEPTH`,
`TreeLimits`). New `src/ui/elements/node_budget.c3` `$assert` budgets lowered per step. Debug accessors for 12 test files
reading `state.nodes[i].font_runs` / `styled_runs` / `styled_line` (tests/unit/{font_runs,rich_wrap,styled_text,
style_refinement,typography}.c3, tests/platform/windows/{color_text,font_runs,rich_wrap,text_overflow,typography,
wrapped_label}.c3, tests/renderer/color_pixels.c3).

## Security review
Not required (app-authored trees, no persistence/parsing). Cap + atomic-admission faults tested steps 3, 5, 6. FW-D
(`framework-abi.md`) review must re-check pool caps for bundle-authored trees.

## File map
New: `src/ui/elements/{node_pools,path_table,node_style,node_budget}.c3`; `tests/unit/{node_storage,path_table}.c3`;
`tests/focused/{node_storage,node_storage_perf}.c3`; `tests/platform/windows/process_counters.c3` (test-only
`K32GetProcessMemoryInfo`); `docs/node-storage-results.json`.
Modify: `src/ui/elements/{tree,storage,candidates,text_service,taffy_layout,text,subpixel_text,image,opacity,
scroll_handles,conditions,actions,bindings,focus_tab_groups,element_state,listeners_ownership,composition,custom,
deferred}.c3` + 58 `path_*` call sites in 39 files; `src/ui/views/cache_{values,nodes,key,layout,nested,deferred,
contexts}.c3`; `src/ui/accessibility/semantics_{lifetime,projection,dispatch}.c3`; `src/ui/dynamic/element.c3`;
`src/ui/typography/admission.c3`. Lead registers tests in `tests/unit/runner.c3` + `tests/support/main.c3`.

## Steps (one session each)
1. [O] **Baseline harness + budgets.** W1 = 1.5H `build_wide_deep` boxes; W2 mixed = 60% boxes, 30% shaped labels (64
   strings), 5% rich (2 runs), 5% interactive (listener + action + key context + focusable), 1 cached view of 60 nodes,
   depth ≤ 64, painted quads ≤ 8192 until 1.5H3. Sizes 1k/10k/100k. Record `$echo` sizes, private bytes + working set,
   `stable_commit_count`, TrackingAllocator count, per-phase ms (best + mean of 5 warm frames, -O1). Budgets at baseline.
   100k extrapolated ×10 from 10k if machine can't commit, flagged. Check: focused entries pass; JSON committed; asserts compile.
2. [S] **Lists by count + `Description` slim.** `named_contexts` appended list (`conditions.c3:13,28`,
   `cache_contexts.c3:11`); fields/actions/focus/hit/scroll/tracked → `@stable_ensure` on count, out of
   `grow_node_domain`; `Description` text/runs → exact heap arrays freed in `drop_description`. Check: conditions,
   actions, dynamic, any-view, list-clipboard-cache suites; 10k frame with 0 contexts commits 0 context pages;
   `Description` ≤ 3,400; perf rerun.
3. [O] **Text run pools.** Pools + `Span` + `ext_epoch` + accessors; admission pushes only `runs.count`; layout writes
   `StyledLine` only for rich nodes (`taffy_layout.c3:55,336,364`); replay keeps fresh spans; `CacheSavedNode` owns
   `StyledLine*`; test hooks. Check: text suites; rich text in cached view identical `StyledLine` over 3 replays; stale
   span after `begin` → `STALE_NODE` (fails without tag); pool cap fault leaves frame intact; `NodeData` ≤ 33,200; perf.
4. [O] **`CacheRecord` out of line.** `NodeData` keeps `cache_description` + `uint cache_record`;
   `cache_record(State*, NodeData*) -> CacheRecord*?`; `CacheKey.ancestors` slice (frame pool / snapshot heap). Check:
   `views/cache_*` + retained-view-cache suites; 64 cached views at depth 200; `CacheKey` ≤ 256; `NodeData` ≤ 8,400;
   snapshot bytes per cached node printed; perf.
5. [O] **PathTable core.** `NodeData.path` → `PathId`, interned in `Frame.add` + `begin`; `slot_paths` retained
   `PathId`; commit loop retains new / releases freed; 58 `path_equals`/`path_ancestor` sites → `PathId` helpers incl.
   compose check (`tree.c3:567-569`); commit/abort sweep. Check: tree, candidates, composition, focus, scroll,
   uniform/variable, cache suites; `path_table.c3` 1000 frames random keyed churn with aborts + cap faults → live ==
   retained, stale → `STALE_ELEMENT`, close → 0 live; 1.5H 10k/depth-200 zero warm alloc/commit; `NodeData` ≤ 4,400,
   slot ≤ 160; perf.
6. [O] **Path consumers.** `TextLayoutUse` → `PathId`, `text_uses[512]` → growable cap `limits.nodes × 2`;
   `ListenerNode`/`SemanticEntry` borrowed `PathId`; `StateEntry`/`CacheKey`/`bound_path` retained, released on drop;
   `TabEntry` path → int span. Coordinate a11y N2. Check: listeners, semantics + `check-native-accessibility`,
   element-state, text-service, tab-group, view-cache suites; entry size asserts; 600 text uses pass (old faults at 513);
   W2 100k all banks.
7. [O] **NodeStyle split + phase gate.** `node_style.c3`, ext pools; `node_element(state, node)` rebuilds `Element` where
   needed whole (`taffy_layout.c3:160`, responsive/limited text, `opacity.c3:14`, `cache_nodes.c3:58-62`). Check:
   `NodeData` ≤ 1,920; W2 per-node private bytes ≥ 10× lower than baseline (hard); 100k W1/W2 vs D9 (miss → 1.5H2b item
   with numbers); 1k p50 regression ≤ 5%; `check-runtime`, `check-portable -Fast`, focused, `build-prototype --headless
   --hidden-verify`; implementation notes.

## Verification
Each step: focused `-Fast` while editing, `-O1` full; size asserts + perf/RSS row in results JSON. New guards shown failing
on old code; every cap at limit and limit+1 with frame intact. Memory = commit charge + working set. No platform/IME/a11y
qualification claimed beyond listed suites.

## Risks
1.5H line/API drift (step 1 re-baselines). Replay `*node = saved.value` restoring stale refs (epoch tag + rich-in-cache
test). PathTable refcount leak/double release (live counter, generations, churn test). Text atlas caps (`atlas.c3:9-15`)
may limit W2 labels. Painted 100k hits `SCENE_FULL` until 1.5H3. `Element` builder chains copy 3.2 KB by value (public
API audit item). Accessor indirection on text paths (step 3 A/B).

## Interactions
View cache: slim snapshots, depth-sized `CacheKey`, retained `PathId` released on drop. 1.5H3: shares stable-buffer
primitive (D10); painted W1/W2 after it lands. a11y N2: step 6 touches `semantics_lifetime.c3`, one lane at a time.
FW-D/FW-F: 100k contract (`framework-contract-draft.md:106-107`) measured by W2.

## Open calls (defaults taken; user approved 2026-11-13)
- D1 pools single-buffered, reset at `begin`. D2 spans + `ext_epoch` fault, not raw slices.
- D3 reserve worst case, commit by use; no new `TreeLimits` fields. D4 refcounted interned PathTable.
- D5 public `Path` + `DEPTH` 256 unchanged; slice API → 1.5H2b. D6 private `NodeStyle`, public `Element` unchanged.
- D7 `FontId` interning → 1.5H2b. D8 `TEXT_USE_LIMIT` growable, cap `limits.nodes × 2`.
- D9 100k tree-owned private bytes: W1 ≤ 512 MiB incl. layout, W2 ≤ 768 MiB (1.5H2b: 256 / 384).
- D10 `@stable_*` lifted to `src/ui/stable_buffer.c3` by whichever of 1.5H2/1.5H3 lands first.
- D11 `CacheKey` ancestors slice. D12 1.5H memory line corrected: 53,136 B/node ≈ 5.3 GB nodes alone.

## Follow-up 1.5H2b (backlog)
Cold ext for list/custom/anchored/deferred + text/color/image runs (`NodeData` ≈ 1.3 KB); `FontId` interning; variable
`StyledLine`; `layout::Record` grid out of line (1,488 → ~400); `Dependencies` out of line; public `Path` slice API;
hot/cold SoA only if profiling shows misses.

## Implementation notes
(filled in when done)
