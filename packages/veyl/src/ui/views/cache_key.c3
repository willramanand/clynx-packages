module ui::views;
import ui::elements @public,ui::dynamic @public,gpui @public,ui,gpu,input::listeners @public,ui::accessibility @public,text;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn bool same_cache_bytes(void* a,void* b,sz size) @private
{char* left=a;char* right=b;for(sz i=0;i<size;i++)if(left[i]!=right[i])return false;return true;}
fn bool? same_cache_description(dynamic::Description* a,dynamic::Description* b) @private
{
    el::Element left=a.value;el::Element right=b.value;ui::BoxShadow[] ls=left.shadow_styles;ui::BoxShadow[] rs=right.shadow_styles;
    if(!input::listeners::same_cache_listeners(&left.event_listeners,&right.event_listeners)!)return false;
    if(!left.text_input_handler.same(right.text_input_handler)!)return false;
    if(!ui::accessibility::same_cache_semantics(a.semantic,b.semantic)!)return false;
    left.event_listeners={};right.event_listeners={};left.semantic_description={};right.semantic_description={};
    left.text_input_handler={};right.text_input_handler={};
    left.text="";right.text="";left.run_styles={};right.run_styles={};left.styled_runs={};right.styled_runs={};left.shadow_styles={};right.shadow_styles={};
    if(!same_cache_bytes(&left,&right,el::Element::size) || ls.len!=rs.len)return false;
    foreach(i,shadow : ls)if(!same_cache_bytes(&shadow,&rs[i],ui::BoxShadow::size))return false;
    return true;
}
fn CacheKey cache_key(el::State* state,uint root) @private
{
    CacheKey key={.bounds=state.nodes[root].layout_bounds,.viewport=state.nodes[0].layout_bounds,.scale=state.device_scale,.path=state.nodes[root].path};
    key.glyph_context=state.glyph_context;key.glyph_settings=state.glyph_settings;key.glyph_context_enabled=state.glyph_context_enabled;
    foreach(&node : state.nodes[:state.node_count])
    {
        if(!el::path_ancestor(node.path,key.path))continue;
        key.ancestors[key.count++]={node.layout_bounds,node.layout_padding,node.layout_insets,node.style.clips,node.style.scrolls_x,node.style.scrolls,node.style.has_opacity ? node.style.paint_opacity:1,node.style.text_rendering_mode,node.style.has_text_rendering_mode};
    }
    return key;
}
fn bool same_cache_key(CacheKey* a,CacheKey* b) @private
{
    if(!el::path_equals(a.path,b.path) || a.scale!=b.scale || a.count!=b.count)return false;
    if(a.glyph_context_enabled!=b.glyph_context_enabled || !same_cache_bytes(&a.glyph_context,&b.glyph_context,ui::GlyphRenderContext::size) || !same_cache_bytes(&a.glyph_settings,&b.glyph_settings,text::SubpixelSettings::size))return false;
    if(!same_cache_bytes(&a.bounds,&b.bounds,ui::Rect::size) || !same_cache_bytes(&a.viewport,&b.viewport,ui::Rect::size))return false;
    for(uint i=0;i<a.count;i++)if(!same_cache_bytes(&a.ancestors[i],&b.ancestors[i],CacheAncestor::size))return false;
    return true;
}
fn bool cache_ancestors_supported(el::State* state,uint root) @private
{
    el::NodeData* current=&state.nodes[root];
    if(current.anchored.enabled || current.deferred.enabled || current.context_index || current.custom.payload)return false;
    foreach(index,&node : state.nodes[:state.node_count])
    {
        if(index==root || !el::path_ancestor(node.path,state.nodes[root].path))continue;
        if(node.anchored.enabled || node.deferred.enabled)return false;
    }
    return true;
}
