// Behavioral adaptation of GPUI Hitbox, HitboxBehavior, HitTest, insert_hitbox,
// is_hovered/should_handle_scroll and capture_pointer/release_pointer.
// Reference: Zed Industries, Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591,
// crates/gpui/src/window.rs. Bounded per-tree C3 banks replace Frame vectors.
module ui::elements;
import ui, std::math, input, gpui @public;
// TOOLTIP_UNSUPPORTED: a list or cached view admitted inside a tooltip body.
excuse { NO_HITBOX, TOOLTIP_UNSUPPORTED }
// Hitboxes per frame: one per node plus custom prepaint insertions.
fn sz hitbox_capacity(TreeLimits limits) @private => (sz)limits.nodes * 2;
enum HitboxBehavior : uint
{
    NORMAL,                    // Hovered with every other hitbox under the mouse.
    BLOCK_MOUSE,               // Hitboxes behind it are neither hovered nor scroll targets.
    BLOCK_MOUSE_EXCEPT_SCROLL, // Hitboxes behind it are not hovered but still handle scroll.
}
// Per-frame identity. A fresh id is issued for each insertion; ids from an
// earlier frame never match hitboxes of a later frame.
struct HitboxId { ulong tree, value; }
fn bool HitboxId.equals(self, HitboxId other) => self.tree == other.tree && self.value == other.value;
fn bool HitboxId.present(self) => self.value != 0;
struct Hitbox { HitboxId id; ui::Rect bounds, content_mask; HitboxBehavior behavior; }
struct HitboxEntry @private { Hitbox box; ElementId element; uint node, seq, sub; ulong order; }
// `ids` is reserved to hitbox_capacity and grown in lockstep with the draft bank.
struct HitTestRecord @private { HitboxId[] ids; uint count, hover_count; }
struct HitboxStore @private
{
    HitboxEntry[] current, draft; // double buffer, swapped at commit
    uint current_count, draft_count, draft_seq;
    ulong next_id;
    HitTestRecord mouse_test, draft_test, query_test;
    bool draft_ready, keyboard;
    HitboxId captured;
    InteractionNode[] interactions, draft_interactions; // reserved to limits.nodes
    uint interaction_count, draft_interaction_count;
    uint tooltip_node; // draft tooltip anchored container index + 1
    uint tooltip_owner; // draft tooltip source node index + 1
    ElementId tooltip_source, draft_tooltip_source;
    ui::Rect tooltip_bounds, draft_tooltip_bounds;
    bool tooltip_present, draft_tooltip_present;
    gpui::Deferred hover_delivery;
    bool hover_retry, building_tooltip;
}
fn void release_hitbox_buffers(HitboxStore* store, TreeLimits limits) @private
{
    sz boxes=hitbox_capacity(limits);
    @stable_release(store.current,boxes); @stable_release(store.draft,boxes);
    @stable_release(store.mouse_test.ids,boxes); @stable_release(store.draft_test.ids,boxes);
    @stable_release(store.query_test.ids,boxes);
    @stable_release(store.interactions,limits.nodes); @stable_release(store.draft_interactions,limits.nodes);
}
fn HitboxStore*? ensure_hitboxes(State* state) @private
{
    if (state.hitboxes) return state.hitboxes;
    HitboxStore* store=mem::new(HitboxStore);
    defer catch { release_hitbox_buffers(store,state.limits); mem::free(store); }
    sz boxes=hitbox_capacity(state.limits);
    @stable_reserve(store.current,boxes)!; @stable_reserve(store.draft,boxes)!;
    @stable_reserve(store.mouse_test.ids,boxes)!; @stable_reserve(store.draft_test.ids,boxes)!;
    @stable_reserve(store.query_test.ids,boxes)!;
    @stable_reserve(store.interactions,state.limits.nodes)!; @stable_reserve(store.draft_interactions,state.limits.nodes)!;
    state.hitboxes=store;
    return store;
}
fn void close_hitboxes(State* state) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store) return;
    (void)store.hover_delivery.cancel();
    release_hitbox_buffers(store,state.limits);
    mem::free(store); state.hitboxes=null;
}
// Pinned Frame::hit_test: reverse paint order; the first BLOCK_MOUSE_EXCEPT_SCROLL
// fixes the hover prefix, BLOCK_MOUSE stops collection.
fn void hit_test(HitboxEntry[] entries, float x, float y, HitTestRecord* out) @private
{
    out.count=0; out.hover_count=0;
    bool set_hover=false;
    for (sz i=entries.len; i>0; i--)
    {
        Hitbox box=entries[i-1].box;
        ui::Rect? bounds=box.bounds.intersection(box.content_mask);
        if (catch bounds) continue;
        if (!bounds.contains(x,y)) continue;
        out.ids[out.count++]=box.id;
        if (!set_hover && box.behavior == HitboxBehavior.BLOCK_MOUSE_EXCEPT_SCROLL) { out.hover_count=out.count; set_hover=true; }
        if (box.behavior == HitboxBehavior.BLOCK_MOUSE) break;
    }
    if (!set_hover) out.hover_count=out.count;
}
fn bool test_hovers(HitTestRecord* test, HitboxId id) @private
{
    if (!id.present()) return false;
    for (uint i=0;i<test.hover_count;i++) if (test.ids[i].equals(id)) return true;
    return false;
}
fn bool test_contains(HitTestRecord* test, HitboxId id) @private
{
    if (!id.present()) return false;
    for (uint i=0;i<test.count;i++) if (test.ids[i].equals(id)) return true;
    return false;
}
// Pinned HitboxId::is_hovered: capture wins; keyboard modality suppresses hover.
fn bool hovered_in(HitboxStore* store, HitTestRecord* test, HitboxId id, bool ignore_keyboard=false) @private
{
    if (!store || !id.present()) return false;
    if (store.captured.present() && store.captured.equals(id)) return true;
    if (store.keyboard && !ignore_keyboard) return false;
    return test_hovers(test,id);
}
fn bool hitbox_hovered(State* state, HitboxId id) @private => state.hitboxes && hovered_in(state.hitboxes,&state.hitboxes.mouse_test,id);
fn bool hitbox_scroll_target(State* state, HitboxId id) @private => state.hitboxes && test_contains(&state.hitboxes.mouse_test,id);
// Frame-time queries see the next frame once its hitboxes are complete.
fn HitTestRecord* frame_test(HitboxStore* store) @private => store.draft_ready ? &store.draft_test : &store.mouse_test;
fn void refresh_mouse_test(State* state) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store) return;
    hit_test(store.current[:store.current_count],state.pointer.x,state.pointer.y,&store.mouse_test);
}
fn void? begin_hitboxes(State* state) @private
{
    HitboxStore* store=ensure_hitboxes(state)!;
    store.draft_count=0; store.draft_seq=0; store.draft_ready=false; store.draft_test.count=0; store.draft_test.hover_count=0;
    store.draft_interaction_count=0; store.draft_tooltip_present=false; store.draft_tooltip_source={};
    foreach (&node : state.nodes[:state.node_count]) node.hitbox={};
}
fn Hitbox? push_hitbox(State* state, uint node, ui::Rect bounds, ui::Rect mask, HitboxBehavior behavior, bool custom) @private
{
    HitboxStore* store=ensure_hitboxes(state)!;
    if (!finite_rect(bounds) || !finite_rect(mask) || (uint)behavior > 2) return INVALID_ELEMENT~;
    // Every bank and test record grows together, so hit_test never outruns its output.
    sz boxes=hitbox_capacity(state.limits); sz need=(sz)store.draft_count+1;
    @stable_ensure(store.draft,need,boxes)!; @stable_ensure(store.current,need,boxes)!;
    @stable_ensure(store.mouse_test.ids,need,boxes)!; @stable_ensure(store.draft_test.ids,need,boxes)!;
    @stable_ensure(store.query_test.ids,need,boxes)!;
    if (store.next_id == ulong::max) return GENERATION_EXHAUSTED~;
    uint seq; uint sub;
    if (custom)
    {
        bool found=false;
        foreach (entry : store.draft[:store.draft_count])
        {
            if (entry.node != node) continue;
            if (!found) { seq=entry.seq; found=true; }
            sub=math::max(sub,entry.sub+1);
        }
        if (!found) return NO_HITBOX~;
    }
    else { seq=store.draft_seq++; }
    Hitbox box={{state.owner.identity,++store.next_id},bounds,mask,behavior};
    store.draft[store.draft_count++]={box,state.nodes[node].id,node,seq,sub,0};
    return box;
}
// Every displayed node receives a hitbox (pinned Div inserts one only when it
// has interactivity; a NORMAL hitbox that nobody queries changes no result).
fn void? insert_node_hitbox(State* state, uint index) @private
{
    NodeData* node=&state.nodes[index];
    node.hitbox=push_hitbox(state,index,node.bounds,node.clip_bounds,node.style.hitbox_mode,false)!.id;
}
fn void drop_subtree_hitboxes(State* state, uint root) @private
{
    HitboxStore* store=state.hitboxes;
    uint kept=0;
    for (uint i=0;i<store.draft_count;i++)
    {
        uint node=store.draft[i].node;
        if (node == root || path_ancestor(&state.nodes[root].path,&state.nodes[node].path)) { state.nodes[node].hitbox={}; continue; }
        store.draft[kept++]=store.draft[i];
    }
    store.draft_count=kept;
}
// Hitboxes are inserted in prepare order; deferred subtrees then sort by paint
// rank, exactly like legacy hits, so the stack matches the painted overlay.
fn void? finish_hitboxes(State* state) @private
{
    HitboxStore* store=ensure_hitboxes(state)!;
    uint[] sorted=state.scratch_order; uint count=deferred_round(state,sorted,false);
    uint[] ranks=state.scratch_rank;
    @stable_clear(ranks,state.node_count);
    if (count)
    {
        for (uint index=0;index<state.node_count;index++)
        {
            uint owner=deferred_owner(state,index);
            if (!owner) continue;
            foreach (rank,root : sorted[:count]) if (root+1 == owner) { ranks[index]=(uint)rank+1; break; }
        }
    }
    foreach (&entry : store.draft[:store.draft_count]) entry.order=((ulong)ranks[entry.node] << 40) | ((ulong)entry.seq << 16) | (ulong)entry.sub;
    for (uint i=1;i<store.draft_count;i++)
    {
        HitboxEntry next=store.draft[i]; uint at=i;
        while (at && store.draft[at-1].order > next.order) { store.draft[at]=store.draft[at-1]; at--; }
        store.draft[at]=next;
    }
    hit_test(store.draft[:store.draft_count],state.pointer.x,state.pointer.y,&store.draft_test);
    store.draft_ready=true;
}
fn void commit_hitboxes(State* state) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store) return;
    @stable_swap(store.current,store.draft); store.current_count=store.draft_count;
    @stable_swap(store.mouse_test,store.draft_test);
    store.draft_ready=false;
    commit_interactions(state,store);
}
// Modality and mouse hit test refresh before any mouse listener runs (pinned
// Window::dispatch_event + dispatch_mouse_event against the rendered frame).
fn void? track_hit_event(State* state, input::Event event) @private
{
    HitboxStore* store=ensure_hitboxes(state)!;
    bool keyboard=store.keyboard;
    if (event.kind == input::Kind.KEY_DOWN) keyboard=true;
    if (event.kind == input::Kind.MOVE || event.kind == input::Kind.PRESS) keyboard=false;
    if (keyboard != store.keyboard) { store.keyboard=keyboard; state.owner.app.dirty=true; }
    switch (event.kind)
    {
        case input::Kind.MOVE: case input::Kind.PRESS: case input::Kind.RELEASE:
        case input::Kind.WHEEL: case input::Kind.WHEEL_HORIZONTAL:
            state.pointer.x=event.x; state.pointer.y=event.y;
            refresh_mouse_test(state);
        default:
    }
}
// Pinned: an active capture ends after the MouseUp that follows it.
fn void finish_hit_event(State* state, input::Event event) @private
{
    if (!state.hitboxes) return;
    if (event.kind == input::Kind.RELEASE) state.hitboxes.captured={};
    // Leave clears the hit test even when a listener stopped propagation and
    // the default pointer_leave did not run.
    // It also requests the redraw pointer_leave would have requested.
    if (event.kind == input::Kind.LEAVE && state.pointer.x != -float::max)
    {
        state.pointer.x=-float::max; state.pointer.y=-float::max;
        refresh_mouse_test(state);
        (void)state.owner.app.invalidate();
    }
    retry_hover_delivery(state);
}

fn bool? Tree.is_hovered(&self, HitboxId id)
{
    State* state=validate_tree(self)!;
    if (id.present() && id.tree != self.identity) return NO_HITBOX~;
    return hitbox_hovered(state,id);
}
// Pinned Hitbox::is_hovered_at: the committed frame at `x,y`, ignoring
// capture and input modality.
fn bool? Tree.is_hovered_at(&self, HitboxId id, float x, float y)
{
    State* state=validate_tree(self)!;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_ELEMENT~;
    if (id.present() && id.tree != self.identity) return NO_HITBOX~;
    HitboxStore* store=state.hitboxes;
    if (!store) return false;
    HitTestRecord* test=&store.query_test;
    hit_test(store.current[:store.current_count],x,y,test);
    return test_hovers(test,id);
}
fn bool? Tree.should_handle_scroll(&self, HitboxId id)
{
    State* state=validate_tree(self)!;
    if (id.present() && id.tree != self.identity) return NO_HITBOX~;
    return hitbox_scroll_target(state,id);
}
fn Hitbox? committed_hitbox(State* state, ElementId element) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store || !element.slot) return NO_HITBOX~;
    // The element's own hitbox is the first entry of its node in seq order.
    foreach (entry : store.current[:store.current_count])
    {
        if (!entry.sub && entry.element.equals(element)) return entry.box;
    }
    return NO_HITBOX~;
}
fn Hitbox? Tree.element_hitbox(&self, ElementId element)
{
    State* state=validate_tree(self)!;
    (void)resolve(self,element)!;
    return committed_hitbox(state,element);
}
fn bool? Tree.element_hovered(&self, ElementId element)
{
    State* state=validate_tree(self)!;
    (void)resolve(self,element)!;
    Hitbox? box=committed_hitbox(state,element);
    if (catch box) return false;
    return hitbox_hovered(state,box.id);
}
// Pinned Window::capture_pointer: the captured hitbox stays hovered until
// release or the next mouse up.
fn void? Tree.capture_pointer(&self, HitboxId id)
{
    State* state=validate_tree(self)!;
    if (!id.present() || id.tree != self.identity) return NO_HITBOX~;
    ensure_hitboxes(state)!.captured=id;
    self.app.dirty=true;
}
fn void? Tree.release_pointer(&self)
{
    State* state=validate_tree(self)!;
    if (state.hitboxes) state.hitboxes.captured={};
}
fn HitboxId? Tree.captured_hitbox(&self)
{
    State* state=validate_tree(self)!;
    if (!state.hitboxes || !state.hitboxes.captured.present()) return NO_HITBOX~;
    return state.hitboxes.captured;
}
fn bool? Tree.last_input_was_keyboard(&self)
{
    State* state=validate_tree(self)!;
    return state.hitboxes && state.hitboxes.keyboard;
}
fn Hitbox? Frame.hitbox(self, Node node)
{
    State* state=validate_frame(self)!;
    if (state.phase < Phase.PREPAINT) return WRONG_PHASE~;
    NodeData* data=validate_node(self,node)!;
    if (!data.hitbox.present() || !state.hitboxes) return NO_HITBOX~;
    foreach (entry : state.hitboxes.draft[:state.hitboxes.draft_count]) if (entry.box.id.equals(data.hitbox)) return entry.box;
    return NO_HITBOX~;
}
fn bool? Frame.is_hovered(self, Node node)
{
    State* state=validate_frame(self)!;
    if (state.phase < Phase.PREPAINT) return WRONG_PHASE~;
    NodeData* data=validate_node(self,node)!;
    if (!state.hitboxes) return false;
    return hovered_in(state.hitboxes,frame_test(state.hitboxes),data.hitbox);
}
// Pinned Window::insert_hitbox during prepaint, masked by the node clip.
fn Hitbox? CustomContext.insert_hitbox(self, ui::Rect bounds, HitboxBehavior behavior=HitboxBehavior.NORMAL)
{
    NodeData* node=custom_scope(self)!;
    if (self.step != CustomStep.PREPAINT) return WRONG_PHASE~;
    return push_hitbox(self.frame.tree.state,self.index,bounds,node.clip_bounds,behavior,true);
}
fn bool? CustomContext.is_hovered(self, HitboxId id)
{
    (void)custom_scope(self)!;
    if (self.step != CustomStep.PREPAINT && self.step != CustomStep.PAINT) return WRONG_PHASE~;
    HitboxStore* store=self.frame.tree.state.hitboxes;
    return store && hovered_in(store,frame_test(store),id);
}
fn bool? CustomContext.should_handle_scroll(self, HitboxId id)
{
    (void)custom_scope(self)!;
    if (self.step != CustomStep.PREPAINT && self.step != CustomStep.PAINT) return WRONG_PHASE~;
    HitboxStore* store=self.frame.tree.state.hitboxes;
    return store && test_contains(frame_test(store),id);
}
