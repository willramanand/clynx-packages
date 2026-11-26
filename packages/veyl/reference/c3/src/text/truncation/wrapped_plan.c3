// Selected truncate_wrapped_line rules adapted from pinned GPUI line_wrapper.rs.
// Copyright Zed Industries, Apache-2.0. Bounded copied C3 representation original.
module text;
import std::math, text::unicode;
fn bool truncation_content_after(String value,uint cursor) @private
{
    while (cursor<value.len) if (!unicode::whitespace(truncation_scalar(value,&cursor))) return true;
    return false;
}
fn TruncationPlan truncation_end_at(String value,uint cut) @private
    => {truncation_trim(value,cut),(uint)value.len,TruncateFrom.END,true};
fn TruncationPlan? truncation_wrapped_plan(String value,float[] advances,float width,uint max_lines,float affix_width,TruncateFrom from=TruncateFrom.END,float space_width=0)
{
    (void)truncation_plan("",{},width,affix_width,from)!;
    if (!max_lines || max_lines>WRAP_ROW_LIMIT || !math::is_finite(space_width) || space_width<0 || space_width>1000000) return INVALID_TEXT~;
    if (max_lines==1 || from==TruncateFrom.START) return truncation_flat_plan(value,advances,math::min(1000000.0f,width*(float)max_lines),affix_width,from,true);
    if (from==TruncateFrom.MIDDLE) return truncation_flat_plan(value,advances,width,affix_width,from,true);
    uint[MAX_TEXT+1] offsets; float total;
    uint count=truncation_offsets(value,advances,offsets[..],&total,true)!;
    LineBreaks opportunities=line_breaks(value)!; uint boundary=0;
    float line_width=0; uint line=0; uint first_non_whitespace=0; bool first_set=false;
    uint last_candidate=0; float candidate_width=0; uint last_wrap=0;
    uint indent=0; bool indent_set=false; uint cut=0;
    foreach (i,index : offsets[:count])
    {
        // Consume LF boundaries too, including after consecutive empty lines.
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
