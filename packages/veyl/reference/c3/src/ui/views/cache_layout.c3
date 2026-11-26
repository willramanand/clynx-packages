module ui::views;
import ui::elements @public,ui::dynamic @public,gpui @public,ui,gpu,text;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
fn el::Node? CachedView.mount(self,el::Frame frame,el::Node parent,el::Element description)
{
    el::State* state=el::require_phase(frame,el::Phase.BUILD)!;
    el::refuse_in_tooltip(state)!;
    CacheData* data=cache_access(self)!;
    if(self.registry.app!=frame.tree.app)return gpui::WRONG_APP~;
    if(data.busy)return CACHE_BUSY~;
    (void)data.view.validate()!;
    if(!el::valid_element(description) || !description.is_container || description.width_size.kind!=el::Sizing.PIXELS || description.height_size.kind!=el::Sizing.PIXELS || description.text.len || description.has_image || description.has_tracker || description.has_focus_tracker || description.action || description.accepts_focus || description.scrolls || description.scrolls_x)return INVALID_CACHE_STYLE~;
    el::NodeData* parent_data=el::validate_node(frame,parent)!;
    el::NamespaceAdmission admission=el::prepare_namespace(state,el::NamespaceKind.VIEW,data.entity.value_type,data.entity)!;
    el::Path proposed=parent_data.path;
    if(proposed.depth==el::DEPTH)return el::CAPACITY~;
    proposed.keys[proposed.depth]=description.key;proposed.namespaces[proposed.depth++]=admission.value.token;
    if(data.bound_tree && (data.bound_tree!=frame.tree.identity || !el::path_equals(&data.bound_path,&proposed)))return CACHE_ALREADY_BOUND~;
    CacheOwner pin=self.token.clone()!;defer catch pin.release()!!;
    dynamic::Description* copy=dynamic::description(&self.registry.descriptions,description)!;defer catch dynamic::drop_description(copy);
    el::ComposeContext scope=el::begin_composition(frame,parent,description,el::NamespaceKind.VIEW,data.entity.value_type,data.entity)!;
    defer el::end_composition(scope)!!;
    el::Node root=scope.root()!;
    if(data.bound_tree && (data.bound_tree!=frame.tree.identity || !el::path_equals(&data.bound_path,&state.nodes[root.index].path)))return CACHE_ALREADY_BOUND~;
    if(state.nodes[root.index].cache.description)dynamic::drop_description(state.nodes[root.index].cache.description);
    state.nodes[root.index].cache={.data=data,.pin=pin,.description=copy,.epoch=data.epoch};data.busy=true;
    return root;
}
fn void? render_cache_miss(el::Frame frame,uint root) @private
{
    el::State* state=el::validate_frame(frame)!;el::CacheRecord* record=&state.nodes[root].cache;CacheData* data=record.data;
    data.misses++;data.renders++;
    gpui::DependencyReadObserver observer;gpui::begin_dependency_reads(frame.tree.app,&observer)!;
    defer gpui::end_dependency_reads(frame.tree.app,&observer)!!;
    CacheBuildScope scope={data.registry.building,state,root,data};data.registry.building=&scope;defer data.registry.building=scope.previous;
    el::Phase prior=state.phase;state.phase=el::Phase.BUILD;defer state.phase=prior;
    uint start=state.node_count;
    text::LineLayoutIndex text_start;uint text_checkpoint=state.text_use_count;
    if(state.text_bound)text_start=el::text_use_start(state)!;
    render_into_existing(data.view,frame,{frame,root})!;
    // Direct render consumers precede separately recorded per-node layout and
    // phase callbacks. Preserve their source order without overlapping ranges.
    if(state.text_bound)el::text_render_end(state,&state.nodes[root],text_start,text_checkpoint)!;
    el::validate_cached_materializations(state,root)!;
    el::prepare_customs(state)!;
    for(uint index=start;index<state.node_count;index++)el::prepare_node_content(state,index)!;
    el::solve_frame_subtree(state,root)!;el::finish_frame_subtree(state,root)!;data.layouts++;
    gpui::merge_dependencies(&record.reads,&observer.reads)!;
    record.volatile_read|=observer.volatile_read;record.changed|=observer.changed || observer.failed;
}
fn void? resolve_cache_roots(el::Frame frame,uint scope_root=uint::max) @private
{
    el::State* state=el::validate_frame(frame)!;
    for(uint root=0;root<state.node_count;root++)
    {
        if(scope_root!=uint::max && (root==scope_root || !el::cache_descendant(state,scope_root,root)))continue;
        el::CacheRecord* record=&state.nodes[root].cache;if(!record.data || record.resolved)continue;
        CacheData* data=record.data;(void)data.view.validate()!;
        record.key=cache_key(state,root);record.unsupported=!cache_ancestors_supported(state,root) || !el::node_displayed(state,root) || !el::node_visible(state,root);
        bool hit=!el::missed_cache_ancestor(state,root) && !data.dirty && !data.saturated && !data.options.volatile_view && !record.unsupported && data.snapshot && same_cache_key(&record.key,&data.snapshot.key) && same_cache_description(record.description,data.snapshot.nodes[0].description)!;
        if(hit)hit=cache_children_valid(data.snapshot)!;
        if(hit)hit=el::cache_scrolls_current(state,data.snapshot)!;
        if(hit)hit=el::cache_text_current(state,data.snapshot)!;
        if(hit && !valid_cache_pieces(data.snapshot))return el::INVALID_ELEMENT~;
        if(hit)
        {
            record.reads=data.snapshot.reads;
            gpui::restore_dependencies(frame.tree.app,&data.snapshot.reads)!;
            hit=import_cache_packets(state.staging,&data.snapshot.packets,&record.replay)!;
            if(!hit)data.skip=CacheSkip.ATLAS_FULL;
        }
        if(hit)
        {
            el::reuse_cache_text(state,root,data.snapshot)!;
            el::Phase prior=state.phase;state.phase=el::Phase.BUILD;
            defer state.phase=prior;
            el::restore_cache_nodes(frame,root,data.snapshot)!;
            el::validate_cached_materializations(state,root)!;
            record.hit=true;data.hits++;
        }
        else {render_cache_miss(frame,root)!;}
        record.resolved=true;
        el::propagate_nested_cache_reads(state,root);
    }
}
