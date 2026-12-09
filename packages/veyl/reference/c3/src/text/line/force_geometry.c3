// Original C3 projected scalar/cluster advance geometry. Upstream force-width
// adjusts glyphs only; these editing semantics are deliberately an extension.
module text;
import std::math;
fn Caret? force_caret(TextLineData* data,uint offset,CaretAffinity affinity) @private
{
    ForceLineData* force=data.forced;
    if (!force.count) return force.empty;
    if (affinity==CaretAffinity.UPSTREAM && offset)
    { foreach (scalar : force.scalars[:force.count]) if (scalar.end==offset) return scalar.trailing; }
    foreach (scalar : force.scalars[:force.count]) if (scalar.start==offset) return scalar.leading;
    if (offset==data.length) return force.scalars[force.count-1].trailing;
    return INVALID_TEXT~;
}
fn TextHit force_hit(TextLineData* data,float x,float y) @private
{
    ForceLineData* force=data.forced; TextHit result; double best=double::max;
    foreach (scalar : force.scalars[:force.count])
    {
        float left=math::min(scalar.leading.x,scalar.trailing.x); float right=math::max(scalar.leading.x,scalar.trailing.x);
        if (x>=left && x<right && y>=scalar.leading.y && y<scalar.leading.y+scalar.leading.height) result.inside=true;
        for (uint edge=0;edge<2;edge++)
        {
            Caret caret=edge ? scalar.trailing : scalar.leading; uint offset=edge ? scalar.end : scalar.start;
            double distance=math::abs((double)x-(double)caret.x);
            if (distance<best || (distance==best && (offset<result.offset || (offset==result.offset && !edge))))
            { best=distance; result.offset=offset; result.trailing=edge!=0; }
        }
    }
    return result;
}
fn Regions? force_regions(TextLineData* data,uint start,uint end) @private
{
    Regions result; if (start==end) return result;
    text::geometry::Rect[] staged=mem::new_array(text::geometry::Rect,(sz)data.forced.count); defer mem::free(staged);
    uint count=0;
    foreach (scalar : data.forced.scalars[:data.forced.count])
    {
        if (scalar.end<=start || scalar.start>=end) continue;
        float left=math::min(scalar.leading.x,scalar.trailing.x); float right=math::max(scalar.leading.x,scalar.trailing.x);
        if (left==right) continue;
        staged[count++]={left,scalar.leading.y,right-left,scalar.leading.height};
    }
    // Stable visual order and union overlapping/touching same-height intervals.
    for (uint i=1;i<count;i++)
    {
        text::geometry::Rect selected=staged[i]; uint j=i;
        while (j && staged[j-1].x>selected.x) { staged[j]=staged[j-1]; j--; }
        staged[j]=selected;
    }
    foreach (rectangle : staged[:count])
    {
        if (result.count)
        {
            text::geometry::Rect* previous=&result.storage[result.count-1];
            if (previous.y==rectangle.y && previous.height==rectangle.height && rectangle.x<=previous.x+previous.width)
            { previous.width=math::max(previous.x+previous.width,rectangle.x+rectangle.width)-previous.x; continue; }
        }
        if (result.count==result.storage.len) return TEXT_FULL~;
        result.storage[result.count++]=rectangle;
    }
    return result;
}
