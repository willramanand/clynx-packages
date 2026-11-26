// One extra focused row after visible rows follows pinned list.rs1242–1264.
// Its weak association never owns caller state; actual descriptions keep the
// existing explicit Frame resource pins and are clipped from paint/hit output.
module ui::elements;
import gpui @public,ui::list @public;
fn uint variable_focused_index(Tree* tree,ui::list::Data* data) @private
{
    State* state=tree.state;
    for(uint i=0;i<data.count;i++)
    {
        gpui::WeakFocusHandle weak=data.behavior[i].focus;
        if(weak.app!=tree.app || weak.app_identity!=tree.app_identity || !gpui::focus_weak_alive(weak))continue;
        if(gpui::same_focus_weak(weak,state.logical_focus) || focus_inside(state,focus_binding(state,weak),state.focused))return i;
    }
    return data.count;
}
fn uint variable_extra_focus(NodeData* node) @private
{
    uint selected=node.variable_behavior.focused_index;ui::list::Data* data=node.variable_capture.data;
    bool extra=selected<data.count && (!data.items[selected].size.height || selected<node.variable_plan.first || selected>=node.variable_plan.end);
    node.variable_behavior.extra_focus=extra;
    return extra ? selected:data.count;
}
fn bool retained_focus_row(State* state,NodeData* row) @private
{
    if(!row.variable_row || !row.variable_row_owner)return false;
    NodeData* list=&state.nodes[row.variable_row_owner-1];
    return list.variable_behavior.extra_focus && row.variable_index==list.variable_behavior.focused_index;
}
// One O(nodes) scan per prepaint. Without a retained row (the common case)
// variable_retained_focus_node is O(1), so prepaint and tab order stay linear
// in node count; with one it scans the rows (feature-gated O(N^2), 1.5H).
fn void refresh_retained_focus_rows(State* state) @private
{
    state.has_retained_focus_rows=false;
    foreach(&row:state.nodes[:state.node_count])if(retained_focus_row(state,row)){state.has_retained_focus_rows=true;return;}
}
fn bool variable_retained_focus_node(State* state,NodeData* node) @private
{
    if(!state.has_retained_focus_rows)return false;
    foreach(&row:state.nodes[:state.node_count])
    {
        if(!retained_focus_row(state,row))continue;
        if(path_equals(&row.path,&node.path) || path_ancestor(&row.path,&node.path))return true;
    }
    return false;
}
fn void retain_variable_focus_region(State* state,NodeData* node,ui::Rect empty,bool visible=true) @private
{
    if(node.style.accepts_focus)state.candidate_focus[state.candidate_focus_count++]={node.id,empty,visible ? node.style.action:(ui::Action)0,visible && node.style.editable};
    if(node.style.has_focus_scope)state.candidate_focus_scopes[state.candidate_focus_scope_count++]=node.id;
    if(visible && node.style.editable)
    {
        state.candidate_fields[state.candidate_field_count++]={node.id,empty,
            text_origin_x(state,node),content_bounds(node).y+(content_bounds(node).height-node.text_run.height)/2,
            node.text_offset,node.text_length,node.style.font_size,node.style.selection.caret,node.style.font_face,node.style.text_options};
    }
}
