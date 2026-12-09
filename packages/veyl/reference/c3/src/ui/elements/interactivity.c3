// Behavioral adaptation of GPUI Interactivity hover listeners and tooltips:
// on_hover, tooltip, hoverable_tooltip, register_tooltip_mouse_handlers,
// show_tooltip, handle_tooltip_check_visible_and_update and prepaint_tooltip.
// Reference: Zed Industries, Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591,
// crates/gpui/src/elements/div.rs and crates/gpui/src/window.rs.
// State lives in keyed element state; timers are App deferred timers.
module ui::elements;
import ui, input, std::math, gpui @public, gpui::deferred_app, ui::anchored, ui::drag @public;
import input::listeners @public;
alias listeners=module input::listeners;
// Builds the tooltip body under `tooltip`, an anchored column container that
// paints above all other content. Runs during Frame.prepaint (pinned
// prepaint_tooltip). `context` is borrowed from the element description and
// must stay valid until that frame's prepaint returns; a cached view whose
// subtree holds a tooltip context is never snapshotted, so it renders afresh.
// Deviation from pinned (window.rs prepaint_tooltip lays the tooltip AnyView out
// with layout_as_root, so lists work there and it cannot reach the outer tree):
// here the body joins the outer frame mid-prepaint, so the builder is confined.
// Faults TOOLTIP_UNSUPPORTED while building:
// - Frame.add (so anchored, with_animation(s), custom/compose adds) outside the
//   tooltip subtree; set_anchor, named_context, defer_draw, mount_drag_preview,
//   variable_row_ready, uniform_decoration and element state (@use_state,
//   @with_element_state, sample_animation...) on a node outside it.
// - Frame.layout/finish; uniform/measured/variable lists, CachedView.mount and
//   container queries (the only post-layout custom): list re-entry, cache-root
//   resolution and query materialization already ran.
// Already refused by phase (WRONG_PHASE in BUILD): prepaint, paint, commit,
// @uniform_rows/@variable_rows/@measure_*/@measured_*, @decorate_uniform.
// Read-only and safe: root, id, bounds, hitbox, is_hovered, text_system,
// @with_state_id. Tree mutators (focus, traps, scroll, pointer/key input,
// chords, semantics title, new frames) return FRAME_BUSY during any frame;
// capture/release_pointer touch window input state only, as from any build
// body. A tooltip build, prepaint, paint or commit failure resets that
// tooltip to hidden.
alias TooltipBuilder = fn void?(Frame frame, Node tooltip, void* context);
const uint DEFAULT_TOOLTIP_DELAY_MS = 500;
const uint HOVERABLE_TOOLTIP_HIDE_DELAY_MS = 500;
const uint TOOLTIP_DELAY_LIMIT_MS = 60000;
// Reserved child key of the root container for the tooltip overlay; Frame.add
// refuses it under the root outside tooltip construction.
const Key TOOLTIP_KEY = (Key)0xFFFF_FFFF_FFFF_FF01;
const uint TOOLTIP_PRIORITY = uint::max;
const ulong INTERACTION_STATE_KEY = 0x6870_7472_6163_74;
enum TooltipPhase : uint { NONE, WAITING_FOR_SHOW, VISIBLE, WAITING_FOR_HIDE }
// Keyed element state (pinned InteractiveElementState hover_listener_state +
// active_tooltip). Dropping it cancels a pending tooltip timer.
struct InteractionState
{
    bool was_hovered, hoverable;
    TooltipPhase tooltip;
    float anchor_x, anchor_y;
    gpui::Deferred timer;
}
fn void InteractionState.dispose(&self) { (void)self.timer.cancel(); *self={}; }
struct InteractionNode @private
{
    ElementId id; ElementStateRef state; HitboxId hitbox; ui::Rect bounds;
    uint node, delay; bool hover, tooltip, hoverable;
}
struct TooltipTimer { ElementStateRef state; TooltipPhase expected; }
struct HoverDelivery { Tree* tree; ulong identity; }

fn Element Element.hitbox_behavior(self, HitboxBehavior behavior) { self.hitbox_mode=behavior; return self; }
// Pinned InteractiveElement::occlude / block_mouse_except_scroll.
fn Element Element.occlude(self) => self.hitbox_behavior(HitboxBehavior.BLOCK_MOUSE);
fn Element Element.block_mouse_except_scroll(self) => self.hitbox_behavior(HitboxBehavior.BLOCK_MOUSE_EXCEPT_SCROLL);
fn Element Element.tooltip(self, TooltipBuilder builder, void* context=null)
{ self.tooltip_builder=builder; self.tooltip_context=context; self.tooltip_hoverable=false; return self; }
// The pointer may move onto the tooltip without hiding it.
fn Element Element.hoverable_tooltip(self, TooltipBuilder builder, void* context=null)
{ self.tooltip_builder=builder; self.tooltip_context=context; self.tooltip_hoverable=true; return self; }
// 0 keeps the 500 ms default; at most TOOLTIP_DELAY_LIMIT_MS.
fn Element Element.tooltip_delay(self, uint milliseconds) { self.tooltip_delay_ms=milliseconds; return self; }
fn bool valid_interactivity(Element e) @private =>
    (uint)e.hitbox_mode <= 2 && e.tooltip_delay_ms <= TOOLTIP_DELAY_LIMIT_MS &&
    (e.tooltip_builder || (!e.tooltip_hoverable && !e.tooltip_context && !e.tooltip_delay_ms));

fn InteractionState* interaction_state(ElementStateRef handle) @private
{
    if (!handle.slot) return null;
    StateEntry*? entry=resolve_element_state(handle,InteractionState::typeid);
    if (catch entry) return null;
    return (InteractionState*)entry.value;
}
// Owners move into the draft listener bank at node admission.
fn bool node_has_listener(State* state, uint index, listeners::Kind kind) @private
{
    if (!state.listeners) return false;
    listeners::Set* set=&state.listeners.draft.nodes[index].owners;
    foreach (listener : set.items[:set.count])
    {
        listeners::Spec? spec=listener.spec();
        if (try spec) if (spec.kind == kind) return true;
    }
    return false;
}
fn bool drag_active(State* state) @private
{
    ui::drag::Registry*? registry=ui::drag::from_app(state.owner.app);
    if (catch registry) return false;
    return registry && registry.active;
}
fn bool listener_pending(State* state, ElementId id) @private
{
    if (!state.listeners) return false;
    foreach (&node : state.listeners.current.nodes[:state.listeners.current.used]) if (node.id.slot && node.id.equals(id)) return node.pending;
    return false;
}
// Runs once per frame in Frame.prepaint, after cached views and container
// queries have materialized their nodes: attach keyed interaction state to
// every node, then build the visible tooltip (pinned prepaint_tooltip) as a
// deferred anchored overlay. Layout re-entry (uniform/variable lists) happens
// before this point, so the overlay is added exactly once per frame.
fn void? prepare_interactions(Frame frame) @private
{
    State* state=frame.tree.state;
    if (state.measurement) return;
    HitboxStore* store=ensure_hitboxes(state)!;
    store.tooltip_node=0; store.tooltip_owner=0;
    for (uint i=0;i<state.node_count;i++)
    {
        state.nodes[i].interaction={};
        if (!state.nodes[i].style.tooltip_builder && !node_has_listener(state,i,listeners::Kind.HOVER)) continue;
        ElementState{InteractionState} handle=frame.@use_keyed_state((Node){frame,i},state_id(INTERACTION_STATE_KEY),InteractionState,(InteractionState){})!;
        state.nodes[i].interaction=handle.ref;
    }
    if (!state.nodes[0].style.is_container) return;
    uint count=state.node_count;
    for (uint i=count;i>0;i--)
    {
        NodeData* owner=&state.nodes[i-1];
        if (!owner.style.tooltip_builder || !node_displayed(state,i-1)) continue;
        InteractionState* active=interaction_state(owner.interaction);
        if (!active || (active.tooltip != TooltipPhase.VISIBLE && active.tooltip != TooltipPhase.WAITING_FOR_HIDE)) continue;
        if (catch err=build_tooltip(frame,state,store,i-1,active)) { clear_tooltip(active); return err~; }
        return;
    }
}
// Adds and lays out the overlay subtree like a cache-miss render: temporary
// BUILD admission, node content, natural size, then the anchored placement in
// prepare_regions positions it at mouse + (1,1).
fn void? build_tooltip(Frame frame, State* state, HitboxStore* store, uint owner_index, InteractionState* active) @private
{
    Phase prior=state.phase; state.phase=Phase.BUILD; store.building_tooltip=true;
    defer { state.phase=prior; store.building_tooltip=false; }
    uint start=state.node_count;
    anchored::Options options=anchored::anchored().at({active.anchor_x,active.anchor_y});
    options.offset={1,1};
    Element body=box(TOOLTIP_KEY,0).height(content()).column(6,4).bg(ui::rgb(0x2b2b2b)).border(1,ui::rgb(0x5a5a5a)).rounded(4);
    Node tooltip=frame.anchored({frame,0},body,options)!;
    frame.defer_draw(tooltip,{.priority=TOOLTIP_PRIORITY})!;
    store.tooltip_node=tooltip.index+1; store.tooltip_owner=owner_index+1;
    NodeData* owner=&state.nodes[owner_index];
    TooltipBuilder builder=owner.style.tooltip_builder;
    builder(frame,tooltip,owner.style.tooltip_context)!;
    prepare_customs(state)!;
    for (uint index=start;index<state.node_count;index++) prepare_node_content(state,index)!;
    solve_frame_subtree(state,tooltip.index,true)!;
    NodeData* node=&state.nodes[tooltip.index];
    solve_frame_subtree(state,tooltip.index,false,true,{0,0,node.intrinsic_width,node.intrinsic_height})!;
    finish_frame_subtree(state,tooltip.index)!;
}
fn void? schedule_tooltip(State* state, ElementStateRef handle, InteractionState* active, TooltipPhase phase, uint delay) @private
{
    (void)active.timer.cancel();
    active.timer=deferred_app::after{TooltipTimer}(state.owner.app,delay,{handle,phase},&tooltip_timer_fired)!;
    active.tooltip=phase;
}
fn void clear_tooltip(InteractionState* active) @private
{
    (void)active.timer.cancel(); active.tooltip=TooltipPhase.NONE;
}
// Admission guard for builders that need layout re-entry or cache resolution.
fn void? refuse_in_tooltip(State* state) @private
{
    if (state.hitboxes && state.hitboxes.building_tooltip) return TOOLTIP_UNSUPPORTED~;
}
// While a tooltip builder runs, node-targeting Frame APIs may only touch the
// tooltip container or its descendants (pinned: the tooltip is its own root).
fn void? confine_tooltip(State* state, uint index) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store || !store.building_tooltip || !store.tooltip_node) return;
    NodeData* tooltip=&state.nodes[store.tooltip_node-1];
    if (index == store.tooltip_node-1 || path_ancestor(&tooltip.path,&state.nodes[index].path)) return;
    return TOOLTIP_UNSUPPORTED~;
}
// Frame.prepaint, paint or commit failed after the tooltip was built: hide it
// so the failure cannot repeat on every later frame.
fn void reset_failed_tooltip(State* state) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store || !store.tooltip_owner) return;
    InteractionState* active=interaction_state(state.nodes[store.tooltip_owner-1].interaction);
    if (active) clear_tooltip(active);
}
fn void? tooltip_timer_fired(deferred_app::View{TooltipTimer} view, gpui::App* app) @private
{
    TooltipTimer timer=view.read()!;
    InteractionState* active=interaction_state(timer.state);
    if (!active || active.tooltip != timer.expected) return;
    active.timer={};
    State* state=timer.state.tree.state;
    if (timer.expected == TooltipPhase.WAITING_FOR_SHOW)
    {
        // Pinned show_tooltip anchors at the mouse position when the delay ends.
        if (!math::is_finite(state.pointer.x) || state.pointer.x <= -1e30f) { active.tooltip=TooltipPhase.NONE; return; }
        active.tooltip=TooltipPhase.VISIBLE; active.anchor_x=state.pointer.x; active.anchor_y=state.pointer.y;
    }
    else { active.tooltip=TooltipPhase.NONE; }
    app.dirty=true; // Pinned window.refresh(): redraw without busting view caches.
}
// Pinned handle_tooltip_check_visible_and_update during prepaint, then the
// interaction list that event dispatch reads after commit.
fn void? finish_interactions(State* state) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store) return;
    if (store.tooltip_node)
    {
        uint owner_index=store.tooltip_owner-1;
        NodeData* owner=&state.nodes[owner_index]; NodeData* tooltip=&state.nodes[store.tooltip_node-1];
        InteractionState* active=interaction_state(owner.interaction);
        bool visible=false;
        if (active)
        {
            float x=state.pointer.x; float y=state.pointer.y;
            bool hovered=(!store.keyboard && !listener_pending(state,owner.id) && owner.bounds.contains(x,y)) ||
                (active.hoverable && tooltip.bounds.contains(x,y));
            if (active.tooltip == TooltipPhase.VISIBLE && !hovered)
            {
                if (active.hoverable) { schedule_tooltip(state,owner.interaction,active,TooltipPhase.WAITING_FOR_HIDE,HOVERABLE_TOOLTIP_HIDE_DELAY_MS)!; }
                else { clear_tooltip(active); }
            }
            else if (active.tooltip == TooltipPhase.WAITING_FOR_HIDE && hovered)
            {
                (void)active.timer.cancel(); active.tooltip=TooltipPhase.VISIBLE;
            }
            visible=active.tooltip == TooltipPhase.VISIBLE || active.tooltip == TooltipPhase.WAITING_FOR_HIDE;
        }
        if (visible)
        {
            store.draft_tooltip_present=true; store.draft_tooltip_bounds=tooltip.bounds; store.draft_tooltip_source=owner.id;
        }
        else
        {
            tooltip.style.paint_visibility=Visibility.HIDDEN; state.has_hidden=true;
            drop_subtree_hitboxes(state,store.tooltip_node-1);
        }
    }
    @stable_ensure(store.draft_interactions,state.node_count,state.limits.nodes)!;
    foreach (index,&node : state.nodes[:state.node_count])
    {
        if (!node.interaction.slot || !node.hitbox.present()) continue;
        uint delay=node.style.tooltip_delay_ms ? node.style.tooltip_delay_ms : DEFAULT_TOOLTIP_DELAY_MS;
        InteractionState* active=interaction_state(node.interaction);
        if (active) active.hoverable=node.style.tooltip_hoverable;
        store.draft_interactions[store.draft_interaction_count++]={node.id,node.interaction,node.hitbox,node.bounds,(uint)index,delay,
            node_has_listener(state,(uint)index,listeners::Kind.HOVER),(bool)node.style.tooltip_builder,node.style.tooltip_hoverable};
    }
}
fn void commit_interactions(State* state, HitboxStore* store) @private
{
    @stable_swap(store.interactions,store.draft_interactions); store.interaction_count=store.draft_interaction_count;
    store.tooltip_present=store.draft_tooltip_present; store.tooltip_bounds=store.draft_tooltip_bounds;
    store.tooltip_source=store.draft_tooltip_source;
    schedule_hover_delivery(state,store);
}
fn void retry_hover_delivery(State* state) @private
{
    HitboxStore* store=state.hitboxes;
    if (store && store.hover_retry) schedule_hover_delivery(state,store);
}
fn void schedule_hover_delivery(State* state, HitboxStore* store) @private
{
    // Pinned paint: a hover change caused by layout under a still pointer is
    // delivered through window.defer after the frame.
    if (store.hover_delivery.app) return;
    foreach (node : store.interactions[:store.interaction_count])
    {
        if (!node.hover) continue;
        InteractionState* active=interaction_state(node.state);
        if (!active || listener_pending(state,node.id)) continue;
        bool hovered=!drag_active(state) && hitbox_hovered(state,node.hitbox);
        if (hovered == active.was_hovered) continue;
        gpui::Deferred? token=deferred_app::schedule{HoverDelivery}(state.owner.app,{state.owner,state.owner.identity},&deliver_hover);
        if (try token) { store.hover_delivery=token; store.hover_retry=false; }
        return;
    }
}
fn InteractionNode* find_interaction(State* state, ElementId id) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store) return null;
    foreach (&node : store.interactions[:store.interaction_count]) if (node.id.equals(id)) return node;
    return null;
}
fn bool tooltip_hovered(State* state, ElementId source) @private
{
    HitboxStore* store=state.hitboxes;
    return store.tooltip_present && store.tooltip_source.equals(source) && store.tooltip_bounds.contains(state.pointer.x,state.pointer.y);
}
// Pinned update_hover: invoke the element's hover listeners on a change only.
fn void? hover_step(State* state, ListenerNode* node, bool hovered, input::Event event, listeners::Routing* route) @private
{
    if (!node.hover) return;
    InteractionNode* interaction=find_interaction(state,node.id);
    if (!interaction) return;
    InteractionState* active=interaction_state(interaction.state);
    if (!active || active.was_hovered == hovered) return;
    active.was_hovered=hovered;
    foreach (listener : node.owners.items[:node.owners.count])
    {
        if (listener.spec()!.kind != listeners::Kind.HOVER) continue;
        listeners::Event value=listener_event(node,event,listeners::Kind.HOVER,listeners::Phase.BUBBLE);
        value.hovered=hovered;
        (void)listeners::invoke(listener,route,value)!;
    }
}
fn bool hover_target(State* state, ListenerNode* node) @private =>
    !node.pending && !drag_active(state) && hitbox_hovered(state,node.hitbox);
fn void? deliver_hover(deferred_app::View{HoverDelivery} view, gpui::App* app) @private
{
    HoverDelivery delivery=view.read()!;
    Tree* tree=delivery.tree;
    if (!tree || tree.identity != delivery.identity || !tree.state) return;
    State* state=validate_tree(tree)!;
    if (!state.hitboxes) return;
    state.hitboxes.hover_delivery={};
    if (!state.listeners) return;
    // A frame or dispatch in progress: retry once it ends (frame commit
    // re-checks; dispatch calls retry_hover_delivery).
    if (state.active || listener_tree_busy(tree)) { state.hitboxes.hover_retry=true; return; }
    state.hitboxes.hover_retry=false;
    uint guard=enter_listener_tree(tree)!; defer leave_listener_tree(guard);
    ListenerBank* bank=state.listeners.current;
    listeners::Routing route={.propagate=true};
    input::Event event={.kind=input::Kind.MOVE,.x=state.pointer.x,.y=state.pointer.y};
    for (uint ordinal=0;ordinal<bank.count;ordinal++)
    {
        ListenerNode* node=&bank.nodes[bank.order[bank.count-ordinal-1]];
        if (!node.enabled) continue;
        hover_step(state,node,hover_target(state,node),event,&route)!;
    }
}
// Pinned register_tooltip_mouse_handlers, applied in capture then bubble order.
// Tooltip handlers do not observe stop_propagation here (documented deviation).
fn void? dispatch_tooltips(State* state, input::Event event) @private
{
    HitboxStore* store=state.hitboxes;
    if (!store) return;
    bool move=event.kind == input::Kind.MOVE;
    bool clears=event.kind == input::Kind.PRESS || event.kind == input::Kind.WHEEL || event.kind == input::Kind.WHEEL_HORIZONTAL;
    if (!move && !clears) return;
    bool notify=false;
    for (uint phase=0;phase<2;phase++)
    {
        for (uint ordinal=0;ordinal<store.interaction_count;ordinal++)
        {
            uint at=phase == 0 ? ordinal : store.interaction_count-ordinal-1;
            InteractionNode* node=&store.interactions[at];
            if (!node.tooltip) continue;
            InteractionState* active=interaction_state(node.state);
            if (!active) continue;
            bool over_tooltip=node.hoverable && tooltip_hovered(state,node.id);
            if (clears)
            {
                if (phase == 0 && !over_tooltip && active.tooltip == TooltipPhase.VISIBLE && !active.hoverable) { clear_tooltip(active); notify=true; }
                continue;
            }
            bool hovered=!listener_pending(state,node.id) && hitbox_hovered(state,node.hitbox);
            switch (active.tooltip)
            {
                case TooltipPhase.NONE:
                    if (hovered && phase == 1) schedule_tooltip(state,node.state,active,TooltipPhase.WAITING_FOR_SHOW,node.delay)!;
                case TooltipPhase.WAITING_FOR_SHOW:
                    if (!hovered) clear_tooltip(active);
                case TooltipPhase.VISIBLE:
                    if (phase == 0 && !hovered && (!node.hoverable || !over_tooltip)) notify=true;
                case TooltipPhase.WAITING_FOR_HIDE:
                    if (phase == 0 && (hovered || over_tooltip)) notify=true;
            }
        }
    }
    if (notify) state.owner.app.dirty=true;
}
