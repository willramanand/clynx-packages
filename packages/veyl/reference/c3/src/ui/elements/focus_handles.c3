// Selected GPUI window.rs focus containment concepts: Zed Industries,
// Apache-2.0. This original C3 facade is a non-owning keyed element view.
// gpui::FocusHandle/WeakFocusHandle separately provide explicit logical owners.
module ui::elements;
struct ElementFocusHandle { Tree* tree; ElementId id; }
fn State*? element_focus_view(ElementFocusHandle view) @private
{
    State* state=validate_tree(view.tree)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    (void)resolve(view.tree,view.id)!;
    return state;
}
fn ElementFocusHandle? Tree.focus_handle(&self,ElementId id)
{
    ElementFocusHandle result={self,id}; (void)element_focus_view(result)!; return result;
}
fn void? ElementFocusHandle.focus(self)
{ (void)element_focus_view(self)!; self.tree.focus(self.id)!; }
fn bool? ElementFocusHandle.is_focused(self)
{ return element_focus_view(self)!.focused.equals(self.id); }
fn bool? ElementFocusHandle.contains(self,ElementFocusHandle other)
{
    (void)element_focus_view(self)!; (void)element_focus_view(other)!;
    if (self.tree!=other.tree || self.id.tree!=other.id.tree) return STALE_ELEMENT~;
    return ancestor(resolve_path(self.tree,self.id)!,resolve_path(other.tree,other.id)!);
}
fn bool? ElementFocusHandle.contains_focused(self)
{
    State* state=element_focus_view(self)!;
    if (!state.focused.slot) return false;
    return ancestor(resolve_path(self.tree,self.id)!,resolve_path(self.tree,state.focused)!);
}
fn bool? ElementFocusHandle.within_focused(self)
{
    State* state=element_focus_view(self)!;
    if (!state.focused.slot) return false;
    return ancestor(resolve_path(self.tree,state.focused)!,resolve_path(self.tree,self.id)!);
}
