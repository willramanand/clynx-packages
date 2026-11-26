// Focus belongs to the painted/registered candidate bank. Trap restoration
// during commit changes pending logical focus and requests a subsequent frame.
// gpui::FOCUS_PATH_LIMIT bounds tracked focusable ancestors; a deeper focus
// chain faults the commit before anything publishes (CAPACITY). Legacy ElementId-only leaves have no
// invented owned identity: subtree ancestors remain visible, exact leaf is empty.
module ui::elements;
import gpui @public;
fn void? stage_focus_snapshot(State* state) @private
{
    state.staged_focus_snapshot={.active=state.window_active};
    ElementId id=focus_entry(state.candidate_focus[:state.candidate_focus_count],candidate_focus_target(state)).id;
    if(!id.slot)return;
    gpui::FocusPath* path=&state.staged_focus_snapshot.path;path.focused=true;
    NodeData* target;
    foreach(&node:state.nodes[:state.node_count])if(node.id.equals(id)){target=node;break;}
    if(!target)return;
    // Paths include tracked focusable ancestors only, in root-to-leaf order.
    for(uint depth=0;depth<target.path.depth;depth++)foreach(&node:state.nodes[:state.node_count])
    {
        if(!node.focus_tracker.app || node.path.depth!=depth+1 || !ancestor(&node.path,&target.path))continue;
        if(!focus_entry(state.candidate_focus[:state.candidate_focus_count],node.id).id.slot)continue;
        if(path.count==gpui::FOCUS_PATH_LIMIT)return CAPACITY~;
        gpui::WeakFocusHandle weak=node.focus_tracker.downgrade()!!;
        path.ancestors[path.count++]=weak;if(node.id.equals(id))path.leaf=weak;
    }
}
fn void? Tree.blur(&self)
{
    State* state=focus_mutation(self)!;retire_chords(state);cancel_held(state);
    if(state.focus_disabled)return;
    if(state.focused.slot||state.logical_focus.app){focus_boundary(state,{});self.app.invalidate()!;}
}
fn void? Tree.disable_focus(&self)
{State* state=focus_mutation(self)!;self.blur()!;state.focus_disabled=true;self.app.invalidate()!;}
fn void? Tree.focus_next(&self){State* state=focus_mutation(self)!;if(!state.focus_disabled){tab_scope_focus(state,false);self.app.invalidate()!;}}
fn void? Tree.focus_prev(&self){State* state=focus_mutation(self)!;if(!state.focus_disabled){tab_scope_focus(state,true);self.app.invalidate()!;}}
