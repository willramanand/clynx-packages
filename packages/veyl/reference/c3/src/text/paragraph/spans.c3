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
// Borrow caller-owned span tables during selection. Copying both bounded tables
// here consumed stack inside native layout measurement at descriptor depth16.
fn Font paragraph_font_at(Font fallback,FontRun[] fonts,TextRun[] styles,uint position) @private
{
    uint offset=0; Font selected=fallback;
    foreach (entry : fonts)
    { selected=entry.font; offset+=entry.length; if (position<offset) return selected; }
    offset=0;
    foreach (entry : styles)
    { selected=entry.font; offset+=entry.length; if (position<offset) return selected; }
    return selected;
}

// The enclosing request validated complete paragraph spans, including hidden
// lines. Clipping a contiguous UTF8 slice preserves their canonical styles.
fn void? paragraph_slice_styles_into(String value,TextRuns* runs,uint start,uint length,TextRuns* output) @private
{
    paragraph_slice_admission(value,start,length)!;mem::clear(output,TextRuns::size);uint offset;
    foreach(&entry:runs.entries[:runs.count])
    {
        uint end=offset+entry.length;uint first=math::max(offset,start);uint last=math::min(end,start+length);
        if(first<last){output.entries[output.count]=*entry;output.entries[output.count++].length=last-first;}
        offset=end;
    }
}
fn void? paragraph_slice_runs_into(String value,FontRuns* runs,uint start,uint length,FontRuns* output) @private
{
    paragraph_slice_admission(value,start,length)!;mem::clear(output,FontRuns::size);uint offset;
    foreach(&entry:runs.entries[:runs.count])
    {
        uint end=offset+entry.length;uint first=math::max(offset,start);uint last=math::min(end,start+length);
        if(first<last){output.entries[output.count]=*entry;output.entries[output.count++].length=last-first;}
        offset=end;
    }
}
