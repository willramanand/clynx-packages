// Original transactional C3 tracking over pinned GPUI focus identity concepts.
module ui::elements;
import gpui @public;
excuse { FOCUS_ALREADY_TRACKED, FOCUS_NOT_TRACKED, NOT_FOCUSED }
struct TrackedFocus @private { gpui::FocusHandle owner; ElementId id; }
fn Element Element.track_focus(self,gpui::FocusHandle handle)
{ self.focus_tracker=handle; self.has_focus_tracker=true; self.accepts_focus=true; return self; }
fn void? validate_focus_tracker(Tree* tree,gpui::FocusHandle owner) @private
{
    (void)owner.info()!;
    if (owner.app!=tree.app || owner.app_identity!=tree.app_identity) return gpui::WRONG_APP~;
}
fn gpui::FocusHandle? capture_focus(Tree* tree,gpui::FocusHandle owner) @private
{
    validate_focus_tracker(tree,owner)!;
    if (tree.state.measurement) return {};
    gpui::FocusId id=owner.id()!;
    foreach (&node : tree.state.nodes[:tree.state.node_count])
    { if (node.focus_tracker.app && node.focus_tracker.id()!.equals(id)) return FOCUS_ALREADY_TRACKED~; }
    return owner.clone();
}
fn gpui::WeakFocusHandle tracked_focus(State* state,ElementId id) @private
{
    foreach (entry : state.tracked_focus[:state.tracked_focus_count]) if (entry.id.equals(id)) return entry.owner.downgrade()!!;
    return {};
}
fn ElementId focus_binding(State* state,gpui::WeakFocusHandle weak) @private
{
    foreach (entry : state.tracked_focus[:state.tracked_focus_count]) if (gpui::same_focus_weak(entry.owner.downgrade()!!,weak)) return entry.id;
    return {};
}
fn void select_element_focus(State* state,ElementId id) @private
{ state.focused=id; state.logical_focus=tracked_focus(state,id); }
fn void sync_owned_focus(State* state) @private
{
    if (!state.logical_focus.app) return;
    ElementId target; bool retired=false;
    if (gpui::focus_weak_alive(state.logical_focus))
    {
        target=focus_binding(state,state.logical_focus);
        if (!focus_entry(state.focus_entries[:state.focus_count],target).id.slot) target={};
    }
    else { state.logical_focus={}; retired=true; }
    if (retired || !target.equals(state.focused))
    { state.focused=target; retire_chords(state); cancel_held(state); state.owner.app.invalidate()!!; }
}
fn void drop_focus_bindings(State* state) @private
{
    foreach (&entry : state.tracked_focus[:state.tracked_focus_count]) { entry.owner.dispose(); *entry={}; }
    state.tracked_focus_count=0;
}
fn void publish_focus_bindings(State* state) @private
{
    // Double buffer: the prior bindings retire after the new ones take ownership.
    @stable_swap(state.tracked_focus,state.retired_focus);
    TrackedFocus[] prior=state.retired_focus; uint count=state.tracked_focus_count;
    state.tracked_focus_count=0;
    foreach (&node : state.nodes[:state.node_count])
    {
        if (!node.focus_tracker.app) continue;
        state.tracked_focus[state.tracked_focus_count++]={node.focus_tracker.take(),node.id};
    }
    foreach (&entry : prior[:count]) { entry.owner.dispose(); *entry={}; }
    sync_owned_focus(state);
}
fn ElementId candidate_focus_target(State* state) @private
{
    if (!state.logical_focus.app) return state.focused;
    foreach (&node : state.nodes[:state.node_count])
    {
        if (node.focus_tracker.app && gpui::same_focus_weak(node.focus_tracker.downgrade()!!,state.logical_focus)) return node.id;
    }
    return {};
}
