module ui::elements;
import gpui @public;
fn State*? owned_focus_tree(gpui::FocusHandle owner,Tree* tree) @private
{
    (void)owner.info()!; State* state=focus_mutation(tree)!;
    if (owner.app!=tree.app || owner.app_identity!=tree.app_identity) return gpui::WRONG_APP~;
    return state;
}
fn void? gpui::FocusHandle.focus(self,Tree* tree)
{
    State* state=owned_focus_tree(self,tree)!;
    if(state.focus_disabled)return;
    gpui::WeakFocusHandle weak=self.downgrade()!; ElementId binding=focus_binding(state,weak);
    ElementId target=focus_entry(state.focus_entries[:state.focus_count],binding).id;
    if (state.focus_trap_count && !focus_allowed(state,target)) return FOCUS_TRAPPED~;
    if (gpui::same_focus_weak(state.logical_focus,weak) && target.equals(state.focused)) return;
    tree.app.invalidate()!; retire_chords(state); cancel_held(state);
    state.logical_focus=weak; state.focused=target;
}
fn bool? gpui::FocusHandle.is_focused(self,Tree* tree)
{ State* state=owned_focus_tree(self,tree)!; return gpui::same_focus_weak(state.logical_focus,self.downgrade()!); }
fn ElementFocusHandle? gpui::FocusHandle.element(self,Tree* tree)
{
    State* state=owned_focus_tree(self,tree)!; ElementId id=focus_binding(state,self.downgrade()!);
    if (!id.slot) return FOCUS_NOT_TRACKED~;
    return tree.focus_handle(id);
}
fn bool? gpui::FocusHandle.contains(self,gpui::FocusHandle other,Tree* tree)
{
    (void)owned_focus_tree(self,tree)!; (void)owned_focus_tree(other,tree)!;
    State* state=tree.state; ElementId a=focus_binding(state,self.downgrade()!); ElementId b=focus_binding(state,other.downgrade()!);
    return a.slot && b.slot && focus_inside(state,a,b);
}
fn bool? gpui::FocusHandle.contains_focused(self,Tree* tree)
{
    State* state=owned_focus_tree(self,tree)!;
    return focus_inside(state,focus_binding(state,self.downgrade()!),state.focused);
}
fn bool? gpui::FocusHandle.within_focused(self,Tree* tree)
{
    State* state=owned_focus_tree(self,tree)!;
    return focus_inside(state,state.focused,focus_binding(state,self.downgrade()!));
}
fn gpui::FocusHandle? Tree.focused_handle_clone(&self)
{
    State* state=focus_mutation(self)!;
    if (!state.logical_focus.app) return NOT_FOCUSED~;
    return state.logical_focus.upgrade();
}
