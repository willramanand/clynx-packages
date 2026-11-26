// Pinned scalar truncation intentionally differs from grapheme-safe wrap_line.
// Zed Industries, Apache-2.0. Wrapper-only validation admits any strict UTF8.
module text;
import std::math;
fn uint wrapper_offsets(String value,uint[] offsets) @private
{
    uint cursor=0; uint count=0;
    while (cursor<value.len) { offsets[count++]=cursor; (void)truncation_scalar(value,&cursor); }
    offsets[count]=(uint)value.len; return count;
}
fn TruncationPlan? wrapper_flat_plan(String value,float[] advances,float width,float affix_width,TruncateFrom from) @private
{
    if (!valid_truncate_from(from)) return INVALID_TEXT~;
    uint[MAX_TEXT+1] offsets; uint count=wrapper_offsets(value,offsets[..]);
    TruncationPlan result={(uint)value.len,(uint)value.len,from,false};
    if (from==TruncateFrom.MIDDLE)
    {
        float total=0; foreach (advance : advances) total+=advance;
        if (total<=width) return result;
        result.truncated=true; result.prefix_end=0; result.suffix_start=(uint)value.len;
        float budget=width-affix_width;
        if (budget<=0) return result;
        float front_budget=budget*(2.0f/3.0f); float back_budget=budget-front_budget;
        float used=0;
        for (uint i=0;i<count;i++)
        { if (used+advances[i]>front_budget) break; used+=advances[i]; result.prefix_end=offsets[i+1]; }
        used=0;
        for (uint i=count;i>0;i--)
        { if (used+advances[i-1]>back_budget) break; used+=advances[i-1]; result.suffix_start=offsets[i-1]; }
        if (result.prefix_end>=result.suffix_start) { result.prefix_end=0; result.suffix_start=(uint)value.len; }
        return result;
    }
    float used=0; uint cut=0;
    for (uint j=0;j<count;j++)
    {
        uint i=from==TruncateFrom.START ? count-1-j : j;
        if (used+affix_width<width) cut=offsets[i];
        used+=advances[i];
        if (math::floor(used)<=width) continue;
        result.truncated=true;
        if (from==TruncateFrom.START) { result.prefix_end=0; uint next=cut; (void)truncation_scalar(value,&next); result.suffix_start=next; }
        else { result.prefix_end=truncation_trim(value,cut); }
        return result;
    }
    return result;
}
fn TruncationPlan? wrapper_wrapped_plan(String value,float[] advances,float width,uint max_lines,float affix_width,TruncateFrom from,float space_width) @private
{
    if (max_lines<=1 || from==TruncateFrom.START) return wrapper_flat_plan(value,advances,width*(float)max_lines,affix_width,from);
    if (from==TruncateFrom.MIDDLE) return wrapper_flat_plan(value,advances,width,affix_width,from);
    if (from!=TruncateFrom.END) return INVALID_TEXT~;
    uint[MAX_TEXT+1] offsets; uint count=wrapper_offsets(value,offsets[..]);
    LineBreaks opportunities=line_breaks(value)!; uint boundary=0;
    float line_width=0; uint line=0; uint first_non_whitespace=0; bool first_set=false;
    uint last_candidate=0; float candidate_width=0; uint last_wrap=0;
    uint indent=0; bool indent_set=false; uint cut=0;
    foreach (i,index : offsets[:count])
    {
        bool is_break=boundary<opportunities.count && opportunities.offsets[boundary]==index;
        if (is_break) boundary++;
        if (value[index]=='\n')
        {
            if (line>=max_lines-1 && truncation_content_after(value,index+1)) return truncation_end_at(value,cut);
            line++; line_width=0; first_set=false; last_candidate=0; candidate_width=0;
            last_wrap=index+1; indent_set=false; indent=0; cut=index+1;
            continue;
        }
        float advance=advances[i];
        if (is_break && first_set) { last_candidate=index; candidate_width=line_width; }
        if (value[index]!=' ' && !first_set) { first_set=true; first_non_whitespace=index; }
        line_width+=advance;
        if (line<max_lines-1)
        {
            if (line_width>width && index>last_wrap)
            {
                if (!indent_set && first_set) { indent=math::min(256u,first_non_whitespace-last_wrap); indent_set=true; }
                if (last_candidate>last_wrap) { last_wrap=last_candidate; line_width-=candidate_width; last_candidate=0; }
                else { last_wrap=index; line_width=advance; }
                if (indent_set) line_width+=space_width*(float)indent;
                line++; cut=last_wrap;
            }
        }
        else
        {
            if (line_width+affix_width<=width) cut=offsets[i+1];
            if (line_width>width) return truncation_end_at(value,cut);
        }
    }
    return {(uint)value.len,(uint)value.len,from,false};
}

