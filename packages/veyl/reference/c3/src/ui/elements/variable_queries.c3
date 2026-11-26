module ui::elements;
import ui, ui::list @public, std::math;
fn VariableListInfo? ScrollHandle.variable_info(self)
{
    ScrollData* data=scroll_geometry(self)!;
    if (!data.variable) return INVALID_ELEMENT~;
    return data.variable_info;
}
fn ui::Rect? variable_child_bounds(ScrollData* data, uint index) @private
{
    uint first=data.variable_info.first;
    if (!data.variable_data.items[index].known ||
        ui::list::range_entry(data.variable_data,math::min(first,index),math::max(first,index+1)).summary.unknown) return ui::list::UNKNOWN_HEIGHT~;
    double y=(variable_prefix(data.variable_data,index)-data.snapshot.offset.y)+(double)data.viewport.y+data.variable_behavior.bottom_shift;
    double x=(double)data.viewport.x-data.snapshot.offset.x;
    if (!math::is_finite(y) || y > (double)math::FLOAT_MAX || y < -(double)math::FLOAT_MAX ||
        !math::is_finite(x) || x > (double)math::FLOAT_MAX || x < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return {(float)x,(float)y,data.variable_info.content_width,data.variable_data.items[index].size.height};
}
fn uint variable_edge_item(ScrollData* data, ScrollAxis axis, ScrollEdge edge) @private
{
    ui::list::Data* model=data.variable_data;
    if (!model.count || axis == ScrollAxis.HORIZONTAL) return 0;
    double position=(double)data.snapshot.offset.y-data.variable_behavior.bottom_shift;
    if (edge == ScrollEdge.END) position+=data.viewport.height;
    uint index=variable_at(model,position);
    if (index == model.count || (edge == ScrollEdge.END && variable_prefix(model,index) == position))
    {
        while (index) { index--; if (model.items[index].size.height) return index; }
    }
    return index;
}
fn uint? variable_visible_items(ScrollData* data, uint[] output) @private
{
    uint first; uint end; uint count=0;
    if (data.viewport.width <= 0 || data.viewport.height <= 0) return 0;
    variable_range(data.variable_data,(double)data.snapshot.offset.y-data.variable_behavior.bottom_shift,data.viewport.height,&first,&end);
    for (uint i=first;i<end;i++) if (data.variable_data.items[i].size.height > 0) count++;
    if (output.len < count) return CAPACITY~;
    uint cursor=0;
    for (uint i=first;i<end;i++) if (data.variable_data.items[i].size.height > 0) output[cursor++]=i;
    return count;
}
