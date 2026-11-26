// Row-origin/index projection follows selected GPUI WrappedLineLayout geometry,
// Zed Industries, Apache-2.0. Native UTF8 intracluster queries, explicit affinity
// and copied bounded selection regions are original C3 integration policy.
module text;
import std::math;
enum CaretAffinity : uint { UPSTREAM, DOWNSTREAM }
struct WrappedGeometry @private { WrappedLineData* wrapped; TextLineData* original; float height,width; }
fn WrappedGeometry? wrapped_geometry(WrappedLine line,TextAlignment alignment) @private
{
    WrappedLineData* wrapped=wrapped_line_resource(line)!;
    TextLineData* original=line_resource(wrapped.original)!;
    float height=original.snapshot.height;
    float width=wrapped.options.enabled ? wrapped.options.width : original.snapshot.width;
    if (!wrapped.plan.count || wrapped.plan.count>WRAP_ROW_LIMIT || !math::is_finite(height) || height<=0) return TEXT_FAILED~;
    (void)row_alignment_offset(0,width,alignment)!;
    return {wrapped,original,height,width};
}
fn uint? wrapped_cluster_row(WrappedGeometry* data,uint cluster) @private
{
    foreach (i,row : data.wrapped.plan.rows[:data.wrapped.plan.count])
    {
        for (uint j=row.first;j<row.last;j++)
        { if (data.original.snapshot.visual[j]==cluster) return (uint)i; }
    }
    return TEXT_FAILED~;
}
fn Caret? WrappedLine.caret(self,uint offset,CaretAffinity affinity=CaretAffinity.UPSTREAM,TextAlignment alignment=TextAlignment.START)
{
    WrappedGeometry data=wrapped_geometry(self,alignment)!;
    if ((uint)affinity>(uint)CaretAffinity.DOWNSTREAM) return INVALID_TEXT~;
    Caret result=data.wrapped.original.caret(offset)!;
    ShapedLine* source=&data.original.snapshot;
    if (!source.count)
    { result.x=row_alignment_offset(0,data.width,alignment)!; return result; }
    uint selected=uint::max;
    foreach (i,cluster : source.clusters[:source.count])
    {
        bool contains=affinity==CaretAffinity.UPSTREAM ? offset>cluster.start && offset<=cluster.end : offset>=cluster.start && offset<cluster.end;
        if (contains) { selected=(uint)i; break; }
    }
    if (selected==uint::max) selected=offset ? source.count-1 : 0;
    uint row_index=wrapped_cluster_row(&data,selected)!;
    WrapRow row=data.wrapped.plan.rows[row_index];
    ShapedCluster cluster=source.clusters[selected];
    if (offset==cluster.start) result.x=cluster.rtl ? cluster.x+cluster.width : cluster.x;
    if (offset==cluster.end) result.x=cluster.rtl ? cluster.x : cluster.x+cluster.width;
    result.x+=row_alignment_offset(row.width,data.width,alignment)!-row.origin;
    result.y+=(float)row_index*data.height;
    if (!math::is_finite(result.x) || !math::is_finite(result.y)) return TEXT_FAILED~;
    return result;
}
fn TextHit wrapped_edge(WrappedGeometry* data,WrapRow row,bool right) @private
{
    if (row.first==row.last) return {};
    uint visual=right ? row.last-1 : row.first;
    ShapedCluster cluster=data.original.snapshot.clusters[data.original.snapshot.visual[visual]];
    bool trailing=right ? !cluster.rtl : cluster.rtl;
    return {trailing ? cluster.end : cluster.start,false,trailing};
}
fn TextHit? WrappedLine.hit_text(self,float x,float y,TextAlignment alignment=TextAlignment.START)
{
    WrappedGeometry data=wrapped_geometry(self,alignment)!;
    if (!math::is_finite(x) || !math::is_finite(y)) return INVALID_TEXT~;
    float total=data.height*(float)data.wrapped.plan.count;
    uint row_index;
    // Compare the exact same float row origins used by paint. Division/cast can
    // round a point immediately before a fractional boundary into the next row.
    for (uint i=1;i<data.wrapped.plan.count;i++)
    { if (y<(float)i*data.height) break; row_index=i; }
    WrapRow row=data.wrapped.plan.rows[row_index];
    float column=x-row_alignment_offset(row.width,data.width,alignment)!;
    if (column<0) return wrapped_edge(&data,row,false);
    if (column>=row.width) return wrapped_edge(&data,row,true);
    TextHit result=data.wrapped.original.hit_text(column+row.origin,data.height/2)!;
    result.inside=result.inside && y>=0 && y<total;
    return result;
}
fn Regions? WrappedLine.selection_regions(self,uint start,uint end,TextAlignment alignment=TextAlignment.START)
{
    WrappedGeometry data=wrapped_geometry(self,alignment)!;
    Regions original=data.wrapped.original.selection_regions(start,end)!; Regions result;
    foreach (i,row : data.wrapped.plan.rows[:data.wrapped.plan.count])
    {
        float shift=row_alignment_offset(row.width,data.width,alignment)!;
        foreach (region : original.storage[:original.count])
        {
            if (!math::is_finite(region.x+region.width)) return TEXT_FAILED~;
            float left=math::max(region.x,row.origin); float right=math::min(region.x+region.width,row.origin+row.width);
            if (right<=left) continue;
            if (result.count==result.storage.len) return TEXT_FULL~;
            result.storage[result.count++]={left-row.origin+shift,region.y+(float)i*data.height,right-left,region.height};
        }
    }
    return result;
}
