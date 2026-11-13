// Shared sample/visible builder with transactional measured-height feedback.
module ui::elements;
import ui::list @public;
// Visible-only discovery samples per layout: the pre-1.5H element cap, kept
// fixed so a distant physical offset stays bounded work instead of scaling
// with TreeLimits.nodes (ALL mode uses its own ITEM_LIMIT * 2 budget).
const uint VARIABLE_SAMPLE_BUDGET @private = 64;

macro void? @sample_variable(Frame source, Node list, uint item_index, float width; @body(Frame frame, uint index, Node row)) @private
{
    NodeData* node=validate_node(source,list)!;
    Tree temporary; temporary.init(source.tree.app)!;
    defer temporary.close()!!;
    temporary.state.measurement=true;
    temporary.@frame({0,0,width,0},box((Key)1,0).column(0,0); Frame frame)
    {
        Node row=frame.add(frame.root()!,box((Key)node.variable_capture.data.items[item_index].id.value,0).height(content()).width(px(width)).column(0,0).clip())!;
        temporary.state.nodes[row.index].variable_row=true; temporary.state.nodes[row.index].variable_sample=true;
        temporary.state.nodes[row.index].variable_ready_value=true;
        temporary.state.uniform_build=true; temporary.state.uniform_row=row.index;
        @body(frame,item_index,row);
        temporary.state.uniform_build=false;
        float natural=width;
        if (node.variable_options.horizontal == ListWidth.UNCONSTRAINED)
        {
            temporary.state.measure_max_width=true;
            (void)measure(temporary.state,0)!;
            temporary.state.measure_max_width=false;
            natural=temporary.state.nodes[row.index].intrinsic_width;
        }
        frame.layout()!;
        ui::list::capture_measure(node.variable_capture,item_index,{natural,frame.bounds(row)!.height},temporary.state.nodes[row.index].variable_ready_value)!;
    }!;
}
macro void? Frame.@measured_variable_rows(self, Node list; @body(Frame frame, uint index, Node row))
{
    State* source=require_phase(self,Phase.LAYOUT)!; NodeData* node=validate_node(self,list)!;
    if (!node.variable || node.variable_started || source.uniform_build) return WRONG_PHASE~;
    node.variable_started=true; node.variable_measured_builder=true;
    bool all=node.variable_options.measuring == ListMeasuring.ALL;
    VariableGoal goal=variable_goal(self,list)!;
    uint focused=node.variable_behavior.focused_index;
    bool[ui::list::ITEM_LIMIT] sampled; float previous_width=-1; uint samples=0;
    uint budget=all ? ui::list::ITEM_LIMIT*2 : VARIABLE_SAMPLE_BUDGET;
    for (uint pass=0;pass<=budget;pass++)
    {
        plan_variable(self,list)!;
        float width=node.variable_width; bool unconstrained=node.variable_options.horizontal == ListWidth.UNCONSTRAINED;
        if (width != previous_width) { sampled={}; previous_width=width; }
        ui::list::capture_width(node.variable_capture,width,unconstrained)!;
        if(!all && focused<node.variable_capture.data.count && !sampled[focused] &&
            (focused<node.variable_plan.first || focused>=node.variable_plan.end || !node.variable_capture.data.items[focused].size.height))
        {
            if(samples++==budget)return CAPACITY~;
            sampled[focused]=true;
            @sample_variable(self,list,focused,width;Frame frame,uint index,Node row){@body(frame,index,row);}!;
            relayout_measure_source(self)!;continue;
        }
        if (all)
        {
            bool work=false;
            for (uint batch_index=0;batch_index<node.variable_capture.data.count;batch_index++)
            {
                if (sampled[batch_index] || node.variable_capture.data.items[batch_index].measured) continue;
                if (samples++ == budget) return CAPACITY~;
                work=true; sampled[batch_index]=true;
                @sample_variable(self,list,batch_index,width; Frame frame, uint index, Node row) { @body(frame,index,row); }!;
            }
            if (work) { relayout_measure_source(self)!; continue; }
        }
        double desired;
        bool bootstrap=node.variable_options.sizing == ListSizing.INFER && node.style.height_size.kind == Sizing.CONTENT && source.nodes[0].bounds.height > 0;
        uint selected=discovery_next(node,goal,sampled[..],bootstrap,&desired);
        if (selected == node.variable_capture.data.count)
        {
            finish_discovery(self,list,desired);
            @build_variable_rows(self,list; uint index, Node row) { @body(self,index,row); }!;
            return;
        }
        if (samples++ == budget) return CAPACITY~;
        sampled[selected]=true;
        @sample_variable(self,list,selected,width; Frame frame, uint index, Node row) { @body(frame,index,row); }!;
        relayout_measure_source(self)!;
    }
    return LAYOUT_UNSTABLE~;
}
