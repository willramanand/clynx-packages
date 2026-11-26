// Focus metadata is a checked weak association. The caller keeps the owning
// App/header and any desired FocusHandle owners alive; assignment never retains.
module ui::list;
import gpui @public,ownership;
fn void? validate_item_focus(State state,gpui::WeakFocusHandle value) @private
{
    if(!value.app)
    {
        if(value.app_identity || value.token.registry || value.token.registry_identity || value.token.slot || value.token.generation)return ownership::STALE_HANDLE~;
        return;
    }
    if(value.app!=state.registry.app || value.app_identity!=state.registry.app_identity)return gpui::WRONG_APP~;
    if(!gpui::focus_weak_alive(value))return ownership::STALE_HANDLE~;
}
fn void? State.set_item_focus(self,uint index,gpui::WeakFocusHandle value={})
{
    Data* old=write_access(self)!;if(index>=old.count)return INVALID_RANGE~;
    validate_item_focus(self,value)!;
    if(gpui::same_focus_weak(old.behavior[index].focus,value))return;
    Data* candidate=edit(old)!;defer catch mem::free(candidate);
    candidate.behavior[index].focus=value;publish(self,candidate)!;
}
fn gpui::WeakFocusHandle? State.item_focus(self,uint index)
{Data* data=access(self)!;if(index>=data.count)return INVALID_RANGE~;return data.behavior[index].focus;}
fn void? State.splice_focusable(self,uint first,uint end,gpui::WeakFocusHandle[] values)
{
    Data* old=write_access(self)!;valid_range(old,first,end)!;
    if(values.len>ITEM_LIMIT)return CAPACITY~;
    foreach(value:values)validate_item_focus(self,value)!;
    splice_rows(self,first,end,(uint)values.len,values)!;
}
