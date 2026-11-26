// Selected truncation contracts adapted from Zed GPUI line_wrapper.rs at
// f0d896f2c18a543335eb155f729d36b624695591. Copyright Zed Industries,
// Apache-2.0; see docs/third-party-notices.md. Copied bounded storage is original.
module text;
import text::unicode, std::math;
enum TruncateFrom : uint { START, END, MIDDLE }
struct TruncationPlan { uint prefix_end,suffix_start; TruncateFrom from; bool truncated; }
struct TruncatedText { char[MAX_TEXT] bytes; uint length; TruncationPlan plan; bool paragraph; }
struct TruncatedRuns { TruncatedText text; FontRuns fonts; }
struct TruncatedStyled { TruncatedText text; TextRuns styles; }
fn bool valid_truncate_from(TruncateFrom from) @private
    => from==TruncateFrom.START || from==TruncateFrom.END || from==TruncateFrom.MIDDLE;
fn bool truncation_boundary(String value,uint index) @private
    => index<=value.len && (index==value.len || (value[index]&0xc0)!=0x80);
// Caller has already admitted strict UTF8. Offsets stay on scalar boundaries.
fn uint truncation_scalar(String value,uint* cursor) @private
{
    uint first=value[(*cursor)++];
    if (first<128) return first;
    uint count=first<0xe0 ? 2 : first<0xf0 ? 3 : 4;
    uint scalar=first&(count==2 ? 31 : count==3 ? 15 : 7);
    for (uint i=1;i<count;i++) scalar=(scalar<<6)|((uint)value[(*cursor)++]&63);
    return scalar;
}
fn uint truncation_trim(String value,uint end) @private
{
    uint cursor=0; uint keep=0;
    while (cursor<end)
    {
        uint scalar=truncation_scalar(value,&cursor);
        bool punctuation=(scalar>=33 && scalar<=47) || (scalar>=58 && scalar<=64) || (scalar>=91 && scalar<=96) || (scalar>=123 && scalar<=126);
        if (!unicode::whitespace(scalar) && !punctuation) keep=cursor;
    }
    return keep;
}
fn String? TruncatedText.value(&self)
{
    if (self.length>MAX_TEXT || !(self.paragraph ? paragraph_utf8((String)self.bytes[:self.length]) : unicode::single_line((String)self.bytes[:self.length]))) return INVALID_TEXT~;
    return (String)self.bytes[:self.length];
}
fn TruncatedText? truncation_apply(TruncationPlan self,String value,String affix,bool paragraph) @private
{
    if (paragraph) { valid_paragraph(value,1)!; } else { valid(value,1)!; }
    valid(affix,1)!;
    if (!valid_truncate_from(self.from) || self.prefix_end>self.suffix_start ||
        !truncation_boundary(value,self.prefix_end) || !truncation_boundary(value,self.suffix_start)) return INVALID_TEXT~;
    if (!self.truncated)
    { if (self.prefix_end!=value.len || self.suffix_start!=value.len) return INVALID_TEXT~; }
    else if (self.prefix_end==self.suffix_start || (self.from==TruncateFrom.START && self.prefix_end) || (self.from==TruncateFrom.END && self.suffix_start!=value.len)) return INVALID_TEXT~;
    sz length=self.truncated ? self.prefix_end+affix.len+value.len-self.suffix_start : value.len;
    if (length>MAX_TEXT) return TEXT_FULL~;
    TruncatedText result={.length=(uint)length,.plan=self,.paragraph=paragraph}; uint cursor=0;
    foreach (byte : value[:self.prefix_end]) result.bytes[cursor++]=byte;
    if (self.truncated)
    {
        foreach (byte : affix) result.bytes[cursor++]=byte;
        foreach (byte : value[self.suffix_start:value.len-self.suffix_start]) result.bytes[cursor++]=byte;
    }
    return result;
}
fn TruncatedText? TruncationPlan.apply(self,String value,String affix="\u2026") => truncation_apply(self,value,affix,false);
fn TruncatedText? TruncationPlan.apply_paragraph(self,String value,String affix="\u2026") => truncation_apply(self,value,affix,true);
fn uint? truncation_offsets(String value,float[] advances,uint[] offsets,float* total,bool paragraph) @private
{
    if (paragraph) { valid_paragraph(value,1)!; } else { valid(value,1)!; }
    if (advances.len>MAX_TEXT || offsets.len<advances.len+1) return INVALID_TEXT~;
    uint cursor=0; uint count=0; *total=0;
    while (cursor<value.len)
    {
        if (count>=advances.len) return INVALID_TEXT~;
        float advance=advances[count];
        if (!math::is_finite(advance) || advance<0 || advance>1000000 || (value[cursor]=='\n' && advance!=0)) return INVALID_TEXT~;
        *total+=advance; if (!math::is_finite(*total) || *total>1000000) return INVALID_TEXT~;
        offsets[count++]=cursor; (void)truncation_scalar(value,&cursor);
    }
    if (count!=advances.len) return INVALID_TEXT~;
    offsets[count]=(uint)value.len; return count;
}
// Advances are one isolated-character width per Unicode scalar, in source order.
// This is the pinned conservative algorithm, not a promise of final shaped fit.
fn TruncationPlan? truncation_flat_plan(String value,float[] advances,float width,float affix_width,TruncateFrom from,bool paragraph) @private
{
    if (!valid_truncate_from(from) || !math::is_finite(width) || width<0 || width>1000000 || !math::is_finite(affix_width) || affix_width<0 || affix_width>1000000 || advances.len>MAX_TEXT) return INVALID_TEXT~;
    uint[MAX_TEXT+1] offsets; float total=0;
    uint count=truncation_offsets(value,advances,offsets[..],&total,paragraph)!;
    TruncationPlan result={(uint)value.len,(uint)value.len,from,false};
    if (from==TruncateFrom.MIDDLE)
    {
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
fn TruncationPlan? truncation_plan(String value,float[] advances,float width,float affix_width,TruncateFrom from=TruncateFrom.END)
    => truncation_flat_plan(value,advances,width,affix_width,from,false);
