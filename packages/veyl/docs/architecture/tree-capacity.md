# Element tree capacity — 1.5H

Status: design 2026-11-13 (build lane 1.5H). Unblocks FW-D/FW-F (100k mounted nodes target).

## Problem
- One frame holds at most 64 nodes, depth 16 and 4 KiB text: `const LIMIT = 64; const DEPTH = 16;`
  (`src/ui/elements/tree.c3:231-232`), `char[4096] text, committed_text` (`tree.c3:342-343`). Real apps exceed this
  in one screen.
- Taffy bridge: 4096 layout nodes per solve. C3 has `ui::layout::NODE_LIMIT=4096` with inline `Record[4096]`,
  `uint[4096]` (`src/ui/layout/ownership.c3:5,45-46`). Native also checks `LIMIT=4096` (`native/layout/src/lib.rs:7`;
  `rich.rs:156,178`, `retained.rs:139`). One element can need 3 layout nodes (flow + own + outer grid,
  `taffy_layout.c3:195-213`).
- Everything else that needs one entry per node is an inline `[LIMIT]` array in the `State` struct
  (`tree.c3:303-395`). `State` is 2.9 MB and is `mem::new`ed per tree, including every uniform-list measurement
  sample tree.

## Current storage (all sized by `LIMIT`/`DEPTH`)
- Per-tree `State` (`tree.c3:310-374`): nodes, slots/candidate, issued, hits×2, scroll_regions×2, tracked,
  focus_entries×2, tracked_focus, focus_scopes×2, fields×2, actions×2, named_contexts×2, namespaces×2,
  reserved_candidates, callback_text_start/active, text/committed_text. Also compose_stack and focus_traps
  (`[DEPTH]`), and the shadow arena `[SHADOW_CAPACITY=1024]` (`tree.c3:345`, `src/ui/shadow.c3:6`).
- Side stores: `HitboxStore` interactions×2 `[LIMIT]` and entries×2 / test ids `[HITBOX_LIMIT=2*LIMIT]`
  (`hitbox.c3:10,24-33`). `CursorTree` current/draft (`cursors.c3:8`). `ListenerBank` nodes/order
  (`listeners_ownership.c3:16`). `SemanticBank` entries (`accessibility/semantics_lifetime.c3:10`). `TabBank`
  entries + `TabEntry.path int[DEPTH+1]` (`focus_tab_groups.c3:8-9`). `ListWheelBatch` (`list_callbacks.c3:6`).
- Stack scratch `[LIMIT]` arrays in functions: deferred.c3:58,71,87,117,144; hitbox.c3:157-158;
  element_state.c3:139; focus_tracking.c3:54; scroll.c3:46; scroll_handles.c3:54,180;
  taffy_layout.c3:11-13,161-163 (per recursion level); views cache_deferred.c3:9, cache_nodes.c3:84,118.
- `Path {Key[DEPTH] keys; ulong[DEPTH] namespaces; uint depth}` (`tree.c3:233`) is a public value. Users build Paths
  for accessibility relations (`accessibility/properties.c3:26`), and several stores copy it (slots, element-state
  entries, listener and semantic entries, text uses, view-cache keys).
- These have their own caps with faults and are unchanged here: ELEMENT_STATE_LIMIT 256, TEXT_USE_LIMIT 512,
  CACHE_NODE_LIMIT 64 (views), ACTION_LISTENERS 8, DEFERRED_DEPTH_LIMIT 10, Scene quads 8192 (SCENE_FULL).

## Approach
1. **Stable reserved buffers** (`src/ui/elements/storage.c3`). Each per-node array is a slice field over a VM range
   (`std::core::mem::vm`, Win32 + POSIX). At tree init the range reserves `cap × sizeof(T)` address space and commits
   nothing. Pages are committed on demand, geometrically (×2, at least 64 KiB). Addresses never move, so
   `NodeData*` and `Slot*` stay valid across growth: addresses do not move on growth (no realloc). Slice length =
   committed element count, so safe-mode bounds checks stay active. Buffers are cleared by count reset, never freed
   before `Tree.close`. Steady state therefore commits nothing and allocates nothing. Committed pages are zeroed, so
   `issued` generations and `alive=false` defaults hold.
2. **Caps** (`TreeLimits {nodes, depth, text_bytes}`), passed to `Tree.init(app, limits)` and
   `window::Registry.create(..., limits)`. Uniform measurement sample trees inherit the parent's limits. Defaults:
   - nodes 1<<17 (131072): above the 100k target; layout needs ≤3 layout nodes/element, under the layout cap.
   - depth 128 (`DEFAULT_DEPTH`). The maximum, `DEPTH` = 256, is the compile-time `Path` capacity; it is opt-in
     through `TreeLimits.depth` (see Stack depth). Layout depth differs from element depth: an element with both
     content and children lays out as grid -> (flow, content), one extra level. `ui::layout::DEPTH_LIMIT` is
     therefore 2 x DEPTH + 1 = 513 (`$assert` in storage.c3; native `DEPTH_LIMIT` and cache ABI field 5 match).
   - text 64 MiB: about 640 bytes per node at the cap.
   - Configured limits are validated at init. Zero or above the maximum gives INVALID_ELEMENT.
3. **Faults**: all three caps report the existing `ui::elements::CAPACITY` at the first item past the cap. Node cap:
   `Frame.add`, uniform/variable row materialization, decorations. Depth cap: `Frame.add`, composition, view caches.
   Text cap: `begin`/`Frame.add`. Admission checks run before any mutation, so the frame stays intact and the tree
   stays usable.
4. **Path**: stays an inline public value with `DEPTH=256` (4.1 KB). Slot paths move out of `Slot` into one
   committed `slot_paths` buffer. New candidate paths go to a per-frame overlay list that commit applies, so the
   per-frame `candidate=slots` copy shrinks from `sizeof(Slot)+4 KB` to `sizeof(Slot)` per slot. Hot comparisons
   take `Path*`, not a 4 KB by-value copy.
5. **Algorithmic fixes needed at 10k+**:
   - Slot matching uses an open-addressing hash (path hash → committed slot) in a stable buffer, not an O(N·S) scan.
   - Free-slot allocation uses a cursor, not a scan from 0.
   - Layout recursion locals become shared scratch buffers, not `[LIMIT]` stack arrays per level.
   - Remaining O(N²) passes appear only on feature flags (hidden, no_display, listeners, cache); the perf table
     records what remains.
6. **Layout**: `ui::layout::Data` `Record`/`children` become stable growable buffers. `NODE_LIMIT = 1<<19` (524288 ≥
   3×nodes cap). The native shim's `LIMIT` and `DEPTH_LIMIT` match the C3 constants and are exported through
   `gpui_c3_layout_cache_abi` fields 4/5. `backend.c3`'s ABI check refuses mismatch (ABI_MISMATCH), so one value is
   enforced at runtime. Native count checks run before any slice creation or write.
7. **Snapshot semantics unchanged**:
   - Commit copies candidate→committed for `count` entries, not the whole committed buffer.
   - Text: commit copies `text_count` bytes `text` -> `committed_text` (not a swap). Committed nodes keep reading
     `text` until the next frame rewrites it, so after commit both arenas must hold this frame's bytes. A swap left
     `text` stale and broke TYPOGRAPHY V232; `tree_capacity::committed_text` guards it (fails on the swap). Growth
     commits both arenas to the same target.
   - Abort leaves committed buffers untouched; candidate buffers are scratch.
   - A failed frame (cap fault anywhere) aborts through the existing `@frame` defer, so the previous committed
     snapshot (hits, slots, text, scene) stays published.

## Memory (Windows x64, measured)
- `NodeData` = 53 136 B as built (29 136 B before this step at DEPTH 16; Path is 4104 B at DEPTH 256). Old
  breakdown: TextRuns 7944, FontRuns 6536, StyledLine 5520, CacheRecord 4672, Element 3224, Path 264. Text-run
  inline arrays dominate. They move to per-node side tables in follow-up **1.5H2** (NodeData slimming).
- `Slot` 312 → ~48 B, since Path moved out. `State` 2.9 MB → small; buffers commit on demand.
- 100k nodes ≈ 5.3 GB committed for nodes alone until 1.5H2 (~7 GB at the 131072 default cap). Scene quad cap 8192 → follow-up **1.5H3**.

## File map
- New `src/ui/elements/storage.c3`: Region, reserve/grow/release, limits.
- `tree.c3`: State fields to slices, admission caps, commit/abort copy, `Tree.init(limits)`.
- `candidates.c3`: hash match, free cursor, slot path overlay.
- `scroll*.c3`, `deferred.c3`, `hitbox.c3`, `cursors.c3`, `listeners_ownership.c3`, `focus_*.c3`, `list_callbacks.c3`,
  `element_state.c3`, `taffy_layout.c3`, `text.c3`, `uniform_*`/`variable_*` cap checks, `accessibility/semantics_*.c3`,
  `views/cache_*.c3`: per-node arrays become stable buffers or scratch.
- `src/ui/layout/ownership.c3`, `compute.c3`; `src/layout/taffy/backend.c3`; `native/layout/src/{lib,rich,retained}.rs`.
- `src/ui/window/registry.c3`: limits passthrough.
- Tests: `tests/unit/tree_capacity.c3` (+ focused entry), registered in `tests/unit/runner.c3` and
  `tests/support/main.c3`. Existing tests that relied on the 64/16/4096 caps opt into explicit small limits.

## Verification plan
- New unit checks:
  - A 10k-node frame and a depth-200 chain build, lay out, prepaint, paint and commit.
  - Small configured limits: nodes, depth and text succeed at the limit and fault CAPACITY at limit+1.
  - After a cap fault the previous committed hits, ids, text and quads are unchanged, and the next frame commits.
  - Limits validation.
  - Native/C3 layout cap agreement through the ABI check.
- Old-code evidence: the 10k-node test fails on master (CAPACITY at node 65).
- Allocations: TrackingAllocator `total_allocation_count` delta plus the region commit counter across warmed
  frames. Steady state 0/0.
- Perf (no gate): build+layout+prepaint+paint+commit for 1k/10k/100k simple nodes, -O1. Numbers recorded below.
- Gates:
  - Focused runtime entries for touched areas.
  - `cargo test` in native/layout.
  - `pwsh -File tools/check-portable.ps1 -Fast`.
  - Full `pwsh tools/check-runtime.ps1`.

## Implementation notes
Done 2026-11-13 on `w15/15h`.

**As built**
- `storage.c3`: VM-reserved stable buffers, as designed. Macros: `@stable_reserve/commit/ensure/clear/swap/release`.
  Node-domain growth also grows the per-node side stores and the sibling-key index. `stable_commit_count()` counts
  page commits so tests can check that warm frames commit nothing. `node_capacity` is published only after the
  sibling-key index and side stores grew, so a failed growth never reports a capacity some store lacks; the
  `stable_commit_failure` seam (one compare, zero in production) injects a commit failure for `grow_failure`,
  which walks every commit of a growth.
- Review guards shown failing on pre-fix code: `grow_failure` (capacity published before the sibling index),
  `wrapper_depth` (layout `DEPTH_LIMIT` 256 in C3 and native: CAPACITY), `variable_discovery` default-limits
  check (budget `limits.nodes`).
- Defaults: `DEFAULT_TREE_LIMITS = {NODE_MAX 1<<17, DEFAULT_DEPTH 128, 64 MiB}`; depth up to `DEPTH` 256 is opt-in. `LEGACY_TREE_LIMITS = {64,16,4096}` is
  available for callers that want the old caps. `Tree.init(app, limits = DEFAULT)` and
  `Registry.create(..., limits)` validate limits (INVALID_ELEMENT).
- Sibling-key admission: an (owner, key) open-addressing table with a per-frame stamp replaces the O(fanout)
  duplicate scan in `Frame.add`. Without it, a flat 20k fanout was O(N²) and the default-cap fill hung.
- Layout pass scratch lives in State: `layout_ids/included/source/arena/styles`. The arena holds 3 × children + 2
  entries per level; levels on one recursion chain are disjoint (`layout_arena_capacity`).
- Native layout: `LIMIT = 1<<19`, `DEPTH_LIMIT = 513` (layout levels). `copy_out` checks the output capacity before
  it writes. ABI revision 5 adds field 4 = LIMIT and field 5 = DEPTH_LIMIT; `backend.c3` refuses a mismatch through
  `cache_abi_matches` (C3 check `tree_capacity::cache_abi` tampers fields 4, 5 and the version).
- `ui::layout::Data` records and children are heap buffers that grow geometrically. A pending-parent mark
  (restored by `defer catch`) replaces the `bool[NODE_LIMIT]` seen array.

**Stack depth**
- The depth cap is bounded by the 1 MB Windows main-thread stack. Every tree walk recurses once per level
  (layout request/finish, prepare_regions, paint, semantic projection).
- Before this step, at checked -O0 (`--safe=yes`), the per-level frames were about 25 KB (request_frame_node) and
  20–25 KB (semantic projection), because each bounds check reserves its own message slots. Depth 33+ overflowed.
- Fix: each recursive function keeps only scalars plus the child loop. Per-node work moved into `@noinline`
  helpers (`open_frame_node`, `add_frame_child`, `request_frame_layout`, `node_layout_style`, `finish_frame_node`,
  `admit_frame_child`, `finish_frame_scroll`, `prepare_region_node`, `paint_node_open/own/focus`,
  `project_semantic_self`, `finish_semantic_node`).
- After the split, the C3 walks cost about 1.6 KB per level at checked -O0 (stack margin measured with a stack
  burn probe: 128 extra levels consume about 200 KB).
- Native Taffy recursion costs about 3.3 KB per level in the release DLL (same at -O0 and -O1 C3, measured from
  committed stack pages). At depth 256 that alone is about 850 KB. `native/layout/src/stack.rs` now checks the
  remaining stack (`GetCurrentThreadStackLimits`) before each solve. When `depth × 8 KB + 512 KB` does not fit,
  the solve runs on a temporary Win32 fiber with that reserve. The fiber belongs to the calling thread, so
  measurement callbacks still run on the C3 main thread. No crate is added (stacker/psm would need new registry
  archives). Panics resume on the caller. Other targets call directly (deferred with non-Windows parity).
  - Fiber creation failure returns code 5 (`STACK_UNAVAILABLE`, distinct from the solve's 1/2/4); C3 reports it
    as BACKEND_FAILED. Test: `fiber_create_failure_reports_stack_unavailable` (injected through a test-only seam).
  - HEADROOM 512 KB is sized from -O1 measurements: one rich-paragraph measure callback needs about 380-400 KB.
    The -O0 callback cost is unmeasured; checked -O0 builds run deep text measurement at their own risk.
  - UCRT per-thread data lives in fiber-local storage, so CRT state a callback sets on the fiber (errno, strtok,
    locale) is not seen by the caller after the solve. Measurement callbacks report only through their return
    value and the Invocation context, so nothing relies on it.
  Regression: `depth_limit_chain_solves_on_a_short_stack` (DEPTH_LIMIT chain on a 256 KB thread) overflows
  without the fiber path (STATUS_STACK_OVERFLOW) and passes with it.
- Default depth is 128. At checked -O0 a test function that builds many `Element` values (3224 B each) inline
  can hold a 300+ KB frame. A depth-256 frame under such a caller overflowed the 1 MB main stack in the C3 walks
  (the action-route deep chain). 128 levels need about 210 KB, so a deeper frame faults CAPACITY instead of
  crashing. Depth up to 256 is opt-in: about 420 KB of C3 walk stack at -O0 plus the caller's frame.
- Measured: a bare chain at depth 256 (`max_depth`) and 10k nodes at depth 200 (opt-in limits) complete layout,
  prepaint, paint and commit at -O0 and at -O1.
- Text measurement also uses the caller's stack: one rich paragraph measure/prepare needs about 380-400 KB at -O1
  (`Layout.open_styled` about 61 KB, `TextRuns.canonical` about 16 KB, plus StyledParagraph/WrappedStyledLine
  values). Inside a solve it runs on the fiber (covered by HEADROOM 512 KB); in finish/prepaint it runs on the main
  stack beside the C3 walk. The depth-126 color-text chain needs about 750 KB of the 1 MB stack, so callers must not
  hold large frames under a frame (the color-text check builds its deep chain in its own `@noinline` function: the
  shared `frames()` frame is 374 KB at -O1 and overflowed). Slimming text frames is a text-lane follow-up.
- Iterative walks with explicit stacks (or running the frame phases on a sized fiber) would remove the C3 bound
  and allow a 256 default. Follow-up **1.5H4**.

**Linear-time fixes found by the perf probe**
- `inherited_opacity` scanned every node for each painted node: O(N²·depth), 5.0 s of paint at 10k. Paint now
  passes the ancestors' opacity product down the walk. Only deferred paint roots use the O(N) `ancestor_opacity`.
- `variable_retained_focus_node` scanned every node for each off-screen node (prepare_regions) and in
  `complete_tab_order`: 390 ms of prepaint plus 420 ms of paint at 10k. Prepaint now computes
  `has_retained_focus_rows` once. Without a retained variable row the check is O(1).
- Namespace admission (`prepare_namespace`) scanned the node-capacity-sized candidate and committed namespace
  stores per composed component: O(N·capacity). Admitted namespaces are a dense prefix, so State keeps
  `namespace_candidate_count` / `namespace_count`; lookups, frame-start clear and commit touch only those.
  View-cache replay (`cache_nodes.c3`) appends snapshot namespaces at the count and snapshots read the prefix;
  commit zeroes committed entries past the new count. Guard: `frame_text_cache` nested replay (failed with
  CACHE_ALREADY_BOUND before the view cache followed the prefix).
  Remaining cost is O(distinct namespaces) per admission; many distinct view entities in one frame would want a
  hash (not needed by current proof apps).
- Still O(N²) only behind feature flags: hidden/no-display ancestry (`node_visible/displayed`), a retained focus row,
  tab-group registration (O(depth·N) per focusable), and `drop_subtree_hitboxes` (deferred).

**Perf** (-O1 `--safe=yes`, Windows x64; a chain to depth 200 with leaves spread across its levels; best warm frame,
then the last frame's split)

| nodes | cold | warm best | build | layout | prepaint | paint | commit |
|---|---|---|---|---|---|---|---|
| 1k | 18.9 ms | 7.0 ms | 4.3 | 1.9 | 0.9 | 0.2 | 0.1 |
| 10k | 185 ms | 85.7 ms | 44.6 | 24.8 | 13.1 | 2.4 | 1.3 |
| 100k | 1874 ms | 906 ms | 455 | 237 | 154 | 41 | 19 |

- Scaling is linear: about 9 µs per node per frame. Build costs 4.5 µs per node, mostly the 53 KB `NodeData` write
  per node.
- **100k ceiling**: `NodeData` is 53 136 B (Element 3224, Path 4104 at DEPTH 256, and the inline text-run arrays).
  100k nodes commit about 5.3 GB for nodes alone; the observed working set was 5.8 GB. Memory, not time, limits
  100k. The fix is **1.5H2** (NodeData slimming: inline runs and Path move to side tables). The default node cap
  (131072) is accepted at init, but filling it needs about 7 GB until then.
- Allocations: TrackingAllocator `total_allocation_count` and `stable_commit_count` deltas over 3 warm 10k/depth-200
  frames are 0 and 0.

**Deviations**
- `gpui::FOCUS_PATH_LIMIT` keeps a fixed cap. A deeper focus path faults CAPACITY.
- `WHEEL_BATCH_LIMIT = DEPTH`, and `UNIFORM_SIZING_PASSES = 64` stays a fixed iteration bound.
- The tab bank is sized to `candidate_focus_count`, not node_count: a TabEntry holds `int[DEPTH+1]`.
- Manual layout trees and uniform sample trees use the parent's or the default limits.
- No default-cap node fill test (memory, 1.5H2). The node fault path is tested at small limits and at 20k.
- Default depth 128, not 256 (Stack depth). Checks that pinned old `DEPTH` = 16 as "the default maximum" now use
  `DEFAULT_DEPTH` (actions, platform text checks). The conditional-bindings maximum-scope check now chains
  `input::bindings::CONTEXT_LIMIT` (16) named contexts: that cap was equal to the old DEPTH, and stays 16. A
  focused element with more than 16 named key contexts on its path faults CAPACITY from `key_scopes`.
- Checks that pin the pre-1.5H caps (64 nodes, depth 16, 4 KiB text) init with `LEGACY_TREE_LIMITS`.
- Variable-list visible-only discovery keeps a fixed 64-sample budget (`VARIABLE_SAMPLE_BUDGET`, the pre-1.5H
  element cap) instead of scaling with `TreeLimits.nodes`; a distant physical offset stays bounded work. Checked
  under default limits in `variable_discovery`.

**Security-relevant bounds (native layout)**
- count ≤ LIMIT is checked before any caller memory is read.
- Output capacity ≥ count is checked before writing; `copy_out` checks the length.
- Every parent index must be lower than its child's index.
- Layout depth must be ≤ DEPTH_LIMIT (513).
- ABI fields 4/5 must equal the C3 constants.
- Tests: `node_limit_and_output_capacity_are_checked_before_access` and `trees_above_former_cap_solve`. The
  second fails with the old LIMIT=4096.

**Old-code evidence** (master at 4704a61, `--safe=yes` -O0)
- A probe faults `elements::CAPACITY` for the 10k/depth-200 frame, for 65 flat nodes and for a depth-17 chain.
- `tests/unit/tree_capacity.c3` does not compile on master: `TreeLimits`, `Tree.init(app, limits)` and
  `stable_commit_count` are missing.
