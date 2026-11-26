// Window text-cache frame transport adapts pinned GPUI window.rs 3744,
// 4240-4349, Zed Industries, Apache-2.0. Checked C3 transaction/owners original.
module ui::elements;
import gpui, text, ui, ui::views @public;
const TEXT_USE_LIMIT=512;
struct TextLayoutUse @private { Path path; text::LineLayoutIndex start,end; }
fn void? close_tree_text(State* state) @private
{
    state.text_transaction.dispose();
    if(state.text_bound)state.window_text.close()!;
    state.text_bound=false;state.text_parent=null;state.text_binding=0;
}
fn void? begin_tree_text(State* state) @private
{
    gpui::TextSystemBinding binding=state.owner.app.text_system_binding()!;
    if(state.text_bound && (!binding.found || binding.system!=state.text_parent || binding.identity!=state.text_binding))
    {close_tree_text(state)!;state.window_text={};}
    if(binding.found && !state.text_bound)
    {
        state.window_text.init(binding.system)!;
        state.text_parent=binding.system;state.text_binding=binding.identity;state.text_bound=true;
    }
    state.text_use_count=0;@stable_clear(state.callback_text_active,state.callback_text_active.len);
    if(state.text_bound)state.text_transaction.begin(&state.window_text)!;
}
// Borrowed stable service for this admitted frame; the Tree owns its lifetime.
fn text::WindowTextSystem*? Frame.text_system(self)
{
    State* state=validate_frame(self)!;
    if(!state.text_bound)return gpui::TEXT_SERVICE_UNBOUND~;
    return &state.window_text;
}
fn text::LineLayoutIndex? text_use_start(State* state) @private
{
    if(state.text_use_count==TEXT_USE_LIMIT)return CAPACITY~;
    return state.window_text.layout_index();
}
fn void? text_use_end(State* state,NodeData* node,text::LineLayoutIndex start) @private
{
    text::LineLayoutIndex end=state.window_text.layout_index()!;
    append_text_use(state,node.path,start,end)!;
}
fn void? append_text_use(State* state,Path path,text::LineLayoutIndex start,text::LineLayoutIndex end) @private
{
    if(start.position==end.position && start.wrapped_position==end.wrapped_position)return;
    if(state.text_use_count==TEXT_USE_LIMIT)return CAPACITY~;
    state.text_uses[state.text_use_count++]={path,start,end};
}
fn void? text_render_end(State* state,NodeData* node,text::LineLayoutIndex start,uint checkpoint) @private
{
    // A render callback can explicitly lay out a cached composition. Its
    // per-node ranges are already recorded; fill only direct-consumer gaps.
    TextLayoutUse[] nested=mem::new_array(TextLayoutUse,(sz)(state.text_use_count-checkpoint));defer mem::free(nested);
    foreach(i,&entry:nested)*entry=state.text_uses[checkpoint+i];
    state.text_use_count=checkpoint;
    text::LineLayoutIndex cursor=start;
    foreach(entry:nested)
    {
        append_text_use(state,node.path,cursor,entry.start)!;
        append_text_use(state,entry.path,entry.start,entry.end)!;
        cursor=entry.end;
    }
    text_use_end(state,node,cursor)!;
}
fn text::TextRuns service_styles(NodeData* node,text::FontRuns fonts,text::TextRuns styles,String value) @private
{
    if(node.style.rich)return styles;
    text::TextRuns result;
    if(fonts.count)
    {foreach(entry:fonts.entries[:fonts.count])result.entries[result.count++]={.length=entry.length,.font=entry.font,.color=node.style.foreground};}
    else if(value.len){result.count=1;result.entries[0]={.length=(uint)value.len,.font=node.style.font_face,.color=node.style.foreground};}
    return result;
}
fn text::Run? service_line(State* state,NodeData* node,bool paint) @noinline @private
{
    paint=paint && !glyph_text(state);
    String value=(String)state.text[node.text_offset:node.text_length];
    text::TextRuns styles=service_styles(node,node.font_runs,node.styled_runs,value);
    text::LineLayoutIndex start=text_use_start(state)!;
    if(node.style.rich)
    {
        text::StyledTextLine line=state.window_text.shape_line(value,node.style.font_size,styles.entries[:styles.count],node.style.text_options,{},node.style.font_face)!;
        defer line.dispose();
        text::LineMeasurements metrics=line.measurements()!;
        if(paint)node.styled_line=state.staging.atlas.prepare_styled_line(line)!;
        text_use_end(state,node,start)!;
        return {.width=metrics.width,.height=metrics.height};
    }
    text::TextLine line=state.window_text.layout_line(value,node.style.font_size,styles.entries[:styles.count],node.style.text_options,{},node.style.font_face)!;
    defer line.dispose();
    text::LineMeasurements metrics=line.measurements()!;
    text::Run result=paint ? state.staging.atlas.prepare_line(line)! : (text::Run){.width=metrics.width,.height=metrics.height};
    text_use_end(state,node,start)!;return result;
}
fn bool? cache_text_current(State* state,ui::views::CacheSnapshot* snapshot) @private
{
    if(snapshot.text_bound!=state.text_bound)return false;
    if(!state.text_bound)return true;
    text::LineLayoutIndex now=state.window_text.layout_index()!;
    text::LineLayoutIndex saved=snapshot.text_index;
    if(saved.cache!=now.cache || saved.font_epoch!=now.font_epoch || saved.frame!=now.frame-1)return false;
    foreach(range:snapshot.text_ranges)
    {
        if(range.start.cache!=now.cache || range.end.cache!=now.cache || range.start.font_epoch!=now.font_epoch || range.end.font_epoch!=now.font_epoch || range.start.frame!=now.frame-1 || range.end.frame!=now.frame-1)return false;
        if(range.start.position>range.end.position || range.start.wrapped_position>range.end.wrapped_position)return false;
    }
    return true;
}
fn text::Run? service_line_region(State* state,NodeData* node,uint region_start,uint span) @noinline @private
{
    String value=(String)state.text[node.text_offset:node.text_length];
    text::TextRuns styles=service_styles(node,node.font_runs,node.styled_runs,value);
    text::LineLayoutIndex start=text_use_start(state)!;
    text::TextLine line=state.window_text.layout_line(value,node.style.font_size,styles.entries[:styles.count],node.style.text_options,{},node.style.font_face)!;
    defer line.dispose();
    text::Run result=state.staging.atlas.prepare_line_region(line,region_start,span)!;
    text_use_end(state,node,start)!;return result;
}
fn text::Run? service_paragraph(State* state,NodeData* node,String value,float width,text::FontRuns fonts,text::TextRuns styles,bool paint,bool wrap,text::TextAlignment alignment,uint max_lines=0,text::Font base={}) @noinline @private
{
    paint=paint && !glyph_text(state);
    text::LineLayoutIndex start=text_use_start(state)!;
    text::Run result;
    if(node.style.rich)
    {
        text::StyledParagraph paragraph=state.staging.atlas.cached_paragraph(&state.window_text,value,node.style.font_size,width,styles.entries[:styles.count],node.style.text_options,wrap,alignment,max_lines,base,paint)!;
        if(paint)node.styled_line=paragraph.line;
        result={.width=paragraph.line.width,.height=paragraph.line.height};
    }
    else
    {
        text::ParagraphRun paragraph=state.staging.atlas.cached_paragraph_runs(&state.window_text,value,node.style.font_size,width,fonts.entries[:fonts.count],node.style.text_options,wrap,alignment,max_lines,base,paint)!;
        result=paragraph.run;
    }
    text_use_end(state,node,start)!;return result;
}
fn text::Run? service_colored(State* state,NodeData* node,String value,float width,text::TextRuns styles,bool paint,bool wrap,text::TextAlignment alignment,uint max_lines,text::Font base) @noinline @private
{
    paint=paint && !glyph_text(state);
    text::LineLayoutIndex start=text_use_start(state)!;
    text::ColorRun result=state.staging.atlas.cached_colored(&state.window_text,value,node.style.font_size,width,styles.entries[:styles.count],node.style.text_options,wrap,alignment,max_lines,node.style.color_palette,base,paint)!;
    if(paint)node.color_run=result;
    text_use_end(state,node,start)!;
    return {.width=result.width,.height=result.height};
}
fn void? capture_cache_text(State* state,uint root,ui::views::CacheSnapshot* output) @private
{
    output.text_bound=state.text_bound;
    if(!state.text_bound)return;
    output.text_index=state.window_text.layout_index()!;
    uint count;
    foreach(use:state.text_uses[:state.text_use_count])if(path_equals(&state.nodes[root].path,&use.path) || path_ancestor(&state.nodes[root].path,&use.path))count++;
    output.text_ranges=mem::new_array(TextLayoutUse,count);uint at;
    foreach(use:state.text_uses[:state.text_use_count])if(path_equals(&state.nodes[root].path,&use.path) || path_ancestor(&state.nodes[root].path,&use.path))output.text_ranges[at++]=use;
}
fn void? reuse_cache_text(State* state,uint root,ui::views::CacheSnapshot* snapshot) @private
{
    if(!state.text_bound)return;
    CacheRecord* record=&state.nodes[root].cache;
    record.text_index=state.window_text.layout_index()!;
    if(snapshot.text_ranges.len>(sz)(TEXT_USE_LIMIT-state.text_use_count))return CAPACITY~;
    record.text_ranges=mem::new_array(TextLayoutUse,snapshot.text_ranges.len);
    foreach(i,range:snapshot.text_ranges)
    {
        text::LineLayoutIndex start=state.window_text.layout_index()!;
        state.window_text.reuse_layouts(range.start,range.end)!;
        text::LineLayoutIndex end=state.window_text.layout_index()!;
        TextLayoutUse fresh={range.path,start,end};
        state.text_uses[state.text_use_count++]=fresh;record.text_ranges[i]=fresh;
    }
}
