// Copied retained shaping views. Selected GPUI glyph/run contracts:
// Zed Industries, Apache-2.0; explicit C3 lifetime checks are original.
module text;
import text::backend @public, text::unicode, std::math;
fn ShapedCounts? line_shaped_counts(TextLineData* data) @private
{
    if (data.stored) return {data.stored.fonts,(uint)data.stored.runs.len,(uint)data.stored.glyphs.len};
    ShapedCounts result;
    backend::ShapeResult status=data.layout.shaped_counts((String)data.storage[:data.length],&result);
    if (status==backend::ShapeResult.FULL) return TEXT_FULL~;
    if (status!=backend::ShapeResult.OK) return TEXT_FAILED~;
    if (result.fonts>SHAPED_FONT_LIMIT || result.runs>SHAPED_RUN_LIMIT || result.glyphs>SHAPED_GLYPH_LIMIT) return TEXT_FULL~;
    if ((result.glyphs && (!result.fonts || !result.runs)) || (result.runs && !result.fonts)) return TEXT_FAILED~;
    return result;
}
fn ShapedCounts? TextLine.shaped_counts(self) => line_shaped_counts(line_resource(self)!);
fn bool valid_shape_run(backend::ShapeRun run,ShapedCounts counts) @private
{
    return run.font<counts.fonts && run.first<=counts.glyphs && run.count<=counts.glyphs-run.first &&
        math::is_finite(run.font_size) && run.font_size>0 && run.font_size<=1000000;
}
fn uint? TextLine.copy_shaped_runs(self,uint start,ShapedRun[] output)
{
    TextLineData* data=line_resource(self)!; ShapedCounts counts=line_shaped_counts(data)!;
    if (start>counts.runs) return INVALID_TEXT~;
    uint count=(uint)math::min(output.len,(sz)(counts.runs-start));
    backend::ShapeRun[] source=data.stored ? data.stored.runs : data.layout.shaped_runs();
    if (source.len!=counts.runs) return TEXT_FAILED~;
    if (!count) return 0;
    foreach (run : source[start:count]) if (!valid_shape_run(run,counts)) return TEXT_FAILED~;
    WeakTextLine weak=self.downgrade()!;
    foreach (i,run : source[start:count]) output[i]={{weak,run.font},run.first,run.count,run.font_size,run.rtl,run.color_font};
    return count;
}
fn uint? copy_line_original_glyphs(TextLineData* data,uint start,ShapedGlyph[] output) @private
{
    ShapedCounts counts=line_shaped_counts(data)!;
    if (start>counts.glyphs) return INVALID_TEXT~;
    uint count=(uint)math::min(output.len,(sz)(counts.glyphs-start));
    ShapedGlyph[] source=data.stored ? data.stored.glyphs : data.layout.shaped_glyphs();
    if (source.len!=counts.glyphs) return TEXT_FAILED~;
    if (!count) return 0;
    foreach (glyph : source[start:count])
    {
        if (!math::is_finite(glyph.position.x) || !math::is_finite(glyph.position.y) || glyph.index>=data.length) return TEXT_FAILED~;
        if ((data.storage[glyph.index]&0xc0)==0x80) return TEXT_FAILED~;
    }
    backend::ShapeRun[] runs=data.stored ? data.stored.runs : data.layout.shaped_runs();
    if (runs.len!=counts.runs) return TEXT_FAILED~;
    uint[SHAPED_FONT_LIMIT] glyph_limits;
    bool[SHAPED_GLYPH_LIMIT] covered;
    foreach (run : runs)
    {
        if (run.first>counts.glyphs || run.count>counts.glyphs-run.first) return TEXT_FAILED~;
        uint first=math::max(start,run.first); uint end=math::min(start+count,run.first+run.count);
        if (first>=end) continue;
        if (!valid_shape_run(run,counts)) return TEXT_FAILED~;
        if (!glyph_limits[run.font]) glyph_limits[run.font]=line_shaped_font(data,run.font)!.glyph_count;
        for (uint i=first;i<end;i++)
        {
            if (covered[i-start] || source[i].id.value>=glyph_limits[run.font]) return TEXT_FAILED~;
            covered[i-start]=true;
        }
    }
    foreach (present : covered[:count]) if (!present) return TEXT_FAILED~;
    foreach (i,glyph : source[start:count]) output[i]=glyph;
    return count;
}
// Original retained physical origins, unaffected by a force-width overlay.
fn uint? TextLine.copy_original_shaped_glyphs(self,uint start,ShapedGlyph[] output)
{ TextLineData* data=line_resource(self)!; if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~; return copy_line_original_glyphs(data,start,output); }
// Effective origins. The native capture itself is never rewritten.
fn uint? TextLine.copy_shaped_glyphs(self,uint start,ShapedGlyph[] output)
{
    TextLineData* data=line_resource(self)!;
    uint count=copy_line_original_glyphs(data,start,output)!;
    if (data.forced) foreach (i,&glyph : output[:count]) *glyph=data.forced.glyphs[start+i];
    return count;
}
fn TextLineData*? shaped_font_resource(TextLine line,ShapedFontId font) @private
{
    TextLineData* data=line_resource(line)!;
    WeakTextLine weak=line.downgrade()!;
    if (font.line.system!=weak.system || font.line.token.registry!=weak.token.registry ||
        font.line.token.registry_identity!=weak.token.registry_identity || font.line.token.slot!=weak.token.slot ||
        font.line.token.generation!=weak.token.generation) return STALE_SHAPED_FONT~;
    return data;
}
fn LineFontInfo? line_shaped_font(TextLineData* data,uint index) @private
{
    ShapedCounts counts=line_shaped_counts(data)!;
    if (index>=counts.fonts) return STALE_SHAPED_FONT~;
    LineFontInfo result;
    if (!data.layout.shaped_font_info(index,&result) || !valid_metrics(result.metrics) || !result.glyph_count ||
        result.glyph_count>65536 || !result.weight || result.weight>999 || result.slant<Slant.NORMAL || result.slant>Slant.ITALIC ||
        result.stretch<Stretch.ULTRA_CONDENSED || result.stretch>Stretch.ULTRA_EXPANDED) return TEXT_FAILED~;
    return result;
}
fn LineFontInfo? TextLine.shaped_font(self,ShapedFontId font)
{ return line_shaped_font(shaped_font_resource(self,font)!,font.index); }
fn uint? TextLine.copy_shaped_font_family(self,ShapedFontId font,char[] output)
{
    TextLineData* data=shaped_font_resource(self,font)!; (void)line_shaped_font(data,font.index)!;
    char[512] scratch; uint length=data.layout.shaped_font_family(font.index,scratch[..]);
    if (!length || length>511 || !unicode::single_line((String)scratch[:length])) return TEXT_FAILED~;
    foreach (byte : scratch[:length]) if (!byte) return TEXT_FAILED~;
    if (output.len<length) return TEXT_FULL~;
    foreach (i,byte : scratch[:length]) output[i]=byte;
    return length;
}
fn GlyphMeasurements? TextLine.shaped_glyph_metrics(self,ShapedFontId font,ShapedGlyphId glyph,float pixels)
{
    TextLineData* data=shaped_font_resource(self,font)!;
    if (!math::is_finite(pixels) || pixels<=0 || pixels>1000000) return INVALID_TEXT~;
    LineFontInfo info=line_shaped_font(data,font.index)!;
    if (glyph.value>=info.glyph_count) return INVALID_GLYPH_ID~;
    GlyphMeasurements result;
    if (!data.layout.shaped_glyph_metrics(font.index,glyph.value,&result) || !valid_glyph(result,glyph.value)) return TEXT_FAILED~;
    double factor=(double)pixels/(double)info.metrics.units_per_em;
    result.advance_x=(float)((double)result.advance_x*factor); result.advance_y=(float)((double)result.advance_y*factor);
    result.bounds={(float)((double)result.bounds.x*factor),(float)((double)result.bounds.y*factor),(float)((double)result.bounds.width*factor),(float)((double)result.bounds.height*factor)};
    if (!valid_glyph(result,glyph.value)) return TEXT_FAILED~;
    return result;
}
