// Original C3 adaptation of selected GPUI UniformList.measure_item behavior.
// Zed f0d896f2c18a543335eb155f729d36b624695591, uniform_list.rs,
// blob ad31cda493de9cbd6b7bc9a8bca60fa7288ac48e. No Rust text copied.
module ui::elements;
import ui, gpui;

struct UniformMeasureSpec { uint count, measure_index, overscan; bool flipped; }
struct UniformListMeasurement { uint index; float width, height; bool enabled; float natural_width; }

fn Node? Frame.measured_uniform_list(self, Node parent, Element description, UniformMeasureSpec spec, ScrollHandle handle, UniformListOptions options={}) =>
    admit_uniform(self,parent,description,{spec.count,0,spec.overscan,spec.flipped},handle,{.index=spec.measure_index,.enabled=true},options);

// A sample validates tracker values but never captures/binds their lease. This
// allows the shared builder to describe nested scrollers already bound to the
// actual tree; sample layout needs their dimensions, not their retained offset.
fn void? validate_measure_tracker(Tree* tree, ScrollHandle handle) @private
{
    (void)scroll_data(handle)!;
    if (handle.registry.app != tree.app || handle.registry.app_identity != tree.app_identity) return gpui::WRONG_APP~;
}
// Separate operation permits measuring all siblings before constructing any
// visible rows when their intrinsic sizes affect one another's viewports.
macro void? Frame.@measure_uniform(self, Node list; @body(Frame frame, uint index, Node row))
{
    State* state=require_phase(self,Phase.LAYOUT)!; NodeData* node=validate_node(self,list)!;
    if (state.measurement || state.uniform_build || !node.uniform || !node.uniform_measurement.enabled ||
        node.uniform_measure_ready || node.uniform_planned) return WRONG_PHASE~;
    if (node.uniform_spec.count)
    {
        float width=content_bounds(node).width;
        uint index=node.uniform_measurement.index < node.uniform_spec.count ? node.uniform_measurement.index : node.uniform_spec.count-1;
        Tree sample_tree; sample_tree.init(self.tree.app, state.limits)!;
        defer sample_tree.close()!!;
        sample_tree.state.measurement=true;
        sample_tree.@frame({0,0,width,0},box(node.style.key,0).column(0,0); Frame frame)
        {
            Node row=frame.add(frame.root()!,box((Key)index+1,0).height(content()).width(px(width)).column(0,0).clip())!;
            sample_tree.state.uniform_build=true; sample_tree.state.uniform_row=row.index;
            @body(frame,index,row);
            sample_tree.state.uniform_build=false;
            float natural_width=0;
            if (node.uniform_options.horizontal == UniformWidth.UNCONSTRAINED || node.uniform_options.sizing == UniformSizing.INFER)
            {
                sample_tree.state.staging.reset_text()!;
                sample_tree.state.measure_max_width=true;
                (void)measure(sample_tree.state,0)!;
                sample_tree.state.measure_max_width=false;
                natural_width=sample_tree.state.nodes[row.index].intrinsic_width;
            }
            reconcile_uniform_measure(self,list,frame,row,index,natural_width)!;
        }!;
    }
    else { finish_empty_measure(self,list)!; }
}
// Same lexical builder first receives an isolated representative layout frame,
// then the actual frame for each selected visible/overscan logical index.
macro void? Frame.@measured_uniform_rows(self, Node list; @body(Frame frame, uint index, Node row))
{
    self.@measure_uniform(list; Frame frame, uint index, Node row) { @body(frame,index,row); }!;
    self.@uniform_rows(list; uint index, Node row) { @body(self,index,row); }!;
}
