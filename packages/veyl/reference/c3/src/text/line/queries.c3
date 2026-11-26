module text;
import text::unicode, std::math;
// Logical layout length may differ from copy_text()'s unchanged source bytes.
fn uint? TextLine.length(self)
{ TextLineData* data=line_resource(self)!; return data.adjusted_length ? data.reported_length : data.length; }
fn LineMeasurements? TextLine.measurements(self)
{
    TextLineData* data=line_resource(self)!;
    return {data.layout.metrics.trailing_width,data.layout.metrics.height,data.layout.metrics.baseline,data.layout.ascent,data.layout.descent};
}
fn uint? TextLine.copy_text(self,char[] output)
{
    TextLineData* data=line_resource(self)!;
    if (output.len<data.length) return TEXT_FULL~;
    foreach (i,byte : data.storage[:data.length]) output[i]=byte;
    return data.length;
}
fn Font? TextLine.primary_font(self) => line_resource(self)!.primary;
fn float? TextLine.font_size(self) => line_resource(self)!.size;
fn FontRuns? TextLine.fonts(self) => line_resource(self)!.fonts;
// RAW original native cluster geometry, even for a forced line. Use
// positioned_snapshot() for the C3 projected advance geometry.
fn ShapedLine? TextLine.snapshot(self)
{ TextLineData* data=line_resource(self)!; if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~; return data.snapshot; }
fn WrapPlan? TextLine.wrap_plan(self,float width,uint max_lines=0)
{ TextLineData* data=line_resource(self)!; if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~; if (data.force_option.enabled) return FORCE_WIDTH_UNSUPPORTED~; return data.snapshot.wrap_plan(width,max_lines); }
// Affinity distinguishes projected force-width cluster edges. An unforced
// line keeps its original native single-caret behavior for either affinity.
fn Caret? TextLine.caret(self,uint offset,CaretAffinity affinity=CaretAffinity.DOWNSTREAM)
{
    TextLineData* data=line_resource(self)!; String value=(String)data.storage[:data.length];
    if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~;
    if (catch unicode::utf16_offset(value,offset)) return INVALID_TEXT~;
    if ((uint)affinity>1) return INVALID_TEXT~;
    if (data.forced) return force_caret(data,offset,affinity);
    Caret result;
    if (!data.layout.caret(value,offset,&result)) return TEXT_FAILED~;
    if (!math::is_finite(result.x) || !math::is_finite(result.y) || !math::is_finite(result.height) || result.height<=0) return TEXT_FAILED~;
    return result;
}
fn TextHit? TextLine.hit_text(self,float x,float y)
{
    TextLineData* data=line_resource(self)!;
    if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_TEXT~;
    if (data.forced) return force_hit(data,x,y);
    TextHit result;
    if (!data.layout.hit((String)data.storage[:data.length],x,y,&result)) return TEXT_FAILED~;
    if (catch unicode::utf16_offset((String)data.storage[:data.length],result.offset)) return TEXT_FAILED~;
    return result;
}
fn Regions? TextLine.selection_regions(self,uint start,uint end)
{
    TextLineData* data=line_resource(self)!; String value=(String)data.storage[:data.length];
    if (data.stored) return STORED_LINE_GEOMETRY_UNAVAILABLE~;
    if (start>end) return INVALID_TEXT~;
    if (catch unicode::utf16_offset(value,start)) return INVALID_TEXT~;
    if (catch unicode::utf16_offset(value,end)) return INVALID_TEXT~;
    if (data.forced) return force_regions(data,start,end);
    Regions result;
    if (!data.layout.regions(value,start,end,&result) || result.count>result.storage.len) return TEXT_FAILED~;
    foreach (region : result.storage[:result.count])
    {
        if (!math::is_finite(region.x) || !math::is_finite(region.y) || !math::is_finite(region.width) ||
            !math::is_finite(region.height) || region.width<0 || region.height<0) return TEXT_FAILED~;
    }
    return result;
}
