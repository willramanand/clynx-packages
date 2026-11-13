// Original C3 storage for the element tree's per-node buffers (step 1.5H).
// Each buffer reserves address space for its configured cap once and commits
// pages on demand, so element pointers stay valid as a frame grows and
// warmed frames commit and allocate nothing. See docs/architecture/tree-capacity.md.
module ui::elements;
import std::core::mem::vm, ui::layout;

// Compile-time Path capacity; TreeLimits.depth may be lower, never higher.
const DEPTH = 256;
// Largest configurable element count per frame; mirrors ui::layout's element share.
const NODE_MAX = 1u << 17;
const sz TEXT_MAX = (sz)1 << 30;

struct TreeLimits
{
    uint nodes;      // elements per frame, root included
    uint depth;      // path depth, root at depth 1
    sz text_bytes;   // element text bytes per frame
}
// Default depth: frame walks recurse once per level on the caller's stack
// (~1.6 KB per level at checked -O0), so 128 levels leave room on a 1 MB main
// stack beside large -O0 caller frames; a deeper frame faults CAPACITY instead
// of overflowing. Up to DEPTH is opt-in via TreeLimits (see tree-capacity.md).
const DEFAULT_DEPTH = 128;
// 131072 elements covers the 100k mounted-node target with headroom; three
// layout nodes per element stay under ui::layout::NODE_LIMIT. DEPTH equals the
// Path capacity; ui::layout::DEPTH_LIMIT covers 2 * DEPTH + 1 layout levels
// (content + children wrap). 64 MiB text is ~512 B per element.
const TreeLimits DEFAULT_TREE_LIMITS = {NODE_MAX, DEFAULT_DEPTH, (sz)64 * 1024 * 1024};
$assert ui::layout::DEPTH_LIMIT >= 2 * DEPTH + 1;
// The pre-1.5H fixed caps, for checks that pin behavior at those bounds.
const TreeLimits LEGACY_TREE_LIMITS = {64, 16, 4096};

fn bool TreeLimits.valid(self) =>
    self.nodes >= 1 && self.nodes <= NODE_MAX && self.depth >= 1 && self.depth <= DEPTH &&
    self.text_bytes >= 1 && self.text_bytes <= TEXT_MAX;

// Committed-range growth events across all trees; steady-state frames add none.
ulong stable_commits @private;
// Test seam: when nonzero, the commit that would make stable_commits reach this
// value fails with OUT_OF_MEMORY (simulated commit failure; one compare in
// production, where it stays zero).
ulong stable_commit_failure @private;
fn ulong stable_commit_count() @private => stable_commits;

<*
 Reserves address space for `capacity` elements without committing pages.
 The slice keeps the base pointer with length zero.
*>
macro void? @stable_reserve(#slice, sz capacity) @private
{
    var $Elem = $Typeof(#slice)::inner;
    $assert $Elem::size > 0;
    if (capacity <= 0 || capacity > sz::max / $Elem::size) return CAPACITY~;
    void* base = vm::alloc(capacity * $Elem::size, vm::VirtualMemoryAccess.PROTECTED)!;
    #slice = (($Elem*)base)[:0];
}
// Geometric growth target for a domain holding `current` elements.
fn sz stable_target(sz current, sz count, sz capacity) @private
{
    sz next = current * 2;
    if (next < count) next = count;
    if (next < 64) next = 64;
    if (next > capacity) next = capacity;
    return next;
}
<*
 Commits exactly `count` elements (page rounded, never past the reservation);
 the slice length becomes `count`. Committed pages read as zero on first commit;
 addresses never move. Shrinking is a no-op.
*>
macro void? @stable_commit(#slice, sz count, sz capacity) @private
{
    var $Elem = $Typeof(#slice)::inner;
    if (count <= (sz)#slice.len) return;
    if (count > capacity || !#slice.ptr) return CAPACITY~;
    sz bytes = mem::aligned_offset(count * $Elem::size, mem::os_pagesize());
    sz reserved = vm::aligned_alloc_size(capacity * $Elem::size);
    if (bytes > reserved) bytes = reserved;
    if (stable_commit_failure && stable_commits + 1 == stable_commit_failure) return mem::OUT_OF_MEMORY~;
    vm::commit(#slice.ptr, bytes)!;
    stable_commits++;
    #slice = #slice.ptr[:count];
}
macro void @stable_release(#slice, sz capacity) @private
{
    var $Elem = $Typeof(#slice)::inner;
    if (#slice.ptr) (void)vm::release(#slice.ptr, capacity * $Elem::size);
    #slice = {};
}
// Per-frame shadow arena: the legacy 1024 floor, two shadows per element beyond it.
fn sz shadow_capacity(TreeLimits limits) @private =>
    (sz)limits.nodes * 2 > ui::SHADOW_CAPACITY ? (sz)limits.nodes * 2 : ui::SHADOW_CAPACITY;
// One slot per element, as before 1.5H; reserved identities count against it.
fn sz slot_limit(TreeLimits limits) @private => (sz)limits.nodes;
// Per-level child lists of request_frame_node: 3 * children + 2 per active
// level; children of one recursion chain are disjoint, so 3 * nodes + 2 * depth.
fn sz layout_arena_capacity(TreeLimits limits) @private => (sz)limits.nodes * 3 + (sz)limits.depth * 2 + 2;
fn sz slot_lookup_limit(TreeLimits limits) @private
{
    sz size = 64;
    while (size < slot_limit(limits) * 2) size *= 2;
    return size;
}

fn void? reserve_tree_storage(State* state) @private
{
    sz nodes = state.limits.nodes;
    sz slots = slot_limit(state.limits);
    @stable_reserve(state.nodes, nodes)!;
    @stable_reserve(state.callback_text_start, nodes)!;
    @stable_reserve(state.callback_text_active, nodes)!;
    @stable_reserve(state.namespaces, nodes)!;
    @stable_reserve(state.namespace_candidates, nodes)!;
    @stable_reserve(state.hits, nodes)!;
    @stable_reserve(state.candidate_hits, nodes)!;
    @stable_reserve(state.scroll_regions, nodes)!;
    @stable_reserve(state.candidate_scroll_regions, nodes)!;
    @stable_reserve(state.tracked, nodes)!;
    @stable_reserve(state.tracked_focus, nodes)!;
    @stable_reserve(state.retired_focus, nodes)!;
    @stable_reserve(state.focus_entries, nodes)!;
    @stable_reserve(state.candidate_focus, nodes)!;
    @stable_reserve(state.focus_scopes, nodes)!;
    @stable_reserve(state.candidate_focus_scopes, nodes)!;
    @stable_reserve(state.fields, nodes)!;
    @stable_reserve(state.candidate_fields, nodes)!;
    @stable_reserve(state.actions, nodes)!;
    @stable_reserve(state.candidate_actions, nodes)!;
    @stable_reserve(state.named_contexts, nodes)!;
    @stable_reserve(state.candidate_named_contexts, nodes)!;
    @stable_reserve(state.scratch_order, nodes)!;
    @stable_reserve(state.scratch_rank, nodes)!;
    @stable_reserve(state.scratch_index, nodes)!;
    @stable_reserve(state.scratch_paint, nodes)!;
    @stable_reserve(state.layout_ids, nodes)!;
    @stable_reserve(state.layout_included, nodes)!;
    @stable_reserve(state.scratch_x, nodes)!;
    @stable_reserve(state.scratch_y, nodes)!;
    @stable_reserve(state.scratch_flag, nodes)!;
    @stable_reserve(state.slots, slots)!;
    @stable_reserve(state.candidate, slots)!;
    @stable_reserve(state.slot_paths, slots)!;
    @stable_reserve(state.issued, slots)!;
    @stable_reserve(state.reserved_candidates, slots)!;
    @stable_reserve(state.candidate_fresh, slots)!;
    @stable_reserve(state.scroll_changed, slots)!;
    @stable_reserve(state.scroll_offset_x, slots)!;
    @stable_reserve(state.scroll_offset_y, slots)!;
    @stable_reserve(state.slot_scratch, slots)!;
    @stable_reserve(state.slot_lookup, slot_lookup_limit(state.limits))!;
    @stable_reserve(state.layout_source, layout::NODE_LIMIT)!;
    @stable_reserve(state.sibling_keys, sibling_capacity(state.limits))!;
    @stable_reserve(state.layout_styles, state.limits.depth)!;
    @stable_reserve(state.layout_arena, layout_arena_capacity(state.limits))!;
    state.tab_order = mem::new(TabOrder);
    @stable_reserve(state.tab_order.banks[0].entries, nodes)!;
    @stable_reserve(state.tab_order.banks[1].entries, nodes)!;
    @stable_reserve(state.text, state.limits.text_bytes)!;
    @stable_reserve(state.committed_text, state.limits.text_bytes)!;
    @stable_reserve(state.shadow_styles, shadow_capacity(state.limits))!;
}
fn void release_tree_storage(State* state) @private
{
    sz nodes = state.limits.nodes;
    sz slots = slot_limit(state.limits);
    @stable_release(state.nodes, nodes);
    @stable_release(state.callback_text_start, nodes);
    @stable_release(state.callback_text_active, nodes);
    @stable_release(state.namespaces, nodes);
    @stable_release(state.namespace_candidates, nodes);
    @stable_release(state.hits, nodes);
    @stable_release(state.candidate_hits, nodes);
    @stable_release(state.scroll_regions, nodes);
    @stable_release(state.candidate_scroll_regions, nodes);
    @stable_release(state.tracked, nodes);
    @stable_release(state.tracked_focus, nodes);
    @stable_release(state.retired_focus, nodes);
    @stable_release(state.focus_entries, nodes);
    @stable_release(state.candidate_focus, nodes);
    @stable_release(state.focus_scopes, nodes);
    @stable_release(state.candidate_focus_scopes, nodes);
    @stable_release(state.fields, nodes);
    @stable_release(state.candidate_fields, nodes);
    @stable_release(state.actions, nodes);
    @stable_release(state.candidate_actions, nodes);
    @stable_release(state.named_contexts, nodes);
    @stable_release(state.candidate_named_contexts, nodes);
    @stable_release(state.scratch_order, nodes);
    @stable_release(state.scratch_rank, nodes);
    @stable_release(state.scratch_index, nodes);
    @stable_release(state.scratch_paint, nodes);
    @stable_release(state.layout_ids, nodes);
    @stable_release(state.layout_included, nodes);
    @stable_release(state.scratch_x, nodes);
    @stable_release(state.scratch_y, nodes);
    @stable_release(state.scratch_flag, nodes);
    @stable_release(state.slots, slots);
    @stable_release(state.candidate, slots);
    @stable_release(state.slot_paths, slots);
    @stable_release(state.issued, slots);
    @stable_release(state.reserved_candidates, slots);
    @stable_release(state.candidate_fresh, slots);
    @stable_release(state.scroll_changed, slots);
    @stable_release(state.scroll_offset_x, slots);
    @stable_release(state.scroll_offset_y, slots);
    @stable_release(state.slot_scratch, slots);
    @stable_release(state.slot_lookup, slot_lookup_limit(state.limits));
    @stable_release(state.text, state.limits.text_bytes);
    @stable_release(state.committed_text, state.limits.text_bytes);
    @stable_release(state.shadow_styles, shadow_capacity(state.limits));
    @stable_release(state.layout_source, layout::NODE_LIMIT);
    @stable_release(state.sibling_keys, sibling_capacity(state.limits));
    @stable_release(state.layout_styles, state.limits.depth);
    @stable_release(state.layout_arena, layout_arena_capacity(state.limits));
    if (state.tab_order)
    {
        @stable_release(state.tab_order.banks[0].entries, nodes);
        @stable_release(state.tab_order.banks[1].entries, nodes);
        mem::free(state.tab_order); state.tab_order = null;
    }
    state.node_capacity = 0; state.slot_capacity = 0;
}
// Every node-indexed buffer holds at least `count` elements afterwards.
fn void? grow_node_domain(State* state, uint count) @private
{
    if (count <= state.node_capacity) return;
    sz limit = state.limits.nodes;
    if (count > limit) return CAPACITY~;
    sz next = stable_target(state.node_capacity, count, limit);
    @stable_commit(state.nodes, next, limit)!;
    @stable_commit(state.callback_text_start, next, limit)!;
    @stable_commit(state.callback_text_active, next, limit)!;
    @stable_commit(state.namespaces, next, limit)!;
    @stable_commit(state.namespace_candidates, next, limit)!;
    @stable_commit(state.hits, next, limit)!;
    @stable_commit(state.candidate_hits, next, limit)!;
    @stable_commit(state.scroll_regions, next, limit)!;
    @stable_commit(state.candidate_scroll_regions, next, limit)!;
    @stable_commit(state.tracked, next, limit)!;
    @stable_commit(state.tracked_focus, next, limit)!;
    @stable_commit(state.retired_focus, next, limit)!;
    @stable_commit(state.focus_entries, next, limit)!;
    @stable_commit(state.candidate_focus, next, limit)!;
    @stable_commit(state.focus_scopes, next, limit)!;
    @stable_commit(state.candidate_focus_scopes, next, limit)!;
    @stable_commit(state.fields, next, limit)!;
    @stable_commit(state.candidate_fields, next, limit)!;
    @stable_commit(state.actions, next, limit)!;
    @stable_commit(state.candidate_actions, next, limit)!;
    @stable_commit(state.named_contexts, next, limit)!;
    @stable_commit(state.candidate_named_contexts, next, limit)!;
    @stable_commit(state.scratch_order, next, limit)!;
    @stable_commit(state.scratch_rank, next, limit)!;
    @stable_commit(state.scratch_index, next, limit)!;
    @stable_commit(state.scratch_paint, next, limit)!;
    @stable_commit(state.layout_ids, next, limit)!;
    @stable_commit(state.layout_included, next, limit)!;
    @stable_commit(state.scratch_x, next, limit)!;
    @stable_commit(state.scratch_y, next, limit)!;
    @stable_commit(state.scratch_flag, next, limit)!;
    // Capacity is published only after every dependent store grew: a failed
    // grow leaves node_capacity at the old value, so the next attempt retries
    // all of them (each commit is idempotent for already-committed ranges).
    grow_sibling_keys(state, next)!;
    grow_side_stores(state, next)!;
    state.node_capacity = (uint)next;
}
fn void? grow_slot_domain(State* state, uint count) @private
{
    if (count <= state.slot_capacity) return;
    sz limit = slot_limit(state.limits);
    if (count > limit) return CAPACITY~;
    sz next = stable_target(state.slot_capacity, count, limit);
    @stable_commit(state.slots, next, limit)!;
    @stable_commit(state.candidate, next, limit)!;
    @stable_commit(state.slot_paths, next, limit)!;
    @stable_commit(state.issued, next, limit)!;
    @stable_commit(state.reserved_candidates, next, limit)!;
    @stable_commit(state.candidate_fresh, next, limit)!;
    @stable_commit(state.scroll_changed, next, limit)!;
    @stable_commit(state.scroll_offset_x, next, limit)!;
    @stable_commit(state.scroll_offset_y, next, limit)!;
    @stable_commit(state.slot_scratch, next, limit)!;
    state.slot_capacity = (uint)next;
}
fn void? grow_text(State* state, sz count) @private
{
    if (count <= (sz)state.text.len) return;
    if (count > state.limits.text_bytes) return CAPACITY~;
    // The committed copy grows with the build arena, so commit's copy cannot fail.
    sz target = stable_target(state.text.len, count, state.limits.text_bytes);
    @stable_commit(state.committed_text, target, state.limits.text_bytes)!;
    @stable_commit(state.text, target, state.limits.text_bytes)!;
}
fn void? grow_shadows(State* state, sz count) @private
{
    if (count <= (sz)state.shadow_styles.len) return;
    sz limit = shadow_capacity(state.limits);
    if (count > limit) return CAPACITY~;
    @stable_commit(state.shadow_styles, stable_target(state.shadow_styles.len, count, limit), limit)!;
}

// Zeroes the first `count` committed elements.
macro void @stable_clear(#slice, sz count) @private
{
    var $Elem = $Typeof(#slice)::inner;
    if (count > (sz)#slice.len) count = (sz)#slice.len;
    if (count > 0) mem::clear(#slice.ptr, count * $Elem::size);
}
// Grows a reserved buffer geometrically so it holds at least `count` elements.
macro void? @stable_ensure(#slice, sz count, sz capacity) @private
{
    if (count <= (sz)#slice.len) return;
    if (count > capacity) return CAPACITY~;
    @stable_commit(#slice, stable_target(#slice.len, count, capacity), capacity)!;
}
// Swaps two buffers of one reservation size (draft/current double buffers).
macro void @stable_swap(#a, #b) @private
{
    var tmp = #a;
    #a = #b;
    #b = tmp;
}

// Lazily created per-node side banks track the node domain: every node index
// below node_capacity is addressable in each existing bank.
fn void? grow_side_stores(State* state, sz count) @private
{
    if (state.listeners)
    {
        grow_listener_bank(state.listeners.current, count, state.limits)!;
        grow_listener_bank(state.listeners.draft, count, state.limits)!;
    }
    if (state.semantics)
    {
        grow_semantic_bank(state.semantics.current, count, state.limits)!;
        grow_semantic_bank(state.semantics.draft, count, state.limits)!;
    }
}
// Retained-identity matching: index a prior bank's ElementIds by slot through
// state.slot_scratch (bank position + 1), look up, then unindex every entry so
// the scratch is all zero again. O(1) per lookup instead of a bank rescan.
fn void index_slot(State* state, ElementId id, uint position) @private
{
    if (id.slot && id.slot <= state.slot_scratch.len && !state.slot_scratch[id.slot - 1]) state.slot_scratch[id.slot - 1] = position + 1;
}
fn uint indexed_slot(State* state, ElementId id) @private =>
    id.slot && id.slot <= state.slot_scratch.len ? state.slot_scratch[id.slot - 1] : 0;
fn void unindex_slot(State* state, ElementId id) @private
{
    if (id.slot && id.slot <= state.slot_scratch.len) state.slot_scratch[id.slot - 1] = 0;
}

// Per-frame (owner, key) index for Frame.add's duplicate-sibling check: O(1)
// per admission instead of a sibling-list scan (O(fanout); O(N^2) for wide
// parents). Open addressing at load <= 1/2; entries whose stamp differs from
// sibling_stamp are empty, so begin() clears nothing.
struct SiblingKey @private { Key key; uint owner; uint stamp; }
fn sz sibling_table_size(sz nodes) @private
{
    sz size = 64;
    while (size < nodes * 2) size *= 2;
    return size;
}
fn sz sibling_capacity(TreeLimits limits) @private => sibling_table_size(limits.nodes);
fn uint sibling_slot(Key key, uint owner, sz mask) @private
{
    ulong h = (ulong)key ^ ((ulong)owner * 0x9E3779B97F4A7C15);
    h ^= h >> 31; h *= 0xBF58476D1CE4E5B9; h ^= h >> 29;
    return (uint)(h & (ulong)mask);
}
fn bool sibling_key_taken(State* state, uint owner, Key key) @private
{
    sz mask = state.sibling_keys.len - 1;
    for (uint at = sibling_slot(key, owner, mask);; at = (uint)(((sz)at + 1) & mask))
    {
        SiblingKey* entry = &state.sibling_keys[at];
        if (entry.stamp != state.sibling_stamp) return false;
        if (entry.owner == owner && entry.key == key) return true;
    }
}
// Infallible: the table holds >= 2 * node_capacity entries (grow_node_domain).
fn void insert_sibling_key(State* state, uint owner, Key key) @private
{
    sz mask = state.sibling_keys.len - 1;
    uint at = sibling_slot(key, owner, mask);
    while (state.sibling_keys[at].stamp == state.sibling_stamp) at = (uint)(((sz)at + 1) & mask);
    state.sibling_keys[at] = {key, owner, state.sibling_stamp};
}
// New frame: retire every entry by advancing the stamp (clear on wrap).
fn void begin_sibling_keys(State* state) @private
{
    if (++state.sibling_stamp == 0)
    {
        @stable_clear(state.sibling_keys, state.sibling_keys.len);
        state.sibling_stamp = 1;
    }
}
// Grows with the node domain; positions depend on the table size, so the
// current frame's links are re-inserted after growth.
fn void? grow_sibling_keys(State* state, sz nodes) @private
{
    sz size = sibling_table_size(nodes);
    if (size <= state.sibling_keys.len) return;
    @stable_commit(state.sibling_keys, size, sibling_capacity(state.limits))!;
    begin_sibling_keys(state);
    for (uint owner = 0; owner < state.node_count; owner++)
    {
        for (uint child = state.nodes[owner].first_child; child; child = state.nodes[child - 1].next_sibling)
        {
            insert_sibling_key(state, owner, state.nodes[child - 1].style.key);
        }
    }
}
