// Original bounded geometry queries over committed scroll-handle snapshots.
module ui::elements;
import ui, std::math;
import ui::list @public;
enum ScrollAxis { VERTICAL, HORIZONTAL }
enum ScrollEdge { START, END }
struct ScrollAnchor { uint index; float offset; }
fn bool valid_scroll_axis(ScrollAxis axis) @private => axis >= ScrollAxis.VERTICAL && axis <= ScrollAxis.HORIZONTAL;
fn bool valid_scroll_edge(ScrollEdge edge) @private => edge >= ScrollEdge.START && edge <= ScrollEdge.END;
fn ScrollData*? scroll_geometry(ScrollHandle handle) @private
{
    ScrollData* data=scroll_data(handle)!;
    if (data.geometry_stale || (data.bound_tree && validate_tree(data.bound_tree)!.layout_dirty)) return STALE_LAYOUT~;
    return data;
}
fn double rect_start(ui::Rect bounds, ScrollAxis axis) @private => axis == ScrollAxis.VERTICAL ? bounds.y : bounds.x;
fn double rect_extent(ui::Rect bounds, ScrollAxis axis) @private => axis == ScrollAxis.VERTICAL ? bounds.height : bounds.width;
fn uint scroll_edge_item(ScrollData* data, ScrollAxis axis, ScrollEdge edge) @private
{
    if (!data.snapshot.children) return 0;
    if (data.uniform) return uniform_edge_item(data,axis,edge);
    if (data.variable) return variable_edge_item(data,axis,edge);
    double position=rect_start(data.viewport,axis);
    if (edge == ScrollEdge.END) position+=rect_extent(data.viewport,axis);
    uint following=uint::max; double following_start=0;
    uint preceding=0; double preceding_end=rect_start(data.children[0].bounds,axis)+rect_extent(data.children[0].bounds,axis);
    for (uint i=0;i<data.snapshot.children;i++)
    {
        ui::Rect bounds=data.children[i].bounds;
        double start=rect_start(bounds,axis); double end=start+rect_extent(bounds,axis);
        bool contains=edge == ScrollEdge.START ? start <= position && position < end : start < position && position <= end;
        if (contains) return i;
        if (start >= position && (following == uint::max || start < following_start)) { following=i; following_start=start; }
        if (end > preceding_end) { preceding=i; preceding_end=end; }
    }
    return following != uint::max ? following : preceding;
}
fn uint? ScrollHandle.edge_item(self, ScrollAxis axis, ScrollEdge edge)
{
    ScrollData* data=scroll_geometry(self)!;
    if (!valid_scroll_axis(axis) || !valid_scroll_edge(edge)) return INVALID_ELEMENT~;
    uint index=scroll_edge_item(data,axis,edge);
    if (data.variable && data.variable_data.count && !data.variable_data.items[index].known) return ui::list::UNKNOWN_HEIGHT~;
    return index;
}
fn uint? ScrollHandle.top_item(self) => self.edge_item(ScrollAxis.VERTICAL,ScrollEdge.START);
fn uint? ScrollHandle.bottom_item(self) => self.edge_item(ScrollAxis.VERTICAL,ScrollEdge.END);
fn uint? ScrollHandle.left_item(self) => self.edge_item(ScrollAxis.HORIZONTAL,ScrollEdge.START);
fn uint? ScrollHandle.right_item(self) => self.edge_item(ScrollAxis.HORIZONTAL,ScrollEdge.END);
fn ScrollAnchor? ScrollHandle.logical_position(self, ScrollAxis axis=ScrollAxis.VERTICAL, ScrollEdge edge=ScrollEdge.START)
{
    ScrollData* data=scroll_geometry(self)!;
    if (!valid_scroll_axis(axis) || !valid_scroll_edge(edge)) return INVALID_ELEMENT~;
    uint index=scroll_edge_item(data,axis,edge);
    if (!data.snapshot.children) return {index,0};
    ui::Rect child=data.uniform ? uniform_child_bounds(data,index)! : data.variable ? variable_child_bounds(data,index)! : data.children[index].bounds;
    double offset=rect_start(child,axis)-rect_start(data.viewport,axis);
    if (edge == ScrollEdge.END) offset+=rect_extent(child,axis)-rect_extent(data.viewport,axis);
    if (!math::is_finite(offset) || offset > (double)math::FLOAT_MAX || offset < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return {index,(float)offset};
}
fn ScrollAnchor? ScrollHandle.logical_scroll_top(self) => self.logical_position();
fn ScrollAnchor? ScrollHandle.logical_scroll_bottom(self) => self.logical_position(ScrollAxis.VERTICAL,ScrollEdge.END);
fn ScrollAnchor? ScrollHandle.logical_scroll_left(self) => self.logical_position(ScrollAxis.HORIZONTAL);
fn ScrollAnchor? ScrollHandle.logical_scroll_right(self) => self.logical_position(ScrollAxis.HORIZONTAL,ScrollEdge.END);
fn ScrollDelta? ScrollHandle.max_offset(self) => self.info()!.maximum;
fn bool local_visible(ui::Rect child, ui::Rect viewport) @private =>
    child.width > 0 && child.height > 0 && viewport.width > 0 && viewport.height > 0 &&
    (double)child.x+child.width > viewport.x && child.x < (double)viewport.x+viewport.width &&
    (double)child.y+child.height > viewport.y && child.y < (double)viewport.y+viewport.height;
fn uint? ScrollHandle.visible_items(self, uint[] output)
{
    ScrollData* data=scroll_geometry(self)!; uint count=0;
    if (data.uniform) return uniform_visible_items(data,output);
    if (data.variable) return variable_visible_items(data,output);
    for (uint i=0;i<data.snapshot.children;i++) if (local_visible(data.children[i].bounds,data.viewport)) count++;
    if (output.len < count) return CAPACITY~;
    uint cursor=0;
    for (uint i=0;i<data.snapshot.children;i++) if (local_visible(data.children[i].bounds,data.viewport)) output[cursor++]=i;
    return count;
}
fn void? ScrollHandle.restore_anchor(self, ScrollAnchor anchor, ScrollAxis axis=ScrollAxis.VERTICAL, ScrollEdge edge=ScrollEdge.START)
{
    ScrollData* data=scroll_data(self)!; request_room(data)!;
    if (!valid_scroll_axis(axis) || !valid_scroll_edge(edge) || !math::is_finite(anchor.offset)) return INVALID_ELEMENT~;
    queue_scroll(self,ScrollRequest.ANCHOR,{anchor.offset,0},anchor.index)!;
    data.anchor_axis=axis; data.anchor_edge=edge;
    if(axis==ScrollAxis.VERTICAL){data.variable_behavior.following=false;data.variable_behavior.bottom_anchor=false;data.variable_behavior.proportional=false;}
}
