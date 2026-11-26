// Original bounded C3 focus-scope/trap implementation. Selected focus ancestry
// and restoration concepts follow pinned GPUI window.rs (Zed, Apache-2.0).
module ui::elements;
import gpui @public;
excuse { NOT_FOCUS_SCOPE, FOCUS_TRAPPED, STALE_FOCUS_TRAP, NOT_FOCUS_DESCENDANT }
struct FocusTrap { ulong tree,generation; uint depth; }
struct FocusTrapEntry @private { FocusTrap token; ElementId scope,saved; gpui::WeakFocusHandle saved_owner; }
fn Element Element.focus_scope(self,bool enabled=true) { self.has_focus_scope=enabled; return self; }
fn State*? focus_mutation(Tree* tree) @private
{
    State* state=validate_tree(tree)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    return state;
}
fn bool live_focus_scope(State* state,ElementId id) @private
{
    foreach (scope : state.focus_scopes[:state.focus_scope_count]) if (scope.equals(id)) return true;
    return false;
}
fn bool focus_inside(State* state,ElementId scope,ElementId target) @private
{
    if (!scope.slot || !target.slot || scope.tree!=target.tree || scope.slot>state.slot_capacity || target.slot>state.slot_capacity) return false;
    Slot* a=&state.slots[scope.slot-1]; Slot* b=&state.slots[target.slot-1];
    return a.alive && b.alive && a.generation==scope.generation && b.generation==target.generation &&
        ancestor(&state.slot_paths[scope.slot-1],&state.slot_paths[target.slot-1]);
}
fn bool focus_allowed(State* state,ElementId target) @private
{
    return !state.focus_trap_count || focus_inside(state,state.focus_traps[state.focus_trap_count-1].scope,target);
}
fn bool focus_eligible(State* state,ElementId target) @private
{ return target.slot && focus_entry(state.focus_entries[:state.focus_count],target).id.slot && focus_allowed(state,target); }
fn ElementId first_scope_focus(State* state) @private
{
    foreach (entry : state.focus_entries[:state.focus_count]) if (focus_allowed(state,entry.id)) return entry.id;
    return {};
}
fn void focus_boundary(State* state,ElementId target) @private
{
    if(state.focus_disabled)return;
    listener_focus_boundary(state);
    retire_chords(state); cancel_held(state); select_element_focus(state,target);
}
fn FocusTrap? Tree.push_focus_trap(&self,ElementId scope)
{
    State* state=focus_mutation(self)!; Path* path=resolve_path(self,scope)!;
    if (!live_focus_scope(state,scope)) return NOT_FOCUS_SCOPE~;
    if (state.focus_trap_count && !path_ancestor(&state.slot_paths[state.focus_traps[state.focus_trap_count-1].scope.slot-1],path)) return NOT_FOCUS_DESCENDANT~;
    if (state.focus_trap_count==DEPTH) return CAPACITY~;
    if (state.focus_trap_serial==ulong::max) return GENERATION_EXHAUSTED~;
    self.app.invalidate()!;
    FocusTrap token={self.identity,++state.focus_trap_serial,state.focus_trap_count+1};
    state.focus_traps[state.focus_trap_count++]={token,scope,state.focused,state.logical_focus};
    ElementId target=focus_eligible(state,state.focused) ? state.focused : first_scope_focus(state);
    focus_boundary(state,target); return token;
}
fn void? Tree.pop_focus_trap(&self,FocusTrap token)
{
    State* state=focus_mutation(self)!;
    if (!state.focus_trap_count || token.tree!=self.identity || token.depth!=state.focus_trap_count ||
        token.generation!=state.focus_traps[state.focus_trap_count-1].token.generation) return STALE_FOCUS_TRAP~;
    self.app.invalidate()!;
    FocusTrapEntry prior=state.focus_traps[--state.focus_trap_count];
    state.focus_traps[state.focus_trap_count]={};
    restore_focus_target(state,prior.saved,prior.saved_owner);
}
fn void restore_focus_target(State* state,ElementId saved,gpui::WeakFocusHandle owner) @private
{
    if(state.focus_disabled)return;
    if (gpui::focus_weak_alive(owner))
    {
        ElementId binding=focus_binding(state,owner);
        if (focus_eligible(state,binding) || (!state.focus_trap_count && !binding.slot))
        { focus_boundary(state,binding); state.logical_focus=owner; return; }
    }
    // An owned saved identity must not fall back to an ElementId now tracking
    // a different owner, even if that keyed element retained its generation.
    ElementId legacy=owner.app ? (ElementId){} : saved;
    ElementId target=focus_eligible(state,legacy) ? legacy : (state.focus_trap_count ? first_scope_focus(state) : (ElementId){});
    focus_boundary(state,target);
}
// Run only after candidate slots/scopes/focus entries publish at commit. Abort
// never visits this path and cannot alter the committed trap stack or focus.
fn void commit_focus_scopes(State* state) @private
{
    if(state.focus_disabled)return;
    bool boundary=false; ElementId saved=state.focused; gpui::WeakFocusHandle owner=state.logical_focus;
    for (uint i=0;i<state.focus_trap_count;i++)
    {
        if (live_focus_scope(state,state.focus_traps[i].scope)) continue;
        saved=state.focus_traps[i].saved;
        owner=state.focus_traps[i].saved_owner;
        for (uint j=i;j<state.focus_trap_count;j++) state.focus_traps[j]={};
        state.focus_trap_count=i; boundary=true; break;
    }
    if (boundary) { restore_focus_target(state,saved,owner); state.owner.app.invalidate()!!; return; }
    ElementId target=state.focused;
    if (boundary || !focus_eligible(state,target))
    {
        target=focus_eligible(state,saved) ? saved : (state.focus_trap_count ? first_scope_focus(state) : (ElementId){});
    }
    if (boundary || !target.equals(state.focused) || (state.focus_trap_count && state.logical_focus.app && !focus_allowed(state,state.focused)))
    {
        focus_boundary(state,target); state.owner.app.invalidate()!!;
    }
}
