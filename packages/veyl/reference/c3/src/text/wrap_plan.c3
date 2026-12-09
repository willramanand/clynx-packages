// Greedy boundary selection adapted from GPUI LineLayout::compute_wrap_boundaries,
// pinned in docs/port-map.md. Copyright Zed Industries, Apache-2.0.
// Original copied cluster/row representation; paragraph painting is separate.
module text;
import std::math;
const WRAP_ROW_LIMIT=64;
struct WrapRow { uint first,last; float origin,width; }
struct WrapPlan { WrapRow[WRAP_ROW_LIMIT] rows; uint count; bool clamped; }
fn WrapPlan? ShapedLine.wrap_plan(&self,float width,uint max_lines=0)
{
    if (!math::is_finite(width) || width<0 || width>1000000 || max_lines>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    self.validate()!;
    ShapedLine* line=self;
    LineBreaks opportunities=line_breaks((String)line.storage[:line.length])!;
    uint[MAX_TEXT+1] breaks; uint break_count=0;
    foreach (offset : opportunities.offsets[:opportunities.count])
    {
        // A Unicode opportunity inside a ligature/combined cluster is unusable.
        foreach (cluster : line.clusters[:line.count])
        { if (offset==cluster.start) { breaks[break_count++]=offset; break; } }
    }
    WrapPlan result; uint first=0; float origin=0;
    bool segment_set=false; uint segment_start=0; uint segment_end=0;
    bool candidate_set=false; uint candidate=0; float candidate_x=0;
    for (uint i=0;i<line.count;i++)
    {
        ShapedCluster cluster=line.clusters[line.visual[i]];
        uint index=cluster.start; float x=cluster.x;
        if (line.storage[index]!=' ' && (!segment_set || index<segment_start || index>=segment_end))
        {
            uint segment=0;
            while (segment<break_count && breaks[segment]<=index) segment++;
            if (segment_set) { candidate_set=true; candidate=i; candidate_x=x; }
            segment_start=segment ? breaks[segment-1] : 0;
            segment_end=segment<break_count ? breaks[segment] : line.length;
            segment_set=true;
        }
        float next=i+1<line.count ? line.clusters[line.visual[i+1]].x : line.width;
        if (next-origin>width && i>first)
        {
            if (max_lines && result.count>=max_lines-1) { result.clamped=true; break; }
            if (result.count>=WRAP_ROW_LIMIT-1) return TEXT_FULL~;
            uint boundary=candidate_set ? candidate : i;
            float boundary_x=candidate_set ? candidate_x : x;
            if (boundary<=first || boundary_x<origin) return TEXT_FAILED~;
            result.rows[result.count++]={first,boundary,origin,boundary_x-origin};
            first=boundary; origin=boundary_x; candidate_set=false;
        }
    }
    if (line.width<origin) return TEXT_FAILED~;
    result.rows[result.count++]={first,line.count,origin,line.width-origin};
    return result;
}
