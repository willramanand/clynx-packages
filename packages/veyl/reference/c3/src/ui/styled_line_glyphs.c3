// Retained single-line styled physical-glyph preparation. Selected GPUI line.rs
// paint contracts: Zed Industries, Apache-2.0. Explicit C3 bulk publication over
// the existing copied raster/Atlas staging machinery is original integration.
module ui;
import text @public, std::math;
fn StyledGlyphLineInfo? Scene.prepare_styled_line_glyphs(&self,text::StyledTextLine styled,
    StyledGlyphInstance[] instances,StyledGlyphOp[] operations,float x,float y,float line_height,float scale=1,
    text::TextAlignment alignment=text::TextAlignment.START,GlyphAlignWidth align_width={},
    text::GlyphRasterMode mode=text::GlyphRasterMode.OUTLINE,uint palette=0,GlyphLinePaintPass pass=GlyphLinePaintPass.BOTH,bool prefer_emoji=false) @noinline
{
    text::StyledTextLineData* decorated=text::styled_text_line_resource(styled)!;
    text::TextLine line=decorated.original; text::TextLineData* original=text::line_resource(line)!;
    if (!math::is_finite(line_height) || line_height<0 || line_height>1024 ||
        !math::is_finite(align_width.width) || align_width.width<0 || align_width.width>1000000 ||
        (!align_width.enabled && align_width.width!=0) || (uint)alignment>2 || (uint)mode>3 || palette>65535 || (uint)pass>2) return text::INVALID_TEXT~;
    (void)glyph_placement(x,y,scale)!;
    bool foreground=pass!=GlyphLinePaintPass.BACKGROUND;
    if (foreground) text::glyph_atlas_ok(&self.atlas)!;
    PreparedStyledWork* work=mem::new(PreparedStyledWork);
    defer { work.base.rasters.close(); work.base.atlas.close(); mem::free(work); }
    work.metrics=line.measurements()!; work.x=x; work.y=y; work.height=line_height; work.scale=scale; work.font_size=original.size;
    float[5] metrics={work.metrics.width,work.metrics.height,work.metrics.baseline,work.metrics.ascent,work.metrics.descent};
    foreach (i,value : metrics) if (!math::is_finite(value) || (value<0 && (i!=0 || !original.stored))) return text::TEXT_FAILED~;
    float width=align_width.enabled ? align_width.width : work.metrics.width;
    if (original.stored)
    { work.aligned=x+(alignment==text::TextAlignment.START ? 0 : (width-work.metrics.width)/(alignment==text::TextAlignment.CENTER ? 2.0f : 1.0f)); }
    else { work.aligned=x+text::row_alignment_offset(work.metrics.width,width,alignment)!; }
    work.baseline=(line_height-work.metrics.ascent-work.metrics.descent)/2+work.metrics.ascent;
    work.underline_y=y+work.baseline+work.metrics.descent*0.618f;
    work.strike_y=y+((work.metrics.ascent*0.5f+work.baseline)*0.5f);
    float left=math::min(x,x+work.metrics.width); float right=math::max(x,x+work.metrics.width);
    if (alignment!=text::TextAlignment.START && original.length)
    { left=math::min(left,math::min(work.aligned,work.aligned+work.metrics.width)); right=math::max(right,math::max(work.aligned,work.aligned+work.metrics.width)); }
    Rect bounds={math::floor(left*scale),math::floor(y*scale),math::ceil(right*scale)-math::floor(left*scale),math::ceil((y+line_height)*scale)-math::floor(y*scale)};
    if (!prepared_styled_rect(bounds)) return text::INVALID_TEXT~;
    bool backgrounds=false;
    if (pass!=GlyphLinePaintPass.FOREGROUND) foreach (span : decorated.decorations.entries[:decorated.decorations.count]) if (span.has_background) backgrounds=true;
    if (foreground || backgrounds)
    {
        work.counts=line.shaped_counts()!;
        if (foreground && instances.len<work.counts.glyphs) return text::TEXT_FULL~;
        (void)line.copy_shaped_runs(0,work.base.runs[:work.counts.runs])!;
        (void)line.copy_shaped_glyphs(0,work.base.glyphs[:work.counts.glyphs])!;
        foreach (glyph : work.base.glyphs[:work.counts.glyphs])
        { if (!math::is_finite(glyph.position.x) || !math::is_finite(glyph.position.y)) return text::TEXT_FAILED~; }
    }
    if (backgrounds) prepared_styled_backgrounds(work,line,&decorated.decorations)!;
    if (foreground) prepared_styled_foreground(work,line,&decorated.decorations)!;
    if (operations.len<work.operation_count) return text::TEXT_FULL~;
    if (foreground)
    {
        // A separate stored run walk installs exact physical-font raster keys.
        uint ordinal=0;
        foreach (run : work.base.runs[:work.counts.runs])
        {
            for (uint i=run.first;i<run.first+run.count;i++)
            {
                text::ShapedGlyph glyph=work.base.glyphs[i];
                GlyphPaintPolicy paint=mode==text::GlyphRasterMode.EMOJI || ((prefer_emoji || mode==text::GlyphRasterMode.SUBPIXEL) && glyph.is_emoji) ? GlyphPaintPolicy.EMOJI : GlyphPaintPolicy.FOREGROUND;
                GlyphPlacement placement=work.base.placements[ordinal];
                if (paint==GlyphPaintPolicy.EMOJI) placement=glyph_placement(work.aligned+glyph.position.x,work.y+work.baseline+glyph.position.y,scale,paint)!;
                work.base.placements[ordinal]=placement; work.base.paints[ordinal]=paint;
                text::GlyphRasterOptions options=text::glyph_raster_options(run.font_size,scale);
                options.phase=placement.phase; options.mode=paint==GlyphPaintPolicy.EMOJI ? text::GlyphRasterMode.EMOJI : mode; options.palette=palette;
                work.base.resources[ordinal++]=text::stage_line_raster(original,&work.base.rasters,{run.font.index,glyph.id.value,options})!;
            }
        }
        text::stage_glyph_batch(&self.atlas,work.base.rasters.sources[:work.base.rasters.used],&work.base.atlas,&self.images)!;
        // All geometry, bounded output, native extraction and placement checks
        // succeeded. No callback or fallible operation follows publication.
        text::commit_glyph_batch(&self.atlas,&work.base.atlas);
        text::commit_line_rasters(original,&work.base.rasters);
        for (uint i=0;i<work.instance_count;i++)
        {
            uint index=work.base.atlas.indices[work.base.resources[i]];
            work.instances[i].instance={{self.atlas.glyphs.identity,self.atlas.glyphs.epoch,index},work.base.placements[i],work.base.paints[i]};
        }
    }
    foreach (i,value : work.instances[:work.instance_count]) instances[i]=value;
    foreach (i,value : work.operations[:work.operation_count]) operations[i]=value;
    return {work.metrics,bounds,work.instance_count,work.operation_count};
}
