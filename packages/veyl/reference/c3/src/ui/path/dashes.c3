module ui::path;
import std::math;
const DASH_INPUT_LIMIT=32;
const DASH_PATTERN_LIMIT=64;
fn bool valid_dashes(DashPattern pattern) @private
{
    if(pattern.count>DASH_PATTERN_LIMIT || pattern.count%2)return false;
    if(!pattern.count)return true;
    bool positive=false;
    foreach(value:pattern.values[:pattern.count])
    {
        if(!math::is_finite(value) || value<0 || value>COORDINATE_LIMIT)return false;
        positive=positive || value>0;
    }
    return positive;
}
// Copies the pattern, repeating odd input once like pinned GPUI. Empty clears;
// malformed/all-zero values reject atomically rather than entering source's
// unbounded zero-progress loop. Lengths are measured after the affine transform;
// phase continues across subpaths and caps apply to each visible dash segment.
fn void? Builder.dash_array(&self,float[] lengths)
{
    if(lengths.len>DASH_INPUT_LIMIT)return CAPACITY~;
    DashPattern staged={.count=(uint)(lengths.len*(lengths.len%2?2:1))};
    foreach(i,value:lengths)staged.values[i]=value;
    if(lengths.len%2)foreach(i,value:lengths)staged.values[lengths.len+i]=value;
    if(!valid_dashes(staged))return INVALID_PATH~;
    self.options.dashes=staged;
}
