module text;
import text::backend @public, text::geometry, std::math;
fn Run? Atlas.measure_styled(&self,String value,float size,TextRun[] runs,LineOptions options={})
{
    geometry_admission(self,value,size)!; options=options.canonical()!; TextRuns selected=text_runs(value,runs)!;
    backend::Layout layout; defer layout.close();
    if (!layout.open_styled(value,size,selected)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    return {.width=layout.metrics.trailing_width,.height=layout.metrics.height};
}
fn Caret? Atlas.caret_styled(&self,String value,float size,uint offset,TextRun[] runs,LineOptions options={})
{
    geometry_admission(self,value,size)!; options=options.canonical()!; TextRuns selected=text_runs(value,runs)!;
    backend::Layout layout; defer layout.close();
    if (!layout.open_styled(value,size,selected)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    Caret result; if (!layout.caret(value,offset,&result)) return INVALID_TEXT~;
    if (!math::is_finite(result.x) || !math::is_finite(result.y) || !math::is_finite(result.height) || result.height<=0) return TEXT_FAILED~;
    return result;
}
fn TextHit? Atlas.hit_styled(&self,String value,float size,float x,float y,TextRun[] runs,LineOptions options={})
{
    geometry_admission(self,value,size)!; options=options.canonical()!; TextRuns selected=text_runs(value,runs)!;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_TEXT~;
    backend::Layout layout; defer layout.close();
    if (!layout.open_styled(value,size,selected)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    TextHit result; if (!layout.hit(value,x,y,&result)) return TEXT_FAILED~; return result;
}
fn Regions? Atlas.selection_styled(&self,String value,float size,uint start,uint end,TextRun[] runs,LineOptions options={})
{
    geometry_admission(self,value,size)!; options=options.canonical()!; TextRuns selected=text_runs(value,runs)!;
    if (start>end) return INVALID_TEXT~;
    backend::Layout layout; defer layout.close();
    if (!layout.open_styled(value,size,selected)) return TEXT_FAILED~;
    if (!layout.configure(value,options)) return TEXT_FAILED~;
    Regions result; if (!layout.regions(value,start,end,&result) || result.count>result.storage.len) return INVALID_TEXT~;
    foreach (region : result.storage[:result.count])
    {
        if (!math::is_finite(region.x) || !math::is_finite(region.y) || !math::is_finite(region.width) || !math::is_finite(region.height) || region.width<0 || region.height<0) return TEXT_FAILED~;
    }
    return result;
}
