// GPUI behavior references: pinned taffy.rs, uniform_list.rs; see docs/api-audit.json.
// Original C3 frame adapter. Native ABI remains inside ui::layout::backend.
module ui::elements;
import ui, text, std::math;
import ui::layout, ui::layout::measured;
import ui::list @public;
alias frame_ly=module ui::layout;
struct LayoutPass @private
{
    State* state;
    // Scratch lives in State (layout_source/ids/included/arena): one pass at a
    // time, since the shared layout engine is cleared per pass. source_top
    // bounds the layout_source entries written by this pass; arena_top is the
    // per-level child-list stack of request_frame_node.
    uint source_top, arena_top, level;
    bool natural,manual_root;
    uint root;
    ui::Rect allocation;
}
fn void? prepare_node_content(State* state,uint i) @private
{
    NodeData* node=&state.nodes[i];
    double width=(double)node.text_length*6*node.style.scale;
    double height=node.text_length ? (double)7*node.style.scale : 0;
    if (node.style.shaped)
    {
        String value=(String)state.text[node.text_offset:node.text_length];
        if (responsive_text(node.style))
        { node.text_run=limited_text_request(state,node,1000000,false,false,false)!; }
        else if(state.text_bound && !node.style.hard_text)
        {node.text_run=service_line(state,node,!node.style.wrap_text && !node.style.editable && !state.measurement)!;}
        else if(state.text_bound)
        {node.text_run=service_paragraph(state,node,value,1000000,node.font_runs,node.styled_runs,false,false,text::TextAlignment.START,0,node.style.font_face)!;}
        else if (node.style.hard_text)
        {
            if (node.style.rich)
            {
                text::StyledParagraph paragraph=state.staging.atlas.measure_paragraph_styled(value,node.style.font_size,1000000,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options,false)!;
                node.text_run={.width=paragraph.line.width,.height=paragraph.line.height};
            }
            else
            {
                node.text_run=node.font_runs.count ? state.staging.atlas.measure_paragraph_runs(value,node.style.font_size,1000000,node.font_runs.entries[:node.font_runs.count],node.style.text_options,false)!.run :
                    state.staging.atlas.measure_paragraph(value,node.style.font_size,1000000,node.style.font_face,node.style.text_options,false)!.run;
            }
        }
        else if (node.style.wrap_text)
        {
            // Intrinsic/probe dimensions never allocate raster cache entries.
            node.text_run=node.style.rich ? state.staging.atlas.measure_styled(value,node.style.font_size,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options)! : node.font_runs.count ? state.staging.atlas.measure_runs(value,node.style.font_size,node.font_runs.entries[:node.font_runs.count],node.style.text_options)! :
                state.staging.atlas.measure(value,node.style.font_size,node.style.font_face,node.style.text_options)!;
        }
        else if (node.style.rich)
        {
            node.styled_line=state.staging.atlas.prepare_styled(value,node.style.font_size,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options)!;
            node.text_run={.width=node.styled_line.width,.height=node.styled_line.height};
        }
        else if (node.font_runs.count) { node.text_run=state.staging.atlas.prepare_runs(value,node.style.font_size,node.font_runs.entries[:node.font_runs.count],node.style.text_options)!; }
        else { node.text_run=node.style.editable ? state.staging.atlas.measure(value,node.style.font_size,node.style.font_face,node.style.text_options)! : state.staging.atlas.prepare(value,node.style.font_size,node.style.font_face,node.style.text_options)!; }
        width=node.text_run.width; height=node.text_run.height;
    }
    if (node.style.has_image)
    {
        width=math::max(width,(double)node.image_run.width);
        height=math::max(height,(double)node.image_run.height);
    }
    if (node.custom.payload) { width=node.custom.intrinsic.width; height=node.custom.intrinsic.height; }
    if (!math::is_finite(width) || !math::is_finite(height) || width > (double)math::FLOAT_MAX || height > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    node.content_width=(float)width; node.content_height=(float)height;
}
fn void? prepare_content(State* state) @private
{
    state.staging.reset_text()!;
    for(uint i=0;i<state.node_count;i++)prepare_node_content(state,i)!;
}
fn frame_ly::Size? frame_measure(LayoutPass* pass, frame_ly::LayoutId id, frame_ly::Measurement input) @private
{
    if (id.index >= pass.source_top || !pass.state.layout_source[id.index]) return INVALID_ELEMENT~;
    uint owner=pass.state.layout_source[id.index]-1;
    NodeData* node=&pass.state.nodes[owner];
    if (node.custom.payload) return measure_custom(pass.state,owner,input);
    if (responsive_text(node.style))
    {
        bool known=input.known.width.known;
        bool constrained=known || input.available.width.kind==frame_ly::SpaceKind.DEFINITE;
        float width=known ? input.known.width.pixels : constrained ? math::max(0.0f,input.available.width.pixels) : node.content_width;
        text::Run result=limited_text_request(pass.state,node,width,false,constrained,known)!;
        return {result.width,result.height};
    }
    if (node.style.wrap_text || node.style.hard_text)
    {
        float width=node.content_width;
        if (input.known.width.known) { width=math::min(width,input.known.width.pixels); }
        else if (input.available.width.kind==frame_ly::SpaceKind.DEFINITE) { width=math::min(width,math::max(0.0f,input.available.width.pixels)); }
        String value=(String)pass.state.text[node.text_offset:node.text_length];
        if(pass.state.text_bound)
        {
            text::Run result=service_paragraph(pass.state,node,value,width,node.font_runs,node.styled_runs,false,node.style.wrap_text,text::TextAlignment.START,0,node.style.font_face)!;
            return {result.width,result.height};
        }
        if (node.style.hard_text)
        {
            if (node.style.rich)
            {
                text::StyledParagraph paragraph=pass.state.staging.atlas.measure_paragraph_styled(value,node.style.font_size,width,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options,node.style.wrap_text)!;
                return {paragraph.line.width,paragraph.line.height};
            }
            text::ParagraphRun paragraph=node.font_runs.count ?
                pass.state.staging.atlas.measure_paragraph_runs(value,node.style.font_size,width,node.font_runs.entries[:node.font_runs.count],node.style.text_options,node.style.wrap_text)! :
                pass.state.staging.atlas.measure_paragraph(value,node.style.font_size,width,node.style.font_face,node.style.text_options,node.style.wrap_text)!;
            return {paragraph.run.width,paragraph.run.height};
        }
        if (node.style.rich)
        {
            text::WrappedStyledLine result=pass.state.staging.atlas.measure_wrapped_styled(value,node.style.font_size,width,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options)!;
            return {result.line.width,result.line.height};
        }
        text::WrappedRun result=node.font_runs.count ? pass.state.staging.atlas.measure_wrapped_runs(value,node.style.font_size,width,node.font_runs.entries[:node.font_runs.count],node.style.text_options)! :
            pass.state.staging.atlas.measure_wrapped(value,node.style.font_size,width,node.style.font_face,node.style.text_options)!;
        return {result.run.width,result.run.height};
    }
    if (!node.uniform && !node.variable) return {node.content_width,node.content_height};
    double height=0;
    float width=0;
    if (node.uniform) { height=uniform_extent(node.uniform_spec); width=uniform_intrinsic_width(node); }
    else { ui::list::Summary summary=node.variable_capture.data.tree[1].summary; height=summary.height; width=summary.width; }
    if (input.known.width.known) { width=input.known.width.pixels; }
    else if (input.available.width.kind == frame_ly::SpaceKind.DEFINITE) { width=math::max(0.0f,input.available.width.pixels); }
    if (input.available.height.kind == frame_ly::SpaceKind.DEFINITE) height=math::min(height,math::max(0.0,(double)input.available.height.pixels));
    if (!math::is_finite(height) || height > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    return {width,(float)height};
}
// Clears the per-node inclusion flags for a pass over the current frame.
fn LayoutPass begin_layout_pass(State* state) @private
{
    @stable_clear(state.layout_included,state.node_count);
    return {.state=state};
}
// Records the frame node behind a measured layout leaf. Entries below
// source_top that this pass did not write are zeroed (never stale).
fn void? set_layout_source(LayoutPass* pass,frame_ly::LayoutId id,uint index) @private
{
    State* state=pass.state;
    if (id.index >= pass.source_top)
    {
        @stable_ensure(state.layout_source,(sz)id.index+1,frame_ly::NODE_LIMIT)!;
        @stable_clear(state.layout_source[pass.source_top..],(sz)(id.index-pass.source_top));
        pass.source_top=id.index+1;
    }
    state.layout_source[id.index]=index+1;
}
// Admission moved the caller's bytes into the frame arena. Reconstruct a
// scoped slice for descriptor validation (including selection/composition).
// The style is written to `out` (State.layout_styles, one per recursion level)
// so request_frame_node's recursive frame never holds a Style or Element copy.
fn void? node_layout_style(LayoutPass* pass,uint index,frame_ly::Style* out) @noinline @private
{
    State* state=pass.state;
    NodeData* node=&state.nodes[index];
    Element description=node.style;
    description.text=(String)state.text[node.text_offset:node.text_length];
    description.run_styles=node.font_runs.entries[:node.font_runs.count];
    description.styled_runs=node.styled_runs.entries[:node.styled_runs.count];
    *out=description.layout_style()!;
    if(!node_displayed(state,index)) return;
    if (pass.natural)
    {
        // A natural-width sample is not constrained by its temporary viewport.
        if (index == pass.root || index == state.uniform_row || (node.style.width_size.kind == Sizing.PERCENT && node.style.width_size.value > 0)) out.width=frame_ly::auto_size();
        if (node.style.width_size.kind == Sizing.PERCENT && node.style.width_size.value == 0) out.width=frame_ly::pixels(0);
        if (index == pass.root) out.height=frame_ly::auto_size();
    }
    else if (index == pass.root && !pass.manual_root)
    {
        // The viewport and virtual-row allocation are supplied by their owner.
        out.width=frame_ly::pixels(pass.allocation.width); out.height=frame_ly::pixels(pass.allocation.height);
        out.min_size={}; out.max_size={}; out.position=frame_ly::Position.RELATIVE;
        out.inset={}; out.margin={};
    }
}
fn frame_ly::LayoutId? request_hidden_node(LayoutPass* pass,uint index,frame_ly::Style* style) @noinline @private
{
    State* state=pass.state;
    style.display=frame_ly::Display.HIDDEN;style.grid={};style.columns=0;style.rows=0;
    frame_ly::LayoutId hidden=state.layout_engine.request(*style,{})!;
    state.layout_ids[index]=hidden;state.layout_included[index]=true;return hidden;
}
// The recursive walk keeps only scalars in its frame (stack per level is what
// bounds limits.depth, including checked -O0 builds where every indexing check
// reserves its own slots). Styles live in State.layout_styles, child lists in
// State.layout_arena, and all per-node work in the @noinline helpers.
struct LevelLists @private
{
    frame_ly::LayoutId[] children, flow, layers;
    uint count, flow_count, layer_count;
    frame_ly::Style* style;
    uint first_child;
    bool walk;
}
// Returns false when the node is finished without walking it (hidden); `id`
// then holds its layout id. Otherwise claims the level's arena lists.
fn bool? open_frame_node(LayoutPass* pass, uint index, LevelLists* lists, uint* level_base_out, frame_ly::LayoutId* id) @noinline @private
{
    State* state=pass.state;
    NodeData* node=&state.nodes[index];
    uint level=pass.level;
    @stable_ensure(state.layout_styles,(sz)level+1,(sz)state.limits.depth)!;
    frame_ly::Style* style=&state.layout_styles[level];
    node_layout_style(pass,index,style)!;
    if(!node_displayed(state,index)) { *id=request_hidden_node(pass,index,style)!; return false; }
    // Child lists come from the State arena: 3 * children + 2 per level, and the
    // children of one recursion chain are disjoint (layout_arena_capacity).
    uint child_total=0;
    for (uint child=node.first_child;child;child=state.nodes[child-1].next_sibling) child_total++;
    uint level_base=pass.arena_top;
    sz level_size=(sz)child_total*3+2;
    @stable_ensure(state.layout_arena,(sz)level_base+level_size,layout_arena_capacity(state.limits))!;
    *lists={state.layout_arena[level_base:child_total],state.layout_arena[level_base+child_total:child_total],
        state.layout_arena[level_base+child_total*2:child_total+2],0,0,2,style,node.first_child,
        !(node.uniform || node.variable) && !node.custom.post_layout};
    *level_base_out=level_base;
    pass.arena_top=level_base+(uint)level_size;
    return true;
}
fn uint next_frame_child(LayoutPass* pass, uint child) @noinline @private => pass.state.nodes[child-1].next_sibling;
fn void add_frame_child(LayoutPass* pass, uint index, uint child_index, frame_ly::LayoutId child_id, LevelLists* lists, double* grow, double* shrink) @noinline @private
{
    State* state=pass.state;
    NodeData* node=&state.nodes[index];
    Element* child_style=&state.nodes[child_index].style;
    if (!child_style.no_display && child_style.placement != Placement.ABSOLUTE) { *grow+=child_style.grow_weight; *shrink+=child_style.shrink_weight; }
    lists.children[lists.count++]=child_id;
    if (child_style.placement == Placement.ABSOLUTE && !(node.style.is_grid && has_grid_placement(child_style))) { lists.layers[lists.layer_count++]=child_id; }
    else { lists.flow[lists.flow_count++]=child_id; }
}
fn frame_ly::LayoutId? request_frame_node(LayoutPass* pass, uint index) @private
{
    LevelLists lists; uint level_base; frame_ly::LayoutId id;
    if (!open_frame_node(pass,index,&lists,&level_base,&id)!) return id;
    defer pass.arena_top=level_base;
    if (lists.walk)
    {
        uint level=pass.level;
        pass.level=level+1;
        defer pass.level=level;
        double grow=0; double shrink=0;
        for (uint child=lists.first_child;child;child=next_frame_child(pass,child))
        {
            frame_ly::LayoutId child_id=request_frame_node(pass,child-1)!;
            add_frame_child(pass,index,child-1,child_id,&lists,&grow,&shrink);
        }
        // The native algorithm uses f32 coefficient sums. Reject values outside
        // that domain instead of publishing normalized zero-sized overflow.
        if (grow > (double)math::FLOAT_MAX || shrink > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    }
    return request_frame_layout(pass,index,lists.style,&lists);
}
fn frame_ly::LayoutId? request_frame_layout(LayoutPass* pass,uint index,frame_ly::Style* style,LevelLists* lists) @noinline @private
{
    State* state=pass.state;
    NodeData* node=&state.nodes[index];
    uint count=lists.count;
    bool list=node.uniform || node.variable;
    bool content=node.content_width > 0 || node.content_height > 0 ||
        (node.custom.payload && (!count || node.custom.measure));
    // Line-placed absolute children belong to the authored grid below. Ordinary
    // absolute children retain the outer padding-box containing block. The
    // overlay still preserves max(own content, flow) intrinsic sizing.
    bool inferred=(node.uniform && node.uniform_options.sizing == UniformSizing.INFER) || (node.variable && node.variable_options.sizing == ListSizing.INFER);
    // GPUI's inferred content viewport participates in ordinary flex shrinking.
    // Preserve this default without changing fixed-size C3 elements; an explicit
    // shrink(0) still opts out and can intentionally overflow its parent.
    if (inferred && node.style.height_size.kind == Sizing.CONTENT && !node.style.has_shrink_weight && node.style.shrink_weight == 0) style.shrink=1;
    frame_ly::LayoutId id;
    if (content && count)
    {
        // Content and child flow share the same content box. Grid gives their
        // maximum natural extent without adding a fake text row to child flow.
        frame_ly::Style flow={.direction=style.direction,.wrap=style.wrap,.align_items=style.align_items,
            .align_content=style.align_content,.justify_content=style.justify_content,.gap=style.gap,.gap_lengths=style.gap_lengths,.has_gap_lengths=style.has_gap_lengths,
            .grid_column={.start=frame_ly::grid_line(1)},.grid_row={.start=frame_ly::grid_line(1)},
            .min_size={frame_ly::pixels(0),frame_ly::pixels(0)}};
        if(node.style.is_grid || node.style.is_block)
        {flow.display=style.display;flow.grid=style.grid;flow.justify_items=style.justify_items;flow.align_items=style.align_items;}
        frame_ly::LayoutId flow_id=state.layout_engine.request(flow,lists.flow[:lists.flow_count])!;
        frame_ly::Style own={.align_self=frame_ly::Align.START,
            .grid_column={.start=frame_ly::grid_line(1)},.grid_row={.start=frame_ly::grid_line(1)}};
        frame_ly::LayoutId own_id=state.layout_engine.request_measured(own)!;
        set_layout_source(pass,own_id,index)!;
        lists.layers[0]=flow_id; lists.layers[1]=own_id;
        style.display=frame_ly::Display.GRID; style.columns=1; style.rows=1; style.grid={}; style.gap={};style.gap_lengths={};style.has_gap_lengths=false;
        style.align_items=frame_ly::Align.STRETCH; style.justify_items=frame_ly::Align.STRETCH; style.align_content=frame_ly::ContentAlign.STRETCH; style.justify_content=frame_ly::ContentAlign.STRETCH;
        id=state.layout_engine.request(*style,lists.layers[:lists.layer_count])!;
    }
    else if (inferred || (content && !list))
    { id=state.layout_engine.request_measured(*style)!; set_layout_source(pass,id,index)!; }
    else { id=state.layout_engine.request(*style,lists.children[:count])!; }
    state.layout_ids[index]=id; state.layout_included[index]=true;
    return id;
}
fn void? solve_frame_subtree(State* state, uint index, bool natural=false, bool manual_root=false, ui::Rect allocation={}) @private
{
    state.layout_engine.clear()!;
    LayoutPass pass=begin_layout_pass(state);
    pass.natural=natural;pass.manual_root=manual_root;pass.root=index;pass.allocation=manual_root ? allocation : state.nodes[index].bounds;
    frame_ly::LayoutId root=request_frame_node(&pass,index)!;
    frame_ly::SpaceSize available=natural ? (frame_ly::SpaceSize){frame_ly::max_content(),frame_ly::max_content()} :
        (frame_ly::SpaceSize){frame_ly::definite(pass.allocation.width),frame_ly::definite(pass.allocation.height)};
    if (catch err=measured::compute{LayoutPass}(state.layout_engine,root,available,&pass,&frame_measure))
    {
        if (err == frame_ly::INVALID_LAYOUT || err == frame_ly::INVALID_CONSTRAINT || err == frame_ly::INVALID_MEASUREMENT || err == frame_ly::BACKEND_FAILED) return INVALID_ELEMENT~;
        return err~;
    }
    for (uint i=0;i < state.node_count;i++)
    {
        if (!state.layout_included[i]) continue;
        frame_ly::Bounds value=state.layout_engine.bounds(state.layout_ids[i])!;
        NodeData* node=&state.nodes[i];
        if (natural) { node.intrinsic_width=value.width; node.intrinsic_height=value.height; continue; }
        node.bounds={value.x+pass.allocation.x,value.y+pass.allocation.y,value.width,value.height};
        if (i == index && !manual_root && node_displayed(state,i)) node.bounds=pass.allocation;
        if (!finite_rect(node.bounds)) return INVALID_ELEMENT~;
        node.layout_bounds=node.bounds;
        node.layout_insets=state.layout_engine.box_insets(state.layout_ids[i])!;
        // Frame coordinates currently use a 1x logical scale; match GPUI's
        // authored half-toward-zero padding resolution used by DEFAULT_OPTIONS.
        node.layout_padding=math::ceil(node.style.padding-0.5f);
        if (node.layout_padding < 0) node.layout_padding=0;
    }
    if(!natural)clear_nondisplayed_layout(state);
}
// Keep large copied text results out of each recursive traversal frame.
// The non-inlining boundary is intentional; normal stack limits remain in use.
fn void? finish_text_content(State* state,NodeData* node,ui::Rect area) @noinline @private
{
    if (responsive_text(node.style))
    {
        node.text_run=limited_text_request(state,node,area.width,!state.measurement,true,true)!;
    }
    else if(state.text_bound)
    {
        String value=(String)state.text[node.text_offset:node.text_length];
        node.text_run=service_paragraph(state,node,value,area.width,node.font_runs,node.styled_runs,!state.measurement,node.style.wrap_text,wrapped_alignment(node.style.text_alignment),0,node.style.font_face)!;
    }
    else if (node.style.hard_text)
    {
        String value=(String)state.text[node.text_offset:node.text_length];
        text::TextAlignment alignment=wrapped_alignment(node.style.text_alignment);
        if (node.style.rich)
        {
            text::StyledParagraph paragraph=state.measurement ?
                state.staging.atlas.measure_paragraph_styled(value,node.style.font_size,area.width,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options,node.style.wrap_text,alignment)! :
                state.staging.atlas.prepare_paragraph_styled(value,node.style.font_size,area.width,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options,node.style.wrap_text,alignment)!;
            node.styled_line=paragraph.line; node.text_run={.width=paragraph.line.width,.height=paragraph.line.height};
        }
        else
        {
            text::ParagraphRun paragraph;
            if (state.measurement)
            {
                paragraph=node.font_runs.count ? state.staging.atlas.measure_paragraph_runs(value,node.style.font_size,area.width,node.font_runs.entries[:node.font_runs.count],node.style.text_options,node.style.wrap_text,alignment)! :
                    state.staging.atlas.measure_paragraph(value,node.style.font_size,area.width,node.style.font_face,node.style.text_options,node.style.wrap_text,alignment)!;
            }
            else
            {
                paragraph=node.font_runs.count ? state.staging.atlas.prepare_paragraph_runs(value,node.style.font_size,area.width,node.font_runs.entries[:node.font_runs.count],node.style.text_options,node.style.wrap_text,alignment)! :
                    state.staging.atlas.prepare_paragraph(value,node.style.font_size,area.width,node.style.font_face,node.style.text_options,node.style.wrap_text,alignment)!;
            }
            node.text_run=paragraph.run;
        }
    }
    else if (node.style.wrap_text)
    {
        String value=(String)state.text[node.text_offset:node.text_length];
        float width=area.width;
        text::TextAlignment alignment=wrapped_alignment(node.style.text_alignment);
        if (node.style.rich)
        {
            text::WrappedStyledLine styled=state.measurement ?
                state.staging.atlas.measure_wrapped_styled(value,node.style.font_size,width,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options,0,alignment)! :
                state.staging.atlas.prepare_wrapped_styled(value,node.style.font_size,width,node.styled_runs.entries[:node.styled_runs.count],node.style.text_options,0,alignment)!;
            node.styled_line=styled.line; node.text_run={.width=styled.line.width,.height=styled.line.height};
        }
        else
        {
            text::WrappedRun result;
            if (state.measurement)
            {
                result=node.font_runs.count ? state.staging.atlas.measure_wrapped_runs(value,node.style.font_size,width,node.font_runs.entries[:node.font_runs.count],node.style.text_options,0,alignment)! :
                    state.staging.atlas.measure_wrapped(value,node.style.font_size,width,node.style.font_face,node.style.text_options,0,alignment)!;
            }
            else
            {
                result=node.font_runs.count ? state.staging.atlas.prepare_wrapped_runs(value,node.style.font_size,width,node.font_runs.entries[:node.font_runs.count],node.style.text_options,0,alignment)! :
                    state.staging.atlas.prepare_wrapped(value,node.style.font_size,width,node.style.font_face,node.style.text_options,0,alignment)!;
            }
            node.text_run=result.run;
        }
    }
}
// finish_frame_subtree recurses once per tree level; per-node work lives in
// the @noinline helpers below so the recursive frame stays small.
// Returns false when the node's children are finished elsewhere (lists).
fn bool? finish_frame_node(State* state, uint index, ui::Rect* area_out) @noinline @private
{
    NodeData* node=&state.nodes[index];
    finish_container_query(state,index)!;
    ui::Rect area=content_bounds(node);
    if (!finite_rect(area)) return INVALID_ELEMENT~;
    if (node.style.hard_text || node.style.wrap_text || responsive_text(node.style)) finish_text_content(state,node,area)!;
    if (node.uniform) { layout_uniform(state,index,area)!; return false; }
    if (node.variable) { layout_variable(state,index,area)!; return false; }
    *area_out=area;
    return true;
}
fn void? admit_frame_child(State* state, uint index, ui::Rect area, uint child_index) @noinline @private
{
    NodeData* node=&state.nodes[index];
    NodeData* item=&state.nodes[child_index];
    {
        float containing_width=item.style.placement == Placement.ABSOLUTE ? node.bounds.width : area.width;
        float containing_height=item.style.placement == Placement.ABSOLUTE ? node.bounds.height : area.height;
        // Taffy may normalize an overflowing intermediate. Preserve the public
        // descriptor admission rule even when a later constraint hides it.
        (void)resolve_length(item.style.width_size,0,containing_width)!;
        (void)resolve_length(item.style.height_size,0,containing_height)!;
        (void)inset_value(item.style.insets.left,containing_width)!;
        (void)inset_value(item.style.insets.right,containing_width)!;
        (void)inset_value(item.style.insets.top,containing_height)!;
        (void)inset_value(item.style.insets.bottom,containing_height)!;
        item.margin=resolve_margins(item.style.margin_edges,containing_width)!;
        if ((double)containing_width-horizontal_margin(item.margin) > (double)math::FLOAT_MAX ||
            (double)containing_height-vertical_margin(item.margin) > (double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    }
}
fn void? finish_frame_scroll(State* state, uint index, ui::Rect area, double left, double right, double top, double bottom) @noinline @private
{
    NodeData* node=&state.nodes[index];
    double trailing=bottom-((double)area.y+area.height);
    double trailing_x=right-((double)area.x+area.width);
    double leading=((node.style.reverses && !node.style.is_row) || (node.style.wrap_reverses && node.style.is_row)) ? top-area.y : 0;
    double leading_x=((node.style.reverses && node.style.is_row) || (node.style.wrap_reverses && !node.style.is_row)) ? left-area.x : 0;
    if (trailing > (double)math::FLOAT_MAX || trailing_x > (double)math::FLOAT_MAX || leading < -(double)math::FLOAT_MAX || leading_x < -(double)math::FLOAT_MAX) return INVALID_ELEMENT~;
    node.scroll_max=(float)trailing; node.scroll_max_x=(float)trailing_x;
    node.scroll_min=(float)leading; node.scroll_min_x=(float)leading_x;
}
fn void? finish_frame_subtree(State* state, uint index) @private
{
    if (!node_displayed(state,index)) return;
    ui::Rect area;
    if (!finish_frame_node(state,index,&area)!) return;
    double left=area.x; double right=(double)area.x+area.width;
    double top=area.y; double bottom=(double)area.y+area.height;
    for (uint child=state.nodes[index].first_child;child;child=state.nodes[child-1].next_sibling)
    {
        if (!node_displayed(state,child-1)) continue;
        admit_frame_child(state,index,area,child-1)!;
        finish_frame_subtree(state,child-1)!;
        scroll_extent(&state.nodes[child-1],&left,&right,&top,&bottom);
    }
    finish_frame_scroll(state,index,area,left,right,top,bottom)!;
}
fn void? layout_children(State* state, uint index) @private
{
    solve_frame_subtree(state,index)!;
    finish_frame_subtree(state,index)!;
}
fn bool? measure(State* state, uint index) @private
{
    prepare_customs(state)!;
    prepare_content(state)!;
    solve_frame_subtree(state,index,true)!;
    return false;
}
fn void? Frame.layout(self)
{
    State* state=require_phase(self,Phase.BUILD)!;
    refuse_in_tooltip(state)!;
    if (state.uniform_build) return WRONG_PHASE~;
    if (state.compose_depth)
    {if(layout_cached_composition(self,state)!)return;return WRONG_PHASE~;}
    prepare_customs(state)!;
    prepare_content(state)!;
    layout_children(state,0)!;
    state.phase=Phase.LAYOUT;
}
