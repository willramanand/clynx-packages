// Shared sample/visible builder with transactional measured-height feedback.
module ui::elements;
import ui::list @public;

macro void? Frame.@measured_variable_rows(self, Node list; @body(Frame frame, uint index, Node row))
{
    State* source=require_phase(self,Phase.LAYOUT)!; NodeData* node=validate_node(self,list)!;
    if (!node.variable || node.variable_started || source.uniform_build) return WRONG_PHASE~;
    node.variable_started=true;
    bool[ui::list::ITEM_LIMIT] sampled; float previous_width=-1; uint samples=0;
    for (uint pass=0;pass<LIMIT;pass++)
    {
        plan_variable(self,list)!;
        float width=node.variable_width; bool unconstrained=node.variable_options.horizontal == ListWidth.UNCONSTRAINED;
        if (width != previous_width) { sampled={}; previous_width=width; }
        ui::list::capture_width(node.variable_capture,width,unconstrained)!;
        bool work=false;
        for (uint index=node.variable_plan.first;index<node.variable_plan.end;index++)
        {
            if (sampled[index]) continue;
            if (samples++ == LIMIT) return CAPACITY~;
            work=true; sampled[index]=true;
            Tree temporary; temporary.init(self.tree.app)!;
            defer temporary.close()!!;
            temporary.state.measurement=true;
            temporary.@frame({0,0,width,0},box((Key)1,0).column(0,0); Frame frame)
            {
                Node row=frame.add(frame.root()!,box((Key)node.variable_capture.data.items[index].id.value,0).height(content()).width(px(width)).column(0,0).clip())!;
                temporary.state.uniform_build=true; temporary.state.uniform_row=row.index;
                @body(frame,index,row);
                temporary.state.uniform_build=false;
                float natural=width;
                if (unconstrained)
                {
                    temporary.state.measure_max_width=true;
                    (void)measure(temporary.state,0)!;
                    temporary.state.measure_max_width=false;
                    natural=temporary.state.nodes[row.index].intrinsic_width;
                }
                frame.layout()!;
                ui::list::capture_measure(node.variable_capture,index,{natural,frame.bounds(row)!.height})!;
            }!;
        }
        if (!work)
        {
            @build_variable_rows(self,list; uint index, Node row) { @body(self,index,row); }!;
            return;
        }
        relayout_measure_source(self)!;
    }
    return LAYOUT_UNSTABLE~;
}
