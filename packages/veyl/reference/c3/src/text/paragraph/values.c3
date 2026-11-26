// Selected LF splitting and run consumption follow pinned GPUI shape_text.
// Copyright Zed Industries, Apache-2.0. Bounded copied representation is original.
module text;
import text::unicode, std::math;
struct PhysicalLine { uint start,length; }
struct PhysicalLines { PhysicalLine[WRAP_ROW_LIMIT] lines; uint count,total; bool clamped; }
struct ParagraphRow
{
    uint start,length,physical,first,last;
    float y,height,origin,width,offset;
}
struct ParagraphPlan { ParagraphRow[WRAP_ROW_LIMIT] rows; uint count,physical_count; float width,height; bool clamped; }
struct ParagraphRun { Run run; ParagraphPlan plan; }
struct StyledParagraph { StyledLine line; ParagraphPlan plan; }
fn bool has_hard_lines(String value)
{ foreach (byte : value) if (byte=='\n') return true; return false; }
fn bool paragraph_utf8(String value)
{
    if (!unicode::valid_utf8(value)) return false;
    sz start=0;
    foreach (i,byte : value)
    {
        if (byte!='\n') continue;
        if (!unicode::single_line(value[start:i-start])) return false;
        start=i+1;
    }
    return unicode::single_line(value[start:value.len-start]);
}
fn void? valid_paragraph(String value,float size)
{ if (!math::is_finite(size) || size<=0 || size>128 || value.len>MAX_TEXT || !paragraph_utf8(value)) return INVALID_TEXT~; }
fn PhysicalLines? physical_lines(String value,uint limit=0)
{
    if (value.len>MAX_TEXT || !paragraph_utf8(value) || limit>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    PhysicalLines result; uint start=0;
    foreach (i,byte : value)
    {
        if (byte!='\n') continue;
        if (limit && result.count==limit) { result.clamped=true; }
        else
        {
            if (result.count==WRAP_ROW_LIMIT) return TEXT_FULL~;
            result.lines[result.count++]={start,(uint)i-start};
        }
        result.total++; start=(uint)i+1;
    }
    if (limit && result.count==limit) { result.clamped=true; }
    else
    {
        if (result.count==WRAP_ROW_LIMIT) return TEXT_FULL~;
        result.lines[result.count++]={start,(uint)value.len-start};
    }
    result.total++; return result;
}
