module text;
import text::backend @public, platform, std::math;
fn float? truncation_advance(Atlas* atlas,String scalar,float size,Font font,LineOptions options) @private
{ return atlas.measure(scalar,size,font,options)!.width; }
fn float? truncation_layout_width(String value,float size,Font font,FontRuns fonts,TextRuns styles,LineOptions options) @private
{
    backend::Layout layout; defer layout.close(); bool opened;
    if (styles.count) { opened=layout.open_styled(value,size,styles); }
    else if (fonts.count) { opened=layout.open_runs(value,size,fonts); }
    else { opened=layout.open_font(value,size,font); }
    if (!opened || !layout.configure(value,options)) return TEXT_FAILED~;
    float width=layout.metrics.trailing_width;
    if (!math::is_finite(width) || width<0 || width>1000000) return TEXT_FAILED~;
    return width;
}
fn bool? truncation_fits(String value,float size,float width,Font font,FontRuns fonts,TextRuns styles,LineOptions options,bool paragraph) @private
{
    if (!paragraph) return truncation_layout_width(value,size,font,fonts,styles,options)!<=width;
    uint start=0; bool fits=true;
    for (uint cursor=0;cursor<=value.len;cursor++)
    {
        if (cursor<value.len && value[cursor]!='\n') continue;
        FontRuns local_fonts; TextRuns local_styles;
        if (fonts.count) local_fonts=paragraph_slice_runs(value,fonts,start,cursor-start)!;
        if (styles.count) local_styles=paragraph_slice_styles(value,styles,start,cursor-start)!;
        Font selected=paragraph_font_at(font,fonts.entries[:fonts.count],styles.entries[:styles.count],start);
        float line_width=truncation_layout_width(value[start:cursor-start],size,selected,local_fonts,local_styles,options)!;
        fits=fits && line_width<=width; start=cursor+1;
    }
    return fits;
}
fn TruncationPlan? truncate_native(Atlas* atlas,String value,float size,float width,Font font,FontRuns fonts,TextRuns styles,TruncateFrom from,String affix,LineOptions options,bool paragraph=false) @private
{
    if (paragraph) { valid_paragraph(value,size)!; } else { valid(value,size)!; }
    valid(affix,size)!; options=options.canonical()!; font=canonical_font(font)!;
    if (fonts.count) fonts=paragraph ? fonts.canonical_paragraph(value)! : fonts.canonical(value)!;
    if (styles.count) styles=paragraph ? styles.canonical_paragraph(value)! : styles.canonical(value)!;
    (void)truncation_plan("",{},width,0,from)!;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (truncation_fits(value,size,width,font,fonts,styles,options,paragraph)!) return {(uint)value.len,(uint)value.len,from,false};
    // Upstream LineWrapper uses one base font, including for rich runs.
    Font wrapper=styles.count ? styles.entries[0].font : fonts.count ? fonts.entries[0].font : font;
    TruncationWidths* widths=mem::new(TruncationWidths); defer mem::free(widths);
    collect_truncation(atlas,value,size,wrapper,affix,options,widths)!;
    return truncation_flat_plan(value,widths.advances[:widths.count],width,widths.affix,from,paragraph);
}
struct TruncationWidths @private { float[MAX_TEXT] advances; uint count; float affix,space; }
fn void? collect_truncation(Atlas* atlas,String value,float size,Font font,String affix,LineOptions options,TruncationWidths* output) @private
{
    uint[MAX_TEXT] scalars; float[MAX_TEXT] widths;
    uint cursor=0; uint cached=0;
    while (cursor<value.len)
    {
        uint start=cursor; uint scalar=truncation_scalar(value,&cursor);
        if (scalar=='\n') { output.advances[output.count++]=0; continue; }
        uint index=0;
        while (index<cached && scalars[index]!=scalar) index++;
        if (index==cached)
        { scalars[cached]=scalar; widths[cached++]=truncation_advance(atlas,value[start:cursor-start],size,font,options)!; }
        output.advances[output.count++]=widths[index];
        if (scalar==' ') output.space=widths[index];
    }
    cursor=0;
    while (cursor<affix.len)
    {
        uint start=cursor; uint scalar=truncation_scalar(affix,&cursor); uint index=0;
        while (index<cached && scalars[index]!=scalar) index++;
        float advance=index<cached ? widths[index] : truncation_advance(atlas,affix[start:cursor-start],size,font,options)!;
        output.affix+=advance;
    }
}

fn TruncatedText? Atlas.truncate(&self,String value,float size,float width,Font font={},TruncateFrom from=TruncateFrom.END,String affix="…",LineOptions options={})
    => truncate_native(self,value,size,width,font,{},{},from,affix,options)!.apply(value,affix);
fn TruncatedRuns? Atlas.truncate_runs(&self,String value,float size,float width,FontRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="…",LineOptions options={})
{
    FontRuns fonts=font_runs(value,entries)!;
    return truncate_native(self,value,size,width,{},fonts,{},from,affix,options)!.apply_fonts(value,fonts,affix);
}
fn TruncatedStyled? Atlas.truncate_styled(&self,String value,float size,float width,TextRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="…",LineOptions options={})
{
    TextRuns styles=text_runs(value,entries)!;
    return truncate_native(self,value,size,width,{},{},styles,from,affix,options)!.apply_styles(value,styles,affix);
}
fn TruncationPlan? truncate_wrapped_native(Atlas* atlas,String value,float size,float width,uint max_lines,Font font,FontRuns fonts,TextRuns styles,TruncateFrom from,String affix,LineOptions options) @private
{
    valid_paragraph(value,size)!; valid(affix,size)!; options=options.canonical()!; font=canonical_font(font)!;
    if (fonts.count) fonts=fonts.canonical_paragraph(value)!;
    if (styles.count) styles=styles.canonical_paragraph(value)!;
    (void)truncation_plan("",{},width,0,from)!;
    if (!max_lines || max_lines>WRAP_ROW_LIMIT) return INVALID_TEXT~;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    Font wrapper=styles.count ? styles.entries[0].font : fonts.count ? fonts.entries[0].font : font;
    TruncationWidths* widths=mem::new(TruncationWidths); defer mem::free(widths);
    collect_truncation(atlas,value,size,wrapper,affix,options,widths)!;
    return truncation_wrapped_plan(value,widths.advances[:widths.count],width,max_lines,widths.affix,from,widths.space);
}
fn TruncatedText? Atlas.truncate_wrapped(&self,String value,float size,float width,uint max_lines,Font font={},TruncateFrom from=TruncateFrom.END,String affix="\u2026",LineOptions options={})
    => truncate_wrapped_native(self,value,size,width,max_lines,font,{},{},from,affix,options)!.apply_paragraph(value,affix);
fn TruncatedRuns? Atlas.truncate_wrapped_runs(&self,String value,float size,float width,uint max_lines,FontRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="\u2026",LineOptions options={})
{
    FontRuns fonts=paragraph_runs(value,entries)!;
    return truncate_wrapped_native(self,value,size,width,max_lines,{},fonts,{},from,affix,options)!.apply_paragraph_fonts(value,fonts,affix);
}
fn TruncatedStyled? Atlas.truncate_wrapped_styled(&self,String value,float size,float width,uint max_lines,TextRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="\u2026",LineOptions options={})
{
    TextRuns styles=paragraph_styles(value,entries)!;
    return truncate_wrapped_native(self,value,size,width,max_lines,{},{},styles,from,affix,options)!.apply_paragraph_styles(value,styles,affix);
}
fn TruncatedText? Atlas.truncate_paragraph(&self,String value,float size,float width,Font font={},TruncateFrom from=TruncateFrom.END,String affix="\u2026",LineOptions options={})
    => truncate_native(self,value,size,width,font,{},{},from,affix,options,true)!.apply_paragraph(value,affix);
fn TruncatedRuns? Atlas.truncate_paragraph_runs(&self,String value,float size,float width,FontRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="\u2026",LineOptions options={})
{
    FontRuns fonts=paragraph_runs(value,entries)!;
    return truncate_native(self,value,size,width,{},fonts,{},from,affix,options,true)!.apply_paragraph_fonts(value,fonts,affix);
}
fn TruncatedStyled? Atlas.truncate_paragraph_styled(&self,String value,float size,float width,TextRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="\u2026",LineOptions options={})
{
    TextRuns styles=paragraph_styles(value,entries)!;
    return truncate_native(self,value,size,width,{},{},styles,from,affix,options,true)!.apply_paragraph_styles(value,styles,affix);
}
