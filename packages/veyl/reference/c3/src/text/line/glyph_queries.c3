// Stored-glyph query algorithms adapt pinned GPUI LineLayout, Zed Industries,
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0. Checked C3 owners,
// explicit found values and finite-X admission are original integration policy.
module text;
import std::math;
struct LineIndexResult { uint index; bool found; }
struct LineFontResult { ShapedFontId font; bool found; }
struct GlyphQueryData @private
{
    ShapedRun[SHAPED_RUN_LIMIT] runs;
    ShapedGlyph[SHAPED_GLYPH_LIMIT] glyphs;
    ShapedCounts counts; float width; uint length;
}
fn void? glyph_query_data(TextLine line,GlyphQueryData* work) @private
{
    TextLineData* data=line_resource(line)!;
    work.width=data.layout.metrics.trailing_width; work.length=line.length()!;
    if (!math::is_finite(work.width) || (!data.stored && work.width<0)) return TEXT_FAILED~;
    work.counts=line.shaped_counts()!;
    // Existing copies validate physical faces, glyph ranges, full nonoverlapping
    // run coverage, scalar-leading source indices and original positions.
    (void)line.copy_shaped_runs(0,work.runs[:work.counts.runs])!;
    (void)line.copy_shaped_glyphs(0,work.glyphs[:work.counts.glyphs])!;
    // A forced line substitutes effective positions after original validation.
    foreach (glyph : work.glyphs[:work.counts.glyphs])
    {
        if (!math::is_finite(glyph.position.x) || !math::is_finite(glyph.position.y)) return TEXT_FAILED~;
    }
}
fn LineIndexResult? TextLine.index_for_x(self,float x) @noinline
{
    (void)line_resource(self)!;
    if (!math::is_finite(x)) return INVALID_TEXT~;
    GlyphQueryData* data=mem::new(GlyphQueryData); defer mem::free(data);
    glyph_query_data(self,data)!;
    if (x>=data.width) return {};
    for (uint r=data.counts.runs;r>0;r--)
    {
        ShapedRun run=data.runs[r-1];
        for (uint i=run.first+run.count;i>run.first;i--)
        {
            ShapedGlyph glyph=data.glyphs[i-1];
            if (glyph.position.x<=x) return {glyph.index,true};
        }
    }
    return {0,true};
}
fn uint? TextLine.closest_index_for_x(self,float x) @noinline
{
    (void)line_resource(self)!;
    if (!math::is_finite(x)) return INVALID_TEXT~;
    GlyphQueryData* data=mem::new(GlyphQueryData); defer mem::free(data);
    glyph_query_data(self,data)!;
    uint previous_index=0; float previous_x=0;
    foreach (run : data.runs[:data.counts.runs])
    {
        for (uint i=run.first;i<run.first+run.count;i++)
        {
            ShapedGlyph glyph=data.glyphs[i];
            if (glyph.position.x>=x)
            { return glyph.position.x-x<x-previous_x ? glyph.index : previous_index; }
            previous_index=glyph.index; previous_x=glyph.position.x;
        }
    }
    if (data.length==1) return x>data.width/2 ? 1 : 0;
    return data.length;
}
fn float? TextLine.x_for_index(self,uint byte_index) @noinline
{
    GlyphQueryData* data=mem::new(GlyphQueryData); defer mem::free(data);
    glyph_query_data(self,data)!;
    foreach (run : data.runs[:data.counts.runs])
    {
        for (uint i=run.first;i<run.first+run.count;i++)
        { if (data.glyphs[i].index>=byte_index) return data.glyphs[i].position.x; }
    }
    return data.width;
}
fn LineFontResult? TextLine.font_id_for_index(self,uint byte_index) @noinline
{
    GlyphQueryData* data=mem::new(GlyphQueryData); defer mem::free(data);
    glyph_query_data(self,data)!;
    foreach (run : data.runs[:data.counts.runs])
    {
        for (uint i=run.first;i<run.first+run.count;i++)
        { if (data.glyphs[i].index>=byte_index) return {run.font,true}; }
    }
    return {};
}
