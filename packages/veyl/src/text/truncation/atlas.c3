module text;
import text::backend @public, platform, std::math;
fn float? truncation_advance(Atlas* atlas,String scalar,uint size,Font font,LineOptions options) @private
{ return atlas.measure(scalar,size,font,options)!.width; }
fn TruncationPlan? truncate_native(Atlas* atlas,String value,uint size,float width,Font font,FontRuns fonts,TextRuns styles,TruncateFrom from,String affix,LineOptions options) @private
{
    valid(value,size)!; valid(affix,size)!; options=options.canonical()!; font=canonical_font(font)!;
    if (fonts.count) fonts=fonts.canonical(value)!;
    if (styles.count) styles=styles.canonical(value)!;
    // Validate caller values even when the shaped-fit fast path would return.
    (void)truncation_plan("",{},width,0,from)!;
    if (atlas.thread!=platform::thread_id()) return WRONG_THREAD~;
    backend::Layout layout; defer layout.close();
    bool opened;
    if (styles.count) { opened=layout.open_styled(value,size,styles); }
    else if (fonts.count) { opened=layout.open_runs(value,size,fonts); }
    else { opened=layout.open_font(value,size,font); }
    if (!opened || !layout.configure(value,options)) return TEXT_FAILED~;
    if (!math::is_finite(layout.metrics.trailing_width) || layout.metrics.trailing_width<0 || layout.metrics.trailing_width>1000000) return TEXT_FAILED~;
    if (layout.metrics.trailing_width<=width) return {(uint)value.len,(uint)value.len,from,false};
    // Upstream LineWrapper uses one base font, including for rich runs.
    Font wrapper=styles.count ? styles.entries[0].font : fonts.count ? fonts.entries[0].font : font;
    float[MAX_TEXT] advances; uint[MAX_TEXT] scalars; float[MAX_TEXT] widths;
    uint cursor=0; uint count=0; uint cached=0;
    while (cursor<value.len)
    {
        uint start=cursor; uint scalar=truncation_scalar(value,&cursor); uint index=0;
        while (index<cached && scalars[index]!=scalar) index++;
        if (index==cached)
        { scalars[cached]=scalar; widths[cached++]=truncation_advance(atlas,value[start:cursor-start],size,wrapper,options)!; }
        advances[count++]=widths[index];
    }
    float affix_width=0; cursor=0;
    while (cursor<affix.len)
    {
        uint start=cursor; uint scalar=truncation_scalar(affix,&cursor); uint index=0;
        while (index<cached && scalars[index]!=scalar) index++;
        float advance=index<cached ? widths[index] : truncation_advance(atlas,affix[start:cursor-start],size,wrapper,options)!;
        affix_width+=advance;
    }
    return truncation_plan(value,advances[:count],width,affix_width,from);
}
fn TruncatedText? Atlas.truncate(&self,String value,uint size,float width,Font font={},TruncateFrom from=TruncateFrom.END,String affix="…",LineOptions options={})
    => truncate_native(self,value,size,width,font,{},{},from,affix,options)!.apply(value,affix);
fn TruncatedRuns? Atlas.truncate_runs(&self,String value,uint size,float width,FontRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="…",LineOptions options={})
{
    FontRuns fonts=font_runs(value,entries)!;
    return truncate_native(self,value,size,width,{},fonts,{},from,affix,options)!.apply_fonts(value,fonts,affix);
}
fn TruncatedStyled? Atlas.truncate_styled(&self,String value,uint size,float width,TextRun[] entries,TruncateFrom from=TruncateFrom.END,String affix="…",LineOptions options={})
{
    TextRuns styles=text_runs(value,entries)!;
    return truncate_native(self,value,size,width,{},{},styles,from,affix,options)!.apply_styles(value,styles,affix);
}
