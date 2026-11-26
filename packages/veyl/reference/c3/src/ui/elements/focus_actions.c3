// FocusHandle::dispatch_action, pinned window.rs:637 (Zed, Apache-2.0).
// Immediate traversal uses the last committed binding, independently of active
// focus, tab eligibility and traps. This does not defer Window.dispatch_action.
module ui::elements;
import gpui @public,ui;
fn ElementId? focus_action_origin(gpui::FocusHandle owner,Tree* tree,ui::Action action) @private
{
    State* state=owned_focus_tree(owner,tree)!;
    if(!action)return INVALID_ACTION~;
    return focus_binding(state,owner.downgrade()!);
}
macro bool? gpui::FocusHandle.@dispatch_action(self,Tree* tree,ui::Action action; @body(ActionEntry entry,ActionRoute* propagation))
{
    gpui::FocusHandle owner=self;
    ElementId origin=focus_action_origin(owner,tree,action)!;
    if(!origin.slot)return false;
    uint guard=enter_listener_tree(tree)!;defer leave_listener_tree(guard);
    gpui::FocusHandle pin=owner.clone()!;defer pin.dispose();
    ActionRoute route=tree.action_route(action,origin)!;
    while(true)
    {
        ActionStep step=tree.next_action(&route)!;if(!step.present)break;
        @body(step.entry,&route);
    }
    return true;
}
