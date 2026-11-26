// GPUI elements/list.rs464–850/1391–1439, Zed Industries Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. C3 State/viewport owners stay
// separate: the association is checked weak, and visual changes use frames.
module ui::elements;
import ui,ui::list @public,ownership,std::math;
excuse {NOT_VARIABLE_LIST}
struct ListBool {bool known,value;}
struct ListBounds {bool present;ui::Rect value;}
struct ListView @private {ui::list::State pin;ui::list::Data* model;ScrollData* scroll;}
fn void ListView.dispose(&self){if(self.pin.registry)self.pin.release()!!;*self={};}
fn ListView? list_view(ScrollHandle handle) @private
{
    ScrollData* data=scroll_data(handle)!;
    if(data.bound_tree && !data.variable)return NOT_VARIABLE_LIST~;
    if(!data.variable || !data.variable_model.registry)return SCROLL_NOT_BOUND~;
    ui::list::State pin=data.variable_model.upgrade()!;defer catch pin.release()!!;
    ui::list::Data* model=ui::list::access(pin)!;return {pin.take(),model,data};
}
fn bool dragging(ListView* view) @private
{return view.scroll.list_dragging && view.scroll.list_drag_identity==view.model.identity && view.scroll.list_drag_reset==view.model.reset_revision;}
fn ScrollRequest list_request(NodeData* node,ScrollData* scroll) @private
{
    if(scroll.list_source_request && scroll.list_request_identity &&
        (scroll.list_request_identity!=node.variable_capture.data.identity || scroll.list_request_reset!=node.variable_capture.data.reset_revision))return ScrollRequest.NONE;
    return scroll.request;
}
fn ui::list::Position? source_reveal_position(ui::list::Data* model,ui::list::Position top,uint index,ui::Rect bounds,float leading,float trailing) @private
{
    if(index<=top.index)return {math::min(index,model.count),0};
    double bottom=variable_prefix(model,index>=model.count ? model.count:index+1)+(double)trailing;
    double goal=math::max(0.0,bottom-bounds.height+(double)leading);
    if(!math::is_finite(goal)||goal>(double)math::FLOAT_MAX)return INVALID_ELEMENT~;
    uint start=0;
    while(start<model.count && variable_prefix(model,start+1)<goal)start++;
    ui::list::Position result={start,goal-variable_prefix(model,start)};
    return start>=top.index ? result:top;
}
fn ui::list::Position? resolve_list_reveal(NodeData* node,ScrollData* scroll) @private
{
    ui::list::Data* model=node.variable_capture.data;
    if(scroll.list_reveal_resolved)return {math::min(scroll.index,model.count),(double)scroll.requested.y};
    // No source model has ever been bound: source last_layout_bounds/padding
    // are absent. Resolve against the captured cache, not invented viewport.
    ui::list::Position top={node.variable_options.alignment==ListAlignment.BOTTOM ? model.count:0,0};
    return source_reveal_position(model,top,scroll.index,{},0,0);
}
fn bool retained_list_anchor(ScrollData* scroll,ui::list::Data* fresh,ui::list::Position* output) @private
{
    ui::list::Data* old=scroll.variable_data;
    if(!scroll.list_reveal_anchor_known || !old || old.identity!=fresh.identity || old.reset_revision!=fresh.reset_revision)return false;
    ui::list::Position anchor=scroll.list_reveal_anchor;
    if(anchor.index>=old.count){*output={fresh.count,anchor.offset};return true;}
    uint mapped=variable_find(fresh,old.items[anchor.index].id.value);
    if(mapped==fresh.count)
    {
        mapped=0;anchor.offset=0;
        for(uint i=anchor.index;i;i--){uint found=variable_find(fresh,old.items[i-1].id.value);if(found<fresh.count){mapped=found+1;break;}}
    }
    *output={mapped,anchor.offset};return true;
}
fn ui::list::Position list_position(ListView* view) @private
{
    ScrollData* scroll=view.scroll;ui::list::Data* fresh=view.model;ui::list::Data* old=scroll.variable_data;
    bool reset=old && (old.identity!=fresh.identity || old.reset_revision!=fresh.reset_revision);
    if(reset && (!scroll.list_source_request || scroll.list_request_identity!=fresh.identity || scroll.list_request_reset!=fresh.reset_revision))
    {return {scroll.list_alignment==ListAlignment.BOTTOM ? fresh.count:0,0};}
    if(scroll.request==ScrollRequest.TOP)return {0,0};
    if(scroll.request==ScrollRequest.BOTTOM)return {fresh.count,0};
    if(scroll.request==ScrollRequest.LIST_REVEAL && scroll.list_reveal_resolved)return {math::min(scroll.index,fresh.count),(double)scroll.requested.y};
    if(scroll.request==ScrollRequest.LIST_POSITION)return {math::min(scroll.index,fresh.count),scroll.index>=fresh.count ? 0:(double)scroll.requested.y};
    ui::list::Position preserved;
    if(scroll.request==ScrollRequest.NONE && retained_list_anchor(scroll,fresh,&preserved))return preserved;
    if(scroll.variable_pending.end ||
        (scroll.list_alignment==ListAlignment.BOTTOM && scroll.variable_behavior.bottom_anchor))return {fresh.count,0};
    if(!old || old.identity!=fresh.identity || old.reset_revision!=fresh.reset_revision)return {scroll.list_alignment==ListAlignment.BOTTOM ? fresh.count:0,0};
    double pixels=scroll.snapshot.offset.y;
    if(scroll.bound_tree)pixels=resolve(scroll.bound_tree,scroll.binding)!!.offset;
    if(scroll.request==ScrollRequest.OFFSET)
    {uint index=variable_at(fresh,math::max(0.0,(double)scroll.requested.y));return {index,index==fresh.count ? 0:(double)scroll.requested.y-variable_prefix(fresh,index)};}
    uint index=scroll.variable_pending.anchor ? scroll.variable_pending.index:variable_at(old,pixels);
    double within=scroll.variable_pending.anchor ? scroll.variable_pending.offset:index==old.count ? 0:pixels-variable_prefix(old,index);
    if(index>=old.count)return {fresh.count,0};
    uint mapped=variable_find(fresh,old.items[index].id.value);
    if(mapped==fresh.count)
    {
        within=0;mapped=0;
        for(uint i=index;i;i--){uint found=variable_find(fresh,old.items[i-1].id.value);if(found<fresh.count){mapped=found+1;break;}}
    }
    return {mapped,within};
}
fn ui::list::Position? ScrollHandle.list_logical_scroll_top(self)
{ListView view=list_view(self)!;defer view.dispose();return list_position(&view);}
fn void? ScrollHandle.list_scroll_to(self,ui::list::Position position)
{
    if(!math::is_finite(position.offset) || position.offset<0 || position.offset>(double)math::FLOAT_MAX)return INVALID_ELEMENT~;
    ScrollData* data=scroll_data(self)!;request_room(data)!;
    if(data.bound_tree && !data.variable)return NOT_VARIABLE_LIST~;
    // Before first binding this is an authored pending request; layout resolves
    // the source count/end clamp against the captured measurement owner.
    ListView view;
    if(data.variable_model.registry)view=list_view(self)!;
    defer view.dispose();
    bool following=data.variable_behavior.following;
    queue_scroll(self,ScrollRequest.LIST_POSITION,{0,(float)position.offset},position.index)!;
    data.list_source_request=true;data.list_request_identity=view.model ? view.model.identity:0;data.list_request_reset=view.model ? view.model.reset_revision:0;
    if(data.variable_model.registry)
    {
        if(position.index>=view.model.count)data.variable_behavior.following=following;
    }
}
fn void? ScrollHandle.list_scroll_to_end(self)
{
    ScrollData* data=scroll_data(self)!;if(data.bound_tree && !data.variable)return NOT_VARIABLE_LIST~;
    ListView view;if(data.variable_model.registry)view=list_view(self)!;defer view.dispose();
    self.scroll_to_bottom()!;data.list_source_request=true;data.list_request_identity=view.model ? view.model.identity:0;data.list_request_reset=view.model ? view.model.reset_revision:0;
}
fn void? ScrollHandle.list_scroll_to_reveal_item(self,uint index)
{
    ScrollData* data=scroll_data(self)!;request_room(data)!;
    if(data.bound_tree && !data.variable)return NOT_VARIABLE_LIST~;
    ListView view;if(data.variable_model.registry)view=list_view(self)!;defer view.dispose();
    ui::list::Position position;
    if(view.model)position=source_reveal_position(view.model,list_position(&view),index,data.list_bounds,data.list_insets.top,data.list_insets.bottom)!;
    bool following=data.variable_behavior.following;
    queue_scroll(self,ScrollRequest.LIST_REVEAL,{0,(float)position.offset},view.model ? position.index:index)!;
    data.variable_behavior.following=following;
    data.variable_behavior.bottom_anchor=false;
    data.variable_behavior.proportional=false;
    data.list_source_request=true;data.list_reveal_resolved=view.model!=null;
    data.list_request_identity=view.model ? view.model.identity:0;data.list_request_reset=view.model ? view.model.reset_revision:0;
}
fn void? ScrollHandle.list_scroll_by(self,double distance)
{
    if(!math::is_finite(distance))return INVALID_ELEMENT~;if(!distance){(void)scroll_data(self)!;return;}
    ListView view=list_view(self)!;defer view.dispose();request_room(view.scroll)!;
    ui::list::Position position=list_position(&view);
    double start=variable_prefix(view.model,position.index)+position.offset;
    double target=math::max(0.0,start+distance);
    if(!math::is_finite(target) || target>(double)math::FLOAT_MAX)return INVALID_ELEMENT~;
    uint index=variable_at(view.model,target);
    double within=index==view.model.count ? 0:target-variable_prefix(view.model,index);
    bool following=view.scroll.variable_behavior.following;
    self.list_scroll_to({index,within})!;
    view.scroll.variable_behavior.following=distance>=0 ? following:false;
}
fn void? ScrollHandle.scrollbar_drag_started(self)
{
    ListView view=list_view(self)!;defer view.dispose();request_room(view.scroll)!;
    view.scroll.list_drag_height=view.model.tree[1].summary.height;view.scroll.list_drag_identity=view.model.identity;
    view.scroll.list_drag_reset=view.model.reset_revision;view.scroll.list_dragging=true;
}
fn void? ScrollHandle.scrollbar_drag_ended(self)
{ScrollData* data=scroll_data(self)!;request_room(data)!;data.list_dragging=false;}
fn bool? ScrollHandle.is_scrollbar_dragging(self)
{ListView view=list_view(self)!;defer view.dispose();return dragging(&view);}
fn ScrollDelta? ScrollHandle.max_offset_for_scrollbar(self)
{
    ListView view=list_view(self)!;defer view.dispose();
    double height=dragging(&view) ? view.scroll.list_drag_height:view.model.tree[1].summary.height;
    double maximum=math::max(0.0,height-view.scroll.list_bounds.height);
    if(maximum>(double)math::FLOAT_MAX)return INVALID_ELEMENT~;return {0,(float)maximum};
}
fn ScrollDelta? ScrollHandle.scroll_px_offset_for_scrollbar(self)
{
    ListView view=list_view(self)!;defer view.dispose();ui::list::Position top=list_position(&view);
    if(view.scroll.list_alignment==ListAlignment.BOTTOM && view.scroll.variable_behavior.bottom_anchor)
    {ScrollDelta max=self.max_offset_for_scrollbar()!;return {0,-max.y};}
    double pixels=variable_prefix(view.model,top.index)+top.offset;
    if(pixels>(double)math::FLOAT_MAX)return INVALID_ELEMENT~;return {0,-(float)pixels};
}
fn void? ScrollHandle.set_offset_from_scrollbar(self,ScrollDelta point)
{
    if(!math::is_finite(point.x)||!math::is_finite(point.y))return INVALID_ELEMENT~;
    ListView view=list_view(self)!;defer view.dispose();request_room(view.scroll)!;
    double height=dragging(&view) ? view.scroll.list_drag_height:view.model.tree[1].summary.height;
    double maximum=math::max(0.0,height+(double)view.scroll.list_insets.top+view.scroll.list_insets.bottom-view.scroll.list_bounds.height);
    double target=math::clamp(-(double)point.y,0.0,maximum);
    if(maximum>0 && target>=math::max(0.0,maximum-1) && view.scroll.variable_behavior.mode==ListFollowMode.TAIL)
    {self.list_scroll_to_end()!;view.scroll.variable_behavior.following=true;return;}
    if(view.scroll.list_alignment==ListAlignment.BOTTOM && target==maximum)
    {self.list_scroll_to_end()!;view.scroll.variable_behavior.following=false;view.scroll.variable_behavior.bottom_anchor=true;return;}
    uint index=variable_at(view.model,target);
    self.list_scroll_to({index,index==view.model.count ? 0:target-variable_prefix(view.model,index)})!;
    view.scroll.variable_behavior.following=false;
}
fn ui::Rect? ScrollHandle.list_viewport_bounds(self)
{ListView view=list_view(self)!;defer view.dispose();return view.scroll.list_bounds;}
fn ListBool? ScrollHandle.is_scrolled_to_end(self)
{
    ListView view=list_view(self)!;defer view.dispose();if(view.model.tree[1].summary.unknown)return {};
    double maximum=math::max(0.0,view.model.tree[1].summary.height+(double)view.scroll.list_insets.top+view.scroll.list_insets.bottom-view.scroll.list_bounds.height);
    if(maximum<=0)return {};ui::list::Position top=list_position(&view);
    return {true,variable_prefix(view.model,top.index)+top.offset>=maximum};
}
fn ListBounds? ScrollHandle.bounds_for_list_item(self,uint index)
{
    ListView view=list_view(self)!;defer view.dispose();ui::list::Position top=list_position(&view);
    if(index>=view.model.count || index<top.index || !view.model.items[index].measured)return {};
    // Match source query arithmetic: no vertical padding/bottom-shift addition,
    // and horizontal viewport insets, regardless of unconstrained row width.
    double y=(double)view.scroll.list_bounds.y+variable_prefix(view.model,index)-variable_prefix(view.model,top.index)-top.offset;
    if(!math::is_finite(y)||y>(double)math::FLOAT_MAX||y<-(double)math::FLOAT_MAX)return INVALID_ELEMENT~;
    float left=view.scroll.list_bounds.x+view.scroll.list_insets.left;
    float right=(view.scroll.list_bounds.x+view.scroll.list_bounds.width)-view.scroll.list_insets.right;
    float top_y=(float)y;float bottom_y=top_y+view.model.items[index].size.height;
    float width=right-left;float height=bottom_y-top_y;
    if(!math::is_finite(left)||!math::is_finite(right)||!math::is_finite(bottom_y)||!math::is_finite(width)||!math::is_finite(height))return INVALID_ELEMENT~;
    return {true,{left,top_y,width,height}};
}
fn ListBool? ScrollHandle.item_is_above_viewport(self,uint index)
{
    ListView view=list_view(self)!;defer view.dispose();ui::list::Position top=list_position(&view);
    if(index<top.index)return {true,true};ListBounds bounds=self.bounds_for_list_item(index)!;
    return {bounds.present,bounds.present && bounds.value.y+bounds.value.height<=view.scroll.list_bounds.y};
}
fn ListBool? ScrollHandle.item_is_below_viewport(self,uint index)
{
    ListView view=list_view(self)!;defer view.dispose();ui::list::Position top=list_position(&view);
    if(index<top.index)return {true,false};ListBounds bounds=self.bounds_for_list_item(index)!;
    return {bounds.present,bounds.present && bounds.value.y>=view.scroll.list_bounds.y+view.scroll.list_bounds.height};
}
