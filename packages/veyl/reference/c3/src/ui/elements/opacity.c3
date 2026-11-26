// Source multiplicative element opacity; C3 admission rejects nonfinite/out-of-range.
// Zed f0d896f2c18a543335eb155f729d36b624695591 window.rs/style.rs, Apache-2.0.
module ui::elements;
import ui;
fn Element Element.opacity(self,float value)
{ self.paint_opacity=value;self.has_opacity=true;return self; }
fn Element Element.clear_opacity(self)
{ self.paint_opacity=0;self.has_opacity=false;return self; }
fn float element_opacity(Element* value) @private => value.has_opacity ? value.paint_opacity:1;
// Product of the strict ancestors' opacity: O(nodes). Only out-of-tree paint
// roots (deferred) use it; the paint walk carries the product down instead.
fn float ancestor_opacity(State* state,uint root) @private
{
    float result=1;
    foreach(index,&node:state.nodes[:state.node_count])
        if(index!=root && path_ancestor(&node.path,&state.nodes[root].path))result*=element_opacity(&node.style);
    return result;
}
