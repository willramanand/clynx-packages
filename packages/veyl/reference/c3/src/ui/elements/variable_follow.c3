// Tail state and Bottom alignment adapt pinned elements/list.rs. State's copied
// measurement model and each ScrollHandle viewport remain distinct C3 owners.
module ui::elements;
import gpui,ui::list @public,std::math;
enum ListAlignment { TOP, BOTTOM }
enum ListFollowMode { NORMAL, TAIL }
struct ListFollowInfo {ListFollowMode mode;bool following;}
struct VariableBehavior @private
{
    ListFollowMode mode;bool following,bottom_anchor,proportional;
    double fraction;uint focused_index;bool extra_focus;float bottom_shift;
}
fn ListFollowInfo? ScrollHandle.follow_info(self)
{ScrollData* data=scroll_data(self)!;return {data.variable_behavior.mode,data.variable_behavior.following};}
fn bool? ScrollHandle.is_following_tail(self)=>self.follow_info()!.following;
fn void? ScrollHandle.set_follow_mode(self,ListFollowMode mode)
{
    ScrollData* data=scroll_data(self)!;request_room(data)!;
    if((uint)mode>1 || (data.bound_tree && !data.variable))return INVALID_ELEMENT~;
    if(mode==ListFollowMode.NORMAL && data.variable_behavior.mode==mode)return;
    self.registry.app.invalidate()!;data.revision++;
    if(mode==ListFollowMode.NORMAL)
    {
        if(data.variable_behavior.following)
        {data.variable_pending.end=false;if(data.request==ScrollRequest.BOTTOM)data.request=ScrollRequest.NONE;}
        data.variable_behavior.following=false;
    }
    else
    {
        data.variable_behavior.following=true;data.request=ScrollRequest.BOTTOM;
        data.variable_pending={};data.variable_pending_revision=0;data.variable_behavior.proportional=false;
    }
    data.variable_behavior.mode=mode;
}
fn void? ScrollHandle.pause_following_tail(self)
{
    ScrollData* data=scroll_data(self)!;
    if(!data.variable_behavior.following)return;
    request_room(data)!;self.registry.app.invalidate()!;data.revision++;
    data.variable_behavior.following=false;data.variable_pending.end=false;
    if(data.request==ScrollRequest.BOTTOM)data.request=ScrollRequest.NONE;
}
fn void variable_explicit_scroll(ScrollData* data,ScrollRequest request) @private
{
    if(request==ScrollRequest.BOTTOM)return;
    if(request==ScrollRequest.TOP || request==ScrollRequest.OFFSET || request==ScrollRequest.INDEX || request==ScrollRequest.KEY || request==ScrollRequest.LIST_POSITION)
    {data.variable_behavior.following=false;data.variable_behavior.bottom_anchor=false;data.variable_behavior.proportional=false;}
}
fn bool variable_end_intent(NodeData* node,ScrollData* scroll) @private
{
    ScrollRequest request=list_request(node,scroll);
    if(request==ScrollRequest.LIST_REVEAL && node.variable_behavior.mode==ListFollowMode.TAIL && node.variable_behavior.following)return true;
    if(request!=ScrollRequest.NONE && !(request==ScrollRequest.ANCHOR && scroll.anchor_axis==ScrollAxis.HORIZONTAL))return request==ScrollRequest.BOTTOM || (request==ScrollRequest.LIST_POSITION && scroll.index>=node.variable_capture.data.count);
    if(node.variable_behavior.mode==ListFollowMode.TAIL && node.variable_behavior.following)return true;
    if(scroll.list_reveal_anchor_known && scroll.variable_data && scroll.variable_data.identity==node.variable_capture.data.identity &&
        scroll.variable_data.reset_revision==node.variable_capture.data.reset_revision)return false;
    if(node.variable_options.alignment!=ListAlignment.BOTTOM)return false;
    ui::list::Data* data=node.variable_capture.data;
    return node.variable_behavior.bottom_anchor || !scroll.variable_data || scroll.variable_data.identity!=data.identity || scroll.variable_data.reset_revision!=data.reset_revision;
}
fn void variable_remeasurement(NodeData* node,ScrollData* scroll,uint old_index,uint index,double within) @private
{
    ui::list::Data* fresh=node.variable_capture.data;ui::list::Data* old=scroll.variable_data;
    if(!old || old_index>=old.count || index>=fresh.count)return;
    if(!old.items[old_index].id.equals(fresh.items[index].id)){node.variable_behavior.proportional=false;return;}
    if(fresh.behavior[index].remeasure_revision==old.behavior[old_index].remeasure_revision)return;
    if(scroll.request!=ScrollRequest.NONE && !(scroll.request==ScrollRequest.ANCHOR && scroll.anchor_axis==ScrollAxis.HORIZONTAL))return;
    node.variable_behavior.proportional=fresh.behavior[index].anchor==ui::list::AnchorMode.PROPORTIONAL;
    if(node.variable_behavior.proportional)
    {
        double height=old.items[old_index].known ? old.items[old_index].size.height:0;
        node.variable_behavior.fraction=height>0 ? math::clamp(within/height,0.0,1.0):0;
    }
}
fn double variable_anchor_within(NodeData* node,uint index,double within) @private
{
    ui::list::Data* data=node.variable_capture.data;
    if(node.variable_behavior.proportional && index<data.count && data.items[index].measured)return data.items[index].size.height*node.variable_behavior.fraction;
    return within;
}
fn void variable_commit_behavior(NodeData* node,ScrollData* data,Slot* slot) @private
{
    VariableBehavior behavior=node.variable_behavior;ui::list::Data* model=node.variable_capture.data;
    bool stable=!node.variable_capture.provisional && !node.variable_pending.anchor && !node.variable_pending.end;
    bool end=node.variable_plan.end==model.count && (double)slot.offset+node.variable_plan.viewport.height>=model.tree[1].summary.height-1;
    if(behavior.mode==ListFollowMode.TAIL && stable && end)behavior.following=true;
    if(node.variable_options.alignment==ListAlignment.BOTTOM && stable)behavior.bottom_anchor=slot.offset==slot.scroll_max;
    if(!node.variable_pending.anchor)behavior.proportional=false;
    data.variable_behavior=behavior;
}
