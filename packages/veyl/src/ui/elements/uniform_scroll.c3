// Original C3 adaptation of GPUI UniformListScrollHandle deferred strategies.
// Zed f0d896f2c18a543335eb155f729d36b624695591, uniform_list.rs,
// blob ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e. No Rust text copied.
module ui::elements;
excuse { NOT_UNIFORM_LIST }
enum UniformScrollStrategy { NEAREST, TOP, CENTER, BOTTOM }
struct UniformScrollOptions { UniformScrollStrategy strategy; uint offset_rows; bool strict; }
fn bool valid_uniform_scroll(UniformScrollOptions value) @private =>
    value.strategy >= UniformScrollStrategy.NEAREST && value.strategy <= UniformScrollStrategy.BOTTOM;

fn void? ScrollHandle.scroll_uniform_to(self, uint index, UniformScrollOptions options={})
{
    ScrollData* data=scroll_data(self)!; request_room(data)!;
    if (!valid_uniform_scroll(options)) return INVALID_ELEMENT~;
    if (data.bound_tree && !data.uniform) return NOT_UNIFORM_LIST~;
    queue_scroll(self,ScrollRequest.UNIFORM_ITEM,{},index)!;
    data.uniform_scroll=options;
}
fn float uniform_strategy_offset(UniformListSpec spec, uint index, float current, float viewport, float maximum, UniformScrollOptions options) @private
{
    double top=(double)uniform_physical(spec,index)*spec.item_height;
    double bottom=top+spec.item_height;
    double margin=(double)options.offset_rows*spec.item_height;
    bool above=top < (double)current+margin;
    bool below=bottom > (double)current+viewport;
    if (!options.strict && !above && !below) return current;
    UniformScrollStrategy strategy=options.strategy;
    if (strategy == UniformScrollStrategy.NEAREST)
    {
        if (above) { strategy=UniformScrollStrategy.TOP; }
        else if (below) { strategy=UniformScrollStrategy.BOTTOM; }
    }
    double target=current;
    switch (strategy)
    {
        case TOP: target=top-margin;
        case CENTER: target=top+(double)spec.item_height/2-((double)viewport+margin)/2;
        case BOTTOM: target=bottom-viewport;
        case NEAREST:
    }
    return clamp_scroll(target,0,maximum);
}
