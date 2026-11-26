// Built-in Tree text uses the retained line's physical glyphs when a renderer
// context is bound. GPUI window.rs/line.rs policy, Zed Industries, Apache-2.0.
// Explicit C3 scratch/lease disposal and physical-row clamp integration original.
module ui::elements;
import text @public,ui,std::math;
fn bool glyph_text(State* state) @private => state.text_bound && state.glyph_context_enabled;
fn void? Tree.set_glyph_render_context(&self,ui::GlyphRenderContext context,text::SubpixelSettings settings={.contrast=1})
{
    State* state=validate_tree(self)!;
    if(state.active || state.key_consumer || listener_tree_busy(self))return FRAME_BUSY~;
    (void)context.raster_mode()!;
    if(!settings.valid())return INVALID_ELEMENT~;
    bool changed=!state.glyph_context_enabled || state.glyph_context.supported!=context.supported ||
        state.glyph_context.opaque!=context.opaque || state.glyph_context.mode!=context.mode ||
        state.glyph_context.system_recommended!=context.system_recommended || state.glyph_context.settings_available!=context.settings_available ||
        state.glyph_settings.grayscale_contrast!=settings.grayscale_contrast || state.glyph_settings.contrast!=settings.contrast || state.glyph_settings.bgr!=settings.bgr;
    for(uint i=0;i<4;i++)changed=changed || state.glyph_settings.gamma_ratios[i]!=settings.gamma_ratios[i];
    state.glyph_context=context;state.glyph_settings=settings;state.glyph_context_enabled=true;
    if(changed){state.layout_dirty=true;self.app.dirty=true;}
}
struct GlyphTextWork @private
{
    ui::StyledGlyphInstance[] instances; ui::StyledGlyphOp[] operations;
    OverflowWork overflow; text::PhysicalLines physical; text::TextRuns styles,local_styles;
}
fn void? paint_retained_glyph_line(State* state,NodeData* node,text::StyledTextLine line,float x,float y,float height,GlyphTextWork* work) @private
{
    text::TextLine raw=line.layout()!;defer raw.dispose();
    uint glyphs=raw.shaped_counts()!.glyphs;
    uint operations=glyphs+3*line.decoration_count()!;
    if(work.instances.len<glyphs)
    {mem::free(work.instances);work.instances=mem::new_array(ui::StyledGlyphInstance,glyphs);}
    if(work.operations.len<operations)
    {mem::free(work.operations);work.operations=mem::new_array(ui::StyledGlyphOp,operations);}
    ui::GlyphRenderContext context=state.glyph_context;
    // Text rendering is inherited; a closer explicit PLATFORM_DEFAULT resets
    // an ancestor override to the system policy.
    uint depth=0;
    foreach(&ancestor:state.nodes[:state.node_count])
    {
        if(!ancestor.style.has_text_rendering_mode || ancestor.path.depth<depth)continue;
        if(path_equals(&ancestor.path,&node.path) || path_ancestor(&ancestor.path,&node.path))
        {context.mode=ancestor.style.text_rendering_mode;depth=ancestor.path.depth;}
    }
    ui::StyledGlyphLineInfo info=state.staging.prepare_styled_line_glyphs_for_renderer(context,line,
        work.instances,work.operations,x,y,height,state.device_scale,text::TextAlignment.START,{},node.style.color_palette)!;
    text::SubpixelSettings settings=context.settings_available ? state.glyph_settings : (text::SubpixelSettings){.contrast=1};
    state.staging.styled_glyph_line(work.instances[:info.instances],work.operations[:info.operations],1,settings)!;
}
fn void? paint_service_glyphs(State* state,NodeData* node,float x,float y) @noinline @private
{
    GlyphTextWork* work=mem::new(GlyphTextWork);
    defer {mem::free(work.instances);mem::free(work.operations);mem::free(work);}
    String value=(String)state.text[node.text_offset:node.text_length];
    work.overflow.fonts=node.font_runs;work.overflow.styles=node.styled_runs;
    bool paragraph=node.style.wrap_text || node.style.hard_text || responsive_text(node.style);
    float width=content_bounds(node).width;
    bool wrap=node.style.wrap_text;
    uint limit=node.style.max_text_lines;
    text::Font base=node.styled_runs.count ? node.styled_runs.entries[0].font : node.font_runs.count ? node.font_runs.entries[0].font : node.style.font_face;
    if(limited_text(node.style))
    {
        select_overflow(state,node,&work.overflow,value,width,wrap,true,true,limit)!;
        if(node.style.overflow.enabled)value=work.overflow.output.value()!;
    }
    work.styles=service_styles(node,work.overflow.fonts,work.overflow.styles,value);
    text::LineLayoutIndex start=text_use_start(state)!;
    if(!paragraph)
    {
        text::StyledTextLine line=state.window_text.shape_line(value,node.style.font_size,work.styles.entries[:work.styles.count],node.style.text_options,{},base)!;
        defer line.dispose();
        paint_retained_glyph_line(state,node,line,x,y,line.measurements()!.height,work)!;
    }
    else
    {
        work.physical=text::physical_lines(value,limit)!; uint rows=0;float top=y;
        foreach(part:work.physical.lines[:work.physical.count])
        {
            String local=value[part.start:part.length];
            work.local_styles=text::paragraph_slice_styles(value,work.styles,part.start,part.length)!;
            text::Font selected=text::paragraph_font_at(base,work.overflow.fonts.entries[:work.overflow.fonts.count],work.styles.entries[:work.styles.count],part.start);
            // Use the same cached physical-line request and final-row budget as
            // the existing Atlas path; shape_text's soft clamp is different.
            text::WrappedLine retained=text::cached_atlas_physical_line(&state.window_text,local,node.style.font_size,width,selected,{},work.local_styles,node.style.text_options,wrap,limit ? limit-rows:0,true)!;
            defer retained.dispose();
            text::TextLine raw=retained.unwrapped()!;defer raw.dispose();
            text::StyledTextLine decorated=state.window_text.shape_line(local,node.style.font_size,work.local_styles.entries[:work.local_styles.count],node.style.text_options,{},selected)!;
            defer decorated.dispose();
            text::StyledTextLineData* paint=text::styled_text_line_resource(decorated)!;
            text::StyledTextLine original=text::retain_stored_style(&raw,paint.styles,paint.decorations)!;defer original.dispose();
            text::WrappedLineData* wrapped=text::wrapped_line_resource(retained)!;
            text::ShapedLine* snapshot=&text::line_resource(wrapped.original)!.snapshot;
            float height=wrapped.original.measurements()!.height;
            foreach(row:wrapped.plan.rows[:wrapped.plan.count])
            {
                uint first=(uint)local.len;uint last=0;
                for(uint i=row.first;i<row.last;i++)
                {
                    text::ShapedCluster cluster=snapshot.clusters[snapshot.visual[i]];
                    first=math::min(first,cluster.start);last=math::max(last,cluster.end);
                }
                if(first>last)first=last=0;
                text::StyledTextLineSplit left=original.split_at(first)!;defer left.dispose();
                float origin=left.prefix.measurements()!.width;
                text::StyledTextLineSplit piece=left.suffix.split_at(last-first)!;defer piece.dispose();
                float offset=text::row_alignment_offset(row.width,width,wrapped_alignment(node.style.text_alignment))!;
                paint_retained_glyph_line(state,node,piece.prefix,x+offset+origin-row.origin,top,height,work)!;
                top+=height;rows++;
            }
            if(limit && rows==limit)break;
        }
    }
    text_use_end(state,node,start)!;
}
