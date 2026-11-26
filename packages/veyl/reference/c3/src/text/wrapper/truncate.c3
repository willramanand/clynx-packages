// Truncation edge comparisons and run splicing adapt pinned GPUI line_wrapper.rs.
// Copyright Zed Industries, Apache-2.0. Copied bounded C3 results are original.
module text;
import std::math, text::unicode;
struct WrapperAdvances @private { float[MAX_TEXT] widths; uint count; float affix; }
fn WrapperAdvances? wrapper_advances(LineWrapperHandle self,WrapperData* data,String value,String affix) @private
{
    if (value.len>MAX_TEXT || affix.len>MAX_TEXT || !unicode::valid_utf8(value) || !unicode::valid_utf8(affix)) return INVALID_TEXT~;
    WrapperAdvances result; uint cursor=0;
    while (cursor<affix.len) result.affix+=wrapper_char_width(self,data,truncation_scalar(affix,&cursor))!;
    cursor=0;
    while (cursor<value.len)
    {
        uint scalar=truncation_scalar(value,&cursor);
        result.widths[result.count++]=wrapper_char_width(self,data,scalar)!;
    }
    return result;
}
fn WrapperTruncateIndex? LineWrapperHandle.should_truncate_line(self,String value,float width,String affix="…",TruncateFrom from=TruncateFrom.END)
{
    WrapperData* data=wrapper_data(self)!; wrapper_width_valid(width)!;
    if (!valid_truncate_from(from)) return INVALID_TEXT~;
    if (from==TruncateFrom.MIDDLE)
    {
        if (value.len>MAX_TEXT || affix.len>MAX_TEXT || !unicode::valid_utf8(value) || !unicode::valid_utf8(affix)) return INVALID_TEXT~;
        uint cursor=0;
        while (cursor<affix.len) (void)wrapper_char_width(self,data,truncation_scalar(affix,&cursor))!;
        return {};
    }
    WrapperAdvances advances=wrapper_advances(self,data,value,affix)!;
    uint[MAX_TEXT+1] offsets;
    uint count=wrapper_offsets(value,offsets[..]);
    float used=0; uint cut=0;
    for (uint j=0;j<count;j++)
    {
        uint i=from==TruncateFrom.START ? count-1-j : j;
        if (used+advances.affix<width) cut=offsets[i];
        used+=advances.widths[i];
        if (math::floor(used)>width) return {cut,true};
    }
    return {};
}
fn TextRuns? wrapper_styles(String value,TextRun[] runs) @private
{
    if (runs.len>FONT_RUN_LIMIT) return TEXT_FULL~;
    TextRuns result; uint cursor=0;
    foreach (entry : runs)
    {
        if (entry.length>value.len-cursor) return INVALID_TEXT~;
        cursor+=entry.length;
        if (!truncation_boundary(value,cursor)) return INVALID_TEXT~;
        (void)canonical_font(entry.font)!;
        if (!entry.color.bounded() || (entry.has_background && !entry.background.bounded())) return INVALID_TEXT~;
        (void)canonical_decoration(entry.underline)!; (void)canonical_decoration(entry.strikethrough)!;
        result.entries[result.count++]=entry;
    }
    if (runs.len && cursor!=value.len) return INVALID_TEXT~;
    return result;
}
fn TextRuns wrapper_splice_flat(TextRuns styles,uint kept,uint affix,TruncateFrom from) @private
{
    uint remaining=kept;
    if (from==TruncateFrom.END)
    {
        for (uint i=0;i<styles.count;i++)
        {
            if (styles.entries[i].length<=remaining) { remaining-=styles.entries[i].length; }
            else { styles.entries[i].length=remaining+affix; styles.count=i+1; break; }
        }
    }
    else
    {
        for (uint i=styles.count;i>0;i--)
        {
            if (styles.entries[i-1].length<=remaining) { remaining-=styles.entries[i-1].length; }
            else
            {
                styles.entries[i-1].length=remaining+affix;
                for (uint j=i-1;j<styles.count;j++) styles.entries[j-(i-1)]=styles.entries[j];
                styles.count-=i-1; break;
            }
        }
    }
    return styles;
}
fn void? wrapper_push(TextRuns* result,TextRun entry) @private
{ if (result.count==FONT_RUN_LIMIT) return TEXT_FULL~; result.entries[result.count++]=entry; }
fn TextRuns? wrapper_splice_middle(TextRuns original,uint front,uint back,uint affix) @private
{
    TextRuns result; uint remaining=front; bool done=false;
    foreach (entry : original.entries[:original.count])
    {
        if (done) break;
        if (entry.length<=remaining) { wrapper_push(&result,entry)!; remaining-=entry.length; }
        else { entry.length=remaining+affix; wrapper_push(&result,entry)!; done=true; }
    }
    if (!done)
    {
        if (result.count) { result.entries[result.count-1].length+=affix; }
        else if (original.count) { TextRun entry=original.entries[0]; entry.length=affix; wrapper_push(&result,entry)!; }
    }
    uint position=0;
    foreach (entry : original.entries[:original.count])
    {
        uint end=position+entry.length;
        if (end>back) { if (position<back) entry.length=end-back; wrapper_push(&result,entry)!; }
        position=end;
    }
    return result;
}
fn WrapperTruncated? wrapper_result(String value,String affix,TextRuns styles,TruncationPlan plan) @private
{
    uint length=plan.truncated ? plan.prefix_end+(uint)affix.len+(uint)value.len-plan.suffix_start : (uint)value.len;
    if (length>MAX_TEXT) return TEXT_FULL~;
    WrapperTruncated result={.text={.length=length,.plan=plan},.styles=styles,.changed=plan.truncated}; uint cursor=0;
    foreach (byte : value[:plan.prefix_end]) result.text.bytes[cursor++]=byte;
    if (plan.truncated)
    {
        foreach (byte : affix) result.text.bytes[cursor++]=byte;
        foreach (byte : value[plan.suffix_start:value.len-plan.suffix_start]) result.text.bytes[cursor++]=byte;
    }
    if (!plan.truncated) return result;
    if (plan.from==TruncateFrom.MIDDLE) { result.styles=wrapper_splice_middle(styles,plan.prefix_end,plan.suffix_start,(uint)affix.len)!; }
    else { result.styles=wrapper_splice_flat(styles,result.text.length-(uint)affix.len,(uint)affix.len,plan.from); }
    return result;
}
fn WrapperTruncated? LineWrapperHandle.truncate_line(self,String value,float width,String affix="…",TextRun[] runs={},TruncateFrom from=TruncateFrom.END) @noinline
{
    WrapperData* data=wrapper_data(self)!; wrapper_width_valid(width)!;
    if (!valid_truncate_from(from)) return INVALID_TEXT~;
    TextRuns styles=wrapper_styles(value,runs)!;
    WrapperAdvances advances=wrapper_advances(self,data,value,affix)!;
    TruncationPlan plan=wrapper_flat_plan(value,advances.widths[:advances.count],width,advances.affix,from)!;
    return wrapper_result(value,affix,styles,plan);
}
fn WrapperTruncated? LineWrapperHandle.truncate_wrapped_line(self,String value,float width,uint max_lines,String affix="…",TextRun[] runs={},TruncateFrom from=TruncateFrom.END) @noinline
{
    WrapperData* data=wrapper_data(self)!; wrapper_width_valid(width)!;
    if (max_lines>WRAP_ROW_LIMIT || !valid_truncate_from(from)) return INVALID_TEXT~;
    TextRuns styles=wrapper_styles(value,runs)!;
    WrapperAdvances advances=wrapper_advances(self,data,value,affix)!;
    TruncationPlan plan;
    if (!max_lines) { plan=wrapper_flat_plan(value,advances.widths[:advances.count],0,advances.affix,from)!; }
    else
    {
        if (from==TruncateFrom.START && width*(float)max_lines>1000000) return INVALID_TEXT~;
        float space=0;
        if (max_lines>1 && from==TruncateFrom.END) space=wrapper_char_width(self,data,' ')!;
        plan=wrapper_wrapped_plan(value,advances.widths[:advances.count],width,max_lines,advances.affix,from,space)!;
    }
    return wrapper_result(value,affix,styles,plan);
}


