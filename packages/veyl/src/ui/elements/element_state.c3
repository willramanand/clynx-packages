// Keyed element state adapts pinned GPUI window.rs (Zed Industries, Apache-2.0,
// f0d896f2): with_global_id/with_id (3353-3375), use_keyed_state/use_state/
// with_element_state/with_optional_element_state (4587-4730), take/insert
// element state (7607-7631) and Frame::finish retention (1199-1206), plus the
// reuse_prepaint/reuse_paint accessed-state carry for cached views.
// C3 adaptation: the global id is the checked node Path plus a scoped state-id
// stack and a StateKey; storage is keyed by (global id, typeid) like pinned
// (GlobalElementId, TypeId). State is plain C3 data in tree-owned storage, not
// an Entity: there is no observe/notify of the current view, and handles are
// checked weak references that go stale when the state is dropped.
module ui::elements;
import std::math, ui::element_state_value;
excuse { ELEMENT_STATE_TYPE, ELEMENT_STATE_BUSY, STALE_ELEMENT_STATE, INVALID_STATE_KEY }
const ELEMENT_STATE_LIMIT = 256;
const STATE_ID_DEPTH = 8;
const STATE_NAME_LIMIT = 32;
const usz ELEMENT_STATE_SIZE_LIMIT = 1u << 20;
// Pinned ElementId variants used for keyed state. Distinct kinds never collide
// even when their payloads match (pinned enum discriminant).
enum StateKeyKind : char { NONE, INTEGER, NAME, CODE_LOCATION }
// CODE_LOCATION borrows a compile-time $$FILE literal; NAME copies its bytes.
struct StateKey { StateKeyKind kind; uint name_len; ulong value; String file; char[STATE_NAME_LIMIT] name; }
fn StateKey state_id(ulong value) => {.kind=StateKeyKind.INTEGER,.value=value};
fn StateKey? state_name(String name)
{
    if (!name.len || name.len > STATE_NAME_LIMIT) return INVALID_STATE_KEY~;
    StateKey key={.kind=StateKeyKind.NAME,.name_len=(uint)name.len};
    foreach (i,c : name) key.name[i]=c;
    return key;
}
// Pinned use_state keys by #[track_caller] Location; C3 macros expand $$FILE and
// $$LINE at the caller. Two calls on one line share a key (no column).
macro StateKey @state_here() => {.kind=StateKeyKind.CODE_LOCATION,.value=$$LINE,.file=$$FILE};
fn bool same_bytes(char[] a, char[] b) @private
{
    if (a.len != b.len) return false;
    foreach (i,c : a) if (c != b[i]) return false;
    return true;
}
fn bool StateKey.equals(self, StateKey other)
{
    if (self.kind != other.kind || self.value != other.value) return false;
    switch (self.kind)
    {
        case NAME: return self.name_len == other.name_len && same_bytes(self.name[:self.name_len],other.name[:other.name_len]);
        case CODE_LOCATION: return same_bytes(self.file,other.file);
        default: return true;
    }
}
fn bool StateKey.valid(self)
{
    switch (self.kind)
    {
        case INTEGER: return true;
        case NAME: return self.name_len > 0 && self.name_len <= STATE_NAME_LIMIT;
        case CODE_LOCATION: return self.file.len > 0;
        default: return false;
    }
}
alias StateDrop @private = fn void(void* value);
struct StateEntry @private
{
    Path path; StateKey key; StateKey[STATE_ID_DEPTH] scope; uint scope_depth;
    typeid type; void* value; StateDrop drop;
    ulong generation, accessed_epoch; bool alive, busy;
}
struct StateStore @private
{
    StateEntry[ELEMENT_STATE_LIMIT] entries;
    StateKey[STATE_ID_DEPTH] scope; uint scope_depth;
    ulong generation;
    // Pinned request_animation_frame: drafted while a frame builds and
    // published only when that frame commits.
    ulong frame_draft_epoch; uint frame_draft_wait_ms;
    bool frame_requested; uint frame_wait_ms;
}
// Checked weak handle returned by use_keyed_state/use_state. Copying it retains
// nothing; get() fails once the state was dropped or its tree closed.
struct ElementState { Tree* tree; ulong tree_identity, generation; uint slot; typeid type; }
struct AnimationFrameRequest { bool requested; uint wait_ms; }

fn StateStore* ensure_state_store(State* state) @private
{
    if (!state.element_states) state.element_states=mem::new(StateStore);
    return state.element_states;
}
fn void drop_state_entry(StateEntry* entry) @private
{
    void* value=entry.value; StateDrop drop=entry.drop;
    ulong generation=entry.generation;
    *entry={}; entry.generation=generation;
    if (drop) drop(value);
}
fn void close_element_states(State* state) @private
{
    StateStore* store=state.element_states;
    if (!store) return;
    foreach (&entry : store.entries) if (entry.alive) drop_state_entry(entry);
    mem::free(store); state.element_states=null;
}
fn bool state_entry_reused(State* state, StateEntry* entry) @private
{
    // Pinned reuse_prepaint/reuse_paint extend accessed_element_states with the
    // cached range; here a cache hit keeps states under the reused subtree.
    foreach (&node : state.nodes[:state.node_count])
    {
        if (!node.cache.data || !(node.cache.hit || node.cache.replay_only)) continue;
        if (path_equals(node.path,entry.path) || path_ancestor(node.path,entry.path)) return true;
    }
    return false;
}
// Pinned Frame::finish keeps only states accessed by the frame being finished;
// everything else drops with the previous frame.
fn void commit_element_states(State* state, ulong epoch) @private
{
    StateStore* store=state.element_states;
    if (!store) return;
    store.frame_requested=store.frame_draft_epoch == epoch;
    store.frame_wait_ms=store.frame_requested ? store.frame_draft_wait_ms : 0;
    foreach (&entry : store.entries)
    {
        if (!entry.alive || entry.accessed_epoch == epoch) continue;
        if (state_entry_reused(state,entry)) { entry.accessed_epoch=epoch; continue; }
        drop_state_entry(entry);
    }
}
fn void request_animation_frame_draft(State* state, ulong epoch, uint wait_ms) @private
{
    StateStore* store=ensure_state_store(state);
    if (store.frame_draft_epoch != epoch) { store.frame_draft_epoch=epoch; store.frame_draft_wait_ms=wait_ms; return; }
    if (wait_ms < store.frame_draft_wait_ms) store.frame_draft_wait_ms=wait_ms;
}
// Committed request from the last successful frame; hosts schedule one refresh.
fn AnimationFrameRequest? Tree.animation_frame_request(&self)
{
    State* state=validate_tree(self)!;
    if (!state.element_states) return {};
    return {state.element_states.frame_requested,state.element_states.frame_wait_ms};
}
fn bool state_scope_equal(StateEntry* entry, StateStore* store) @private
{
    if (entry.scope_depth != store.scope_depth) return false;
    for (uint i=0;i<store.scope_depth;i++) if (!entry.scope[i].equals(store.scope[i])) return false;
    return true;
}
fn StateEntry*? element_state_entry(Frame frame, Node node, StateKey key, typeid type, usz size, usz alignment, StateDrop drop, bool* fresh) @private
{
    State* state=validate_frame(frame)!;
    NodeData* data=validate_node(frame,node)!;
    if (!key.valid()) return INVALID_STATE_KEY~;
    if (!size || size > ELEMENT_STATE_SIZE_LIMIT || alignment > 16) return INVALID_STATE_KEY~;
    StateStore* store=ensure_state_store(state);
    StateEntry* free_entry;
    foreach (&entry : store.entries)
    {
        if (!entry.alive) { if (!free_entry) free_entry=entry; continue; }
        if (entry.type != type || !entry.key.equals(key) || !path_equals(entry.path,data.path) || !state_scope_equal(entry,store)) continue;
        if (entry.busy) return ELEMENT_STATE_BUSY~;
        entry.accessed_epoch=frame.epoch;
        *fresh=false;
        return entry;
    }
    if (!free_entry) return CAPACITY~;
    if (store.generation == ulong::max) return GENERATION_EXHAUSTED~;
    void* value=mem::calloc((sz)size);
    ulong generation=++store.generation;
    *free_entry={.path=data.path,.key=key,.scope=store.scope,.scope_depth=store.scope_depth,
        .type=type,.value=value,.drop=drop,.generation=generation,.accessed_epoch=frame.epoch,.alive=true};
    *fresh=true;
    return free_entry;
}
fn void end_element_state(StateEntry* entry) @private { entry.busy=false; }

// Pinned with_element_state: the body sees the state carried from the previous
// frame (fresh=false) or the lazily evaluated init (fresh=true). The state stays
// stored for the next frame only while some committed frame accesses it again.
// Reentrant access to the same (id,type) fails with ELEMENT_STATE_BUSY.
// The pointer is borrowed for the body only. A fresh state is inserted before
// the body runs and is kept even when the body exits early.
macro void? Frame.@with_element_state(self, Node node, StateKey key, $Type, #init; @body(state, fresh))
{
    bool fresh;
    StateEntry* entry=element_state_entry(self,node,key,$Type::typeid,$Type::size,$Type::alignment,&ui::element_state_value::release{$Type},&fresh)!;
    entry.busy=true;
    defer end_element_state(entry);
    // Busy while init runs too: init cannot reenter its own (id,type).
    if (fresh) *($Type*)entry.value=#init;
    @body(($Type*)entry.value,fresh);
}
// Pinned with_optional_element_state: StateKey kind NONE means "no id"; the body
// then gets a null state and nothing is stored.
macro void? Frame.@with_optional_element_state(self, Node node, StateKey key, $Type, #init; @body(state, fresh))
{
    if (key.kind == StateKeyKind.NONE)
    {
        (void)validate_node(self,node)!;
        $Type* none=null;
        @body(none,false);
    }
    else
    {
        self.@with_element_state(node,key,$Type,#init; state, fresh) { @body(state,fresh); }!;
    }
}
// Pinned with_global_id/with_id: push a state id segment for nested lookups.
// C3 node paths stay key/namespace based; this scopes state ids only.
macro void? Frame.@with_state_id(self, StateKey key; @body())
{
    State* state=validate_frame(self)!;
    if (!key.valid()) return INVALID_STATE_KEY~;
    StateStore* store=ensure_state_store(state);
    if (store.scope_depth == STATE_ID_DEPTH) return CAPACITY~;
    store.scope[store.scope_depth++]=key;
    defer { store.scope[--store.scope_depth]={}; }
    @body();
}
// Pinned use_keyed_state: returns a handle to state that lives while the node
// path + key is accessed by consecutive committed frames.
macro ElementState? Frame.@use_keyed_state(self, Node node, StateKey key, $Type, #init)
{
    bool fresh;
    StateEntry* entry=element_state_entry(self,node,key,$Type::typeid,$Type::size,$Type::alignment,&ui::element_state_value::release{$Type},&fresh)!;
    if (fresh)
    {
        entry.busy=true;
        defer end_element_state(entry);
        *($Type*)entry.value=#init;
    }
    StateStore* store=self.tree.state.element_states;
    uint slot=(uint)(entry-&store.entries[0]);
    return {self.tree,self.tree.identity,entry.generation,slot+1,$Type::typeid};
}
// Pinned use_state: keyed by the caller's code location.
macro ElementState? Frame.@use_state(self, Node node, $Type, #init)
{
    StateKey key={.kind=StateKeyKind.CODE_LOCATION,.value=$$LINE,.file=$$FILE};
    return self.@use_keyed_state(node,key,$Type,#init);
}
fn StateEntry*? resolve_element_state(ElementState handle, typeid type) @private
{
    // The Tree storage itself must outlive the handle (as for every Tree query).
    if (!handle.tree || !handle.slot) return STALE_ELEMENT_STATE~;
    State* state=validate_tree(handle.tree)!;
    if (handle.tree.identity != handle.tree_identity) return STALE_ELEMENT_STATE~;
    StateStore* store=state.element_states;
    if (!store || handle.slot > ELEMENT_STATE_LIMIT) return STALE_ELEMENT_STATE~;
    StateEntry* entry=&store.entries[handle.slot-1];
    if (!entry.alive || entry.generation != handle.generation) return STALE_ELEMENT_STATE~;
    if (entry.type != type || handle.type != type) return ELEMENT_STATE_TYPE~;
    if (entry.busy) return ELEMENT_STATE_BUSY~;
    return entry;
}
fn bool ElementState.alive(self) { if (catch resolve_element_state(self,self.type)) return false; return true; }
// Borrowed until the next frame commit, tree close, or reentrant access.
macro ElementState.get(self, $Type) => ($Type*)resolve_element_state(self,$Type::typeid)!.value;

module ui::element_state_value <Type>;
fn void release(void* value)
{
    $if $defined(Type.dispose):
        ((Type*)value).dispose();
    $endif
    mem::free(value);
}
