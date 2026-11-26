// Original row/source intersection over a whole-line native layout.
module text;
import text::backend @public, text::geometry, std::math;
fn void? append_row_regions(backend::Layout* layout,String value,uint start,uint end,float dx,float y,float height,geometry::Regions* output) @private
{
    geometry::Regions native;
    if (!layout.regions(value,start,end,&native) || native.count>native.storage.len) return TEXT_FAILED~;
    foreach (region : native.storage[:native.count])
    {
        if (!math::is_finite(region.x) || !math::is_finite(region.y) || !math::is_finite(region.width) || !math::is_finite(region.height) || region.width<0 || region.height<0 || !math::is_finite(region.x+region.width) || !math::is_finite(region.y+region.height)) return TEXT_FAILED~;
        if (output.count==output.storage.len) return TEXT_FULL~;
        output.storage[output.count++]={region.x+dx,y,region.width,height};
    }
}
fn geometry::Regions? wrapped_regions(backend::Layout* layout,String value,ShapedLine* line,WrapRow row,uint start,uint end,float shift,float y) @private
{
    if (start>end || end>value.len || row.first>row.last || row.last>line.count) return INVALID_TEXT~;
    bool[MAX_TEXT] included;
    for (uint i=row.first;i<row.last;i++) included[line.visual[i]]=true;
    geometry::Regions result;
    uint first=0; uint last=0; bool active=false;
    foreach (i,cluster : line.clusters[:line.count])
    {
        // GPUI ignores style runs that apply only to a partial glyph. Native
        // hit ranges can assign a ligature's advance to its trailing character;
        // select by the leading shaped source index instead, then query it whole.
        if (!included[i] || cluster.start<start || cluster.start>=end) continue;
        uint a=cluster.start; uint b=cluster.end;
        if (active && a==last) { last=b; continue; }
        if (active) append_row_regions(layout,value,first,last,shift-row.origin,y,line.height,&result)!;
        first=a; last=b; active=true;
    }
    if (active) append_row_regions(layout,value,first,last,shift-row.origin,y,line.height,&result)!;
    return result;
}
