// Separate atomic line upload and paint transactions. Copied instances retain
// no line/font/native owner. Coordinates enter as logical line-top positions;
// output placements/Scene clips are device pixels, with phase already baked.
module ui;
import text @public, gpu, std::math;
struct GlyphInstance { text::GlyphSprite sprite; GlyphPlacement placement; GlyphPaintPolicy paint; }
struct GlyphLineInfo { text::LineMeasurements measurements; uint instances; }
struct GlyphLineWork @private
{
    text::ShapedGlyph[text::SHAPED_GLYPH_LIMIT] glyphs;
    text::ShapedRun[text::SHAPED_RUN_LIMIT] runs;
    GlyphPlacement[text::SHAPED_GLYPH_LIMIT] placements;
    GlyphPaintPolicy[text::SHAPED_GLYPH_LIMIT] paints;
    uint[text::SHAPED_GLYPH_LIMIT] resources;
    bool[text::SHAPED_GLYPH_LIMIT] covered;
    text::LineRasterWork rasters;
    text::GlyphAtlasBatch atlas;
}
fn GlyphLineInfo? Scene.prepare_line_glyphs(&self,text::TextLine line,GlyphInstance[] output,float x,float y,float scale=1,text::GlyphRasterMode mode=text::GlyphRasterMode.OUTLINE,uint palette=0,bool prefer_emoji=false) @noinline
{
    text::TextLineData* data=text::line_resource(line)!;
    text::glyph_atlas_ok(&self.atlas)!;
    // Validate even an empty line; conversion also rejects overflowing scale.
    (void)glyph_placement(x,y,scale)!;
    if ((uint)mode>3 || palette>65535) return text::INVALID_TEXT~;
    text::ShapedCounts counts=line.shaped_counts()!;
    if (output.len<counts.glyphs) return text::TEXT_FULL~;
    GlyphLineWork* work=mem::new(GlyphLineWork); defer { work.rasters.close(); work.atlas.close(); mem::free(work); }
    (void)line.copy_shaped_glyphs(0,work.glyphs[:counts.glyphs])!;
    (void)line.copy_shaped_runs(0,work.runs[:counts.runs])!;
    text::LineMeasurements metrics=line.measurements()!;
    foreach (run : work.runs[:counts.runs])
    {
        for (uint i=run.first;i<run.first+run.count;i++)
        {
            if (work.covered[i]) return text::TEXT_FAILED~;
            work.covered[i]=true;
            text::ShapedGlyph glyph=work.glyphs[i];
            GlyphPaintPolicy paint=mode==text::GlyphRasterMode.EMOJI || ((prefer_emoji || mode==text::GlyphRasterMode.SUBPIXEL) && glyph.is_emoji) ? GlyphPaintPolicy.EMOJI : GlyphPaintPolicy.FOREGROUND;
            GlyphPlacement placement=glyph_placement(x+glyph.position.x,y+metrics.baseline+glyph.position.y,scale,paint)!;
            text::GlyphRasterOptions options=text::glyph_raster_options(run.font_size,scale);
            options.phase=placement.phase; options.mode=paint==GlyphPaintPolicy.EMOJI ? text::GlyphRasterMode.EMOJI : mode; options.palette=palette;
            work.placements[i]=placement;
            work.paints[i]=paint;
            work.resources[i]=text::stage_line_raster(data,&work.rasters,{run.font.index,glyph.id.value,options})!;
        }
    }
    foreach (present : work.covered[:counts.glyphs]) if (!present) return text::TEXT_FAILED~;
    text::stage_glyph_batch(&self.atlas,work.rasters.sources[:work.rasters.used],&work.atlas,&self.images)!;
    // Every native extraction/key/phase/shelf/capacity check has completed.
    // There is no callback or fallible operation in this publication sequence.
    text::commit_glyph_batch(&self.atlas,&work.atlas);
    text::commit_line_rasters(data,&work.rasters);
    for (uint i=0;i<counts.glyphs;i++)
    {
        uint index=work.atlas.indices[work.resources[i]];
        output[i]={{self.atlas.glyphs.identity,self.atlas.glyphs.epoch,index},work.placements[i],work.paints[i]};
    }
    return {metrics,counts.glyphs};
}
fn void? Scene.glyph_line(&self,GlyphInstance[] instances,Color foreground,float opacity=1,text::SubpixelSettings settings={.contrast=1}) @noinline
{
    if (instances.len>text::SHAPED_GLYPH_LIMIT) return text::TEXT_FULL~;
    if (self.count<0 || self.count>self.quads.len) return SCENE_FULL~;
    if (!foreground.bounded() || !math::is_finite(opacity) || opacity<0 || opacity>1) return INVALID_RECT~;
    gpu::Quad[] staged=mem::new_array(gpu::Quad,self.quads.len-self.count); defer mem::free(staged);
    GlyphPaintBatch* batch=mem::new(GlyphPaintBatch); defer { batch.close(); mem::free(batch); }
    batch.bytes=staged.len*gpu::Quad::size+GlyphPaintBatch::size;
    sz count=0;
    foreach (instance : instances) stage_glyph_sprite(self,instance.sprite,instance.placement,foreground,opacity,staged,&count,settings,instance.paint,batch)!;
    commit_glyph_paint(batch);
    foreach (i,quad : staged[:count]) { self.quads[self.count+i]=quad; self.device_quads[self.count+i]=true; }
    self.count+=count;
}
