// Original scoped C3 adaptation of GPUI ListState measurement-readiness values.
// Zed f0d896f2c18a543335eb155f729d36b624695591, elements/list.rs,
// blob 070d4b081eadd13fde1726792b01d557f1964653. No Rust text copied.
module ui::elements;
import ui::list @public;

fn void? Frame.variable_row_ready(self, Node row, bool ready)
{
    State* state=require_phase(self,Phase.BUILD)!; NodeData* node=validate_node(self,row)!;
    confine_tooltip(state,row.index)!;
    if (!state.uniform_build || state.uniform_row != row.index || !node.variable_row || node.variable_ready_declared) return WRONG_PHASE~;
    if (node.variable_sample)
    {
        if (!state.measurement) return WRONG_PHASE~;
    }
    else
    {
        if (!node.variable_row_owner || !state.nodes[node.variable_row_owner-1].variable_measured_builder) return WRONG_PHASE~;
        ready=ready && ui::list::measurement_ready(state.nodes[node.variable_row_owner-1].variable_capture,node.variable_index)!;
    }
    node.variable_ready_declared=true; node.variable_ready_value=ready;
}
