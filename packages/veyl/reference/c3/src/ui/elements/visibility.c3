// Display::None behavior adapts pinned GPUI style.rs and elements/div.rs,
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// Unlike Visibility::Hidden, this removes the entire subtree from layout,
// prepaint, paint, input and accessibility publication. Description ownership
// and checked keyed identities still follow the ordinary frame transaction.
module ui::elements;

fn Element Element.display_none(self,bool value=true) { self.no_display=value;return self; }
// Hidden retains layout/prepaint and a11y descriptions; tracked focus is prepaint,
// while tab stops and interaction handlers register in paint (pinned div.rs).
// Normal GPUI hitboxes do not occlude; C3 has no occlusion facade here.
enum Visibility : uint { VISIBLE,HIDDEN }
fn Element Element.visibility(self,Visibility value) { self.paint_visibility=value;return self; }
fn Element Element.hidden(self,bool value=true) { self.paint_visibility=value ? Visibility.HIDDEN:Visibility.VISIBLE;return self; }
fn Element Element.visible(self) { self.paint_visibility=Visibility.VISIBLE;return self; }
fn bool node_visible(State* state,uint index) @private
{
    if(!state.has_hidden)return true;
    NodeData* node=&state.nodes[index];
    if(node.style.paint_visibility==Visibility.HIDDEN)return false;
    foreach (&ancestor:state.nodes[:state.node_count])
        if(ancestor.style.paint_visibility==Visibility.HIDDEN && path_ancestor(&ancestor.path,&node.path))return false;
    return true;
}
fn bool node_displayed(State* state,uint index) @private
{
    if(!state.has_no_display)return true;
    NodeData* node=&state.nodes[index];
    if(node.style.no_display)return false;
    foreach (&ancestor:state.nodes[:state.node_count])
        if(ancestor.style.no_display && path_ancestor(&ancestor.path,&node.path))return false;
    return true;
}
fn void clear_nondisplayed_layout(State* state) @private
{
    if(!state.has_no_display)return;
    foreach(index,&node:state.nodes[:state.node_count])
    {
        if(node_displayed(state,(uint)index))continue;
        node.bounds={};node.layout_bounds={};node.clip_bounds={};node.shadow_clip_bounds={};
        node.layout_insets={};node.layout_padding=0;node.margin={};
        node.scroll_max=0;node.scroll_min=0;node.scroll_max_x=0;node.scroll_min_x=0;
    }
}
