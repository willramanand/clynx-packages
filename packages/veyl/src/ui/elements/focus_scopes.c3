// Original bounded C3 focus-scope/trap implementation. Selected focus ancestry
// and restoration concepts follow pinned GPUI window.rs (Zed, Apache-2.0).
module ui::elements;
excuse { NOT_FOCUS_SCOPE, FOCUS_TRAPPED, STALE_FOCUS_TRAP, NOT_FOCUS_DESCENDANT }
struct FocusTrap { ulong tree,generation; uint depth; }
struct FocusTrapEntry @private { FocusTrap token; ElementId scope,saved; }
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
    if (!scope.slot || !target.slot || scope.tree!=target.tree || scope.slot>LIMIT || target.slot>LIMIT) return false;
    Slot a=state.slots[scope.slot-1]; Slot b=state.slots[target.slot-1];
    return a.alive && b.alive && a.generation==scope.generation && b.generation==target.generation && ancestor(a.path,b.path);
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
    retire_chords(state); cancel_held(state); state.focused=target;
}
fn FocusTrap? Tree.push_focus_trap(&self,ElementId scope)
{
    State* state=focus_mutation(self)!; Slot* slot=resolve(self,scope)!;
    if (!live_focus_scope(state,scope)) return NOT_FOCUS_SCOPE~;
    if (state.focus_trap_count && !path_ancestor(state.slots[state.focus_traps[state.focus_trap_count-1].scope.slot-1].path,slot.path)) return NOT_FOCUS_DESCENDANT~;
    if (state.focus_trap_count==DEPTH) return CAPACITY~;
    if (state.focus_trap_serial==ulong::max) return GENERATION_EXHAUSTED~;
    self.app.invalidate()!;
    FocusTrap token={self.identity,++state.focus_trap_serial,state.focus_trap_count+1};
    state.focus_traps[state.focus_trap_count++]={token,scope,state.focused};
    ElementId target=focus_eligible(state,state.focused) ? state.focused : first_scope_focus(state);
    focus_boundary(state,target); return token;
}
fn void? Tree.pop_focus_trap(&self,FocusTrap token)
{
    State* state=focus_mutation(self)!;
    if (!state.focus_trap_count || token.tree!=self.identity || token.depth!=state.focus_trap_count ||
        token.generation!=state.focus_traps[state.focus_trap_count-1].token.generation) return STALE_FOCUS_TRAP~;
    self.app.invalidate()!;
    ElementId saved=state.focus_traps[--state.focus_trap_count].saved;
    state.focus_traps[state.focus_trap_count]={};
    ElementId target=focus_eligible(state,saved) ? saved : (state.focus_trap_count ? first_scope_focus(state) : (ElementId){});
    focus_boundary(state,target);
}
fn void tab_scope_focus(State* state,bool reverse) @private
{
    ElementId[LIMIT] choices; uint count=0;
    foreach (entry : state.focus_entries[:state.focus_count]) if (focus_allowed(state,entry.id)) choices[count++]=entry.id;
    if (!count) { focus_boundary(state,{}); return; }
    uint target=reverse ? count-1 : 0;
    foreach (i,id : choices[:count])
    {
        if (!id.equals(state.focused)) continue;
        target=reverse ? ((uint)i+count-1)%count : ((uint)i+1)%count; break;
    }
    focus_boundary(state,choices[target]);
}
// Run only after candidate slots/scopes/focus entries publish at commit. Abort
// never visits this path and cannot alter the committed trap stack or focus.
fn void commit_focus_scopes(State* state) @private
{
    bool boundary=false; ElementId saved=state.focused;
    for (uint i=0;i<state.focus_trap_count;i++)
    {
        if (live_focus_scope(state,state.focus_traps[i].scope)) continue;
        saved=state.focus_traps[i].saved;
        for (uint j=i;j<state.focus_trap_count;j++) state.focus_traps[j]={};
        state.focus_trap_count=i; boundary=true; break;
    }
    ElementId target=state.focused;
    if (boundary || !focus_eligible(state,target))
    {
        target=focus_eligible(state,saved) ? saved : (state.focus_trap_count ? first_scope_focus(state) : (ElementId){});
    }
    if (boundary || !target.equals(state.focused))
    {
        focus_boundary(state,target); state.owner.app.invalidate()!!;
    }
}
