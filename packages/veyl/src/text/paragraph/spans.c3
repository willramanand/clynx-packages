module text;
import text::unicode, std::math;
fn void? paragraph_slice_admission(String value,uint start,uint length) @private
{
    if (start>value.len || length>value.len-start) return INVALID_TEXT~;
    if (catch unicode::utf16_offset(value,start)) return INVALID_TEXT~;
    if (catch unicode::utf16_offset(value,start+length)) return INVALID_TEXT~;
    if (!unicode::single_line(value[start:length])) return INVALID_TEXT~;
}
fn FontRuns? paragraph_slice_runs(String value,FontRuns runs,uint start,uint length)
{
    runs=runs.canonical_paragraph(value)!; paragraph_slice_admission(value,start,length)!;
    FontRuns result; uint offset=0;
    foreach (entry : runs.entries[:runs.count])
    {
        uint end=offset+entry.length;
        uint first=math::max(offset,start); uint last=math::min(end,start+length);
        if (first<last) { entry.length=last-first; result.entries[result.count++]=entry; }
        offset=end;
    }
    return result.canonical(value[start:length]);
}
fn TextRuns? paragraph_slice_styles(String value,TextRuns runs,uint start,uint length)
{
    runs=runs.canonical_paragraph(value)!; paragraph_slice_admission(value,start,length)!;
    TextRuns result; uint offset=0;
    foreach (entry : runs.entries[:runs.count])
    {
        uint end=offset+entry.length;
        uint first=math::max(offset,start); uint last=math::min(end,start+length);
        if (first<last) { entry.length=last-first; result.entries[result.count++]=entry; }
        offset=end;
    }
    return result.canonical(value[start:length]);
}
fn Font paragraph_font_at(Font fallback,FontRuns fonts,TextRuns styles,uint position) @private
{
    uint offset=0; Font selected=fallback;
    foreach (entry : fonts.entries[:fonts.count])
    { selected=entry.font; offset+=entry.length; if (position<offset) return selected; }
    offset=0;
    foreach (entry : styles.entries[:styles.count])
    { selected=entry.font; offset+=entry.length; if (position<offset) return selected; }
    return selected;
}
