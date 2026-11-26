// Retained physical-row atlas integration. Layout cache contracts adapt GPUI,
// f0d896f2c18a543335eb155f729d36b624695591, Zed Industries, Apache-2.0.
// UI clamping counts final rows, independently of shape_text soft boundaries.
module text;
fn WrappedLine? cached_atlas_physical_line(WindowTextSystem* service,String value,float size,float width,Font font,FontRuns fonts,TextRuns styles,LineOptions options,bool wrap,uint max_lines,bool rich) @private @noinline
{
    TextSystem* system=service.system()!;
    StyledRequestWork* work=mem::new(StyledRequestWork); defer mem::free(work);
    if (rich)
    {
        styled_request(system,value,size,styles.entries[:styles.count],options,{},font,work)!;
        // Atlas layer ordinals (including native color) require a native effect
        // for one glyph group too. This is part of the retained request key.
        if (value.len)
        {
            work.request.boundaries.count=work.groups.count;
            foreach (i,entry : work.groups.entries[:work.groups.count]) work.request.boundaries.lengths[i]=entry.length;
        }
    }
    else if (fonts.count)
    {
        foreach (&entry : fonts.entries[:fonts.count]) entry.font=system.get_font_for_id(system.resolve_font(entry.font)!)!;
        fonts=fonts.canonical(value)!;
        work.request={value,size,fonts.entries[0].font,fonts,options,{},{}};
    }
    else { work.request=line_request(system,value,size,system.resolve_font(font)!,options)!; }
    LineWrapOptions rows=wrap ? line_wrap(width,max_lines)! : (LineWrapOptions){};
    return cached_wrapped_line(&service.cache,&work.request,rows);
}
struct CachedAtlasRowsWork @private { PhysicalLines physical; FontRuns fonts; TextRuns styles; }
fn void? cached_atlas_paragraph_rows(WindowTextSystem* service,String value,float size,float width,Font font,FontRuns fonts,TextRuns styles,LineOptions options,bool wrap,uint max_lines,bool rich) @private @noinline
{
    // Atlas hits still admit each retained physical line to this frame.
    CachedAtlasRowsWork* work=mem::new(CachedAtlasRowsWork); defer mem::free(work);
    work.physical=physical_lines(value,max_lines)!; uint count=0;
    foreach (part : work.physical.lines[:work.physical.count])
    {
        work.styles={}; work.fonts={};
        if (rich) { paragraph_slice_styles_into(value,&styles,part.start,part.length,&work.styles)!; }
        else if (fonts.count) { paragraph_slice_runs_into(value,&fonts,part.start,part.length,&work.fonts)!; }
        Font selected=paragraph_font_at(font,fonts.entries[:fonts.count],styles.entries[:styles.count],part.start);
        WrappedLine retained=cached_atlas_physical_line(service,value[part.start:part.length],size,width,selected,work.fonts,work.styles,options,wrap,max_lines ? max_lines-count : 0,rich)!;
        defer retained.dispose();
        count+=wrapped_line_resource(retained)!.plan.count;
        if (max_lines && count==max_lines) break;
    }
}
fn TextRuns? cached_atlas_styles(WindowTextSystem* service,String value,TextRun[] runs) @private
{
    TextSystem* system=service.system()!;
    TextRuns styles=paragraph_styles(value,runs)!;
    foreach (&entry : styles.entries[:styles.count]) entry.font=system.get_font_for_id(system.resolve_font(entry.font)!)!;
    return styles.canonical_paragraph(value);
}
fn StyledParagraph? Atlas.cached_paragraph(&self,WindowTextSystem* service,String value,float size,float width,TextRun[] styles,LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0,Font empty_font={},bool paint=true) @noinline
{
    if (!service) return TEXT_SYSTEM_CLOSED~;
    TextSystem* system=service.system()!;
    empty_font=system.get_font_for_id(system.resolve_font(empty_font)!)!;
    return paragraph_request(self,value,size,width,empty_font,{},cached_atlas_styles(service,value,styles)!,options,wrap,alignment,true,paint,max_lines,service);
}
fn ParagraphRun? Atlas.cached_paragraph_runs(&self,WindowTextSystem* service,String value,float size,float width,FontRun[] runs,LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0,Font empty_font={},bool paint=true) @noinline
{
    if (!service) return TEXT_SYSTEM_CLOSED~;
    TextSystem* system=service.system()!;
    empty_font=system.get_font_for_id(system.resolve_font(empty_font)!)!;
    // Omitted runs use the uniform empty_font route, including nonempty text.
    // Explicit spans still require complete paragraph coverage.
    FontRuns fonts;
    if (runs.len) fonts=paragraph_runs(value,runs)!;
    foreach (&entry : fonts.entries[:fonts.count]) entry.font=system.get_font_for_id(system.resolve_font(entry.font)!)!;
    return paragraph_mono(paragraph_request(self,value,size,width,empty_font,fonts,{},options,wrap,alignment,false,paint,max_lines,service)!);
}
fn ColorRun? Atlas.cached_colored(&self,WindowTextSystem* service,String value,float size,float width,TextRun[] styles,LineOptions options={},bool wrap=true,TextAlignment alignment=TextAlignment.START,uint max_lines=0,uint palette=0,Font empty_font={},bool paint=true) @noinline
{
    if (!service) return TEXT_SYSTEM_CLOSED~;
    TextSystem* system=service.system()!;
    empty_font=system.get_font_for_id(system.resolve_font(empty_font)!)!;
    TextRuns canonical=cached_atlas_styles(service,value,styles)!;
    if (paint) return prepare_colored_cached(self,value,size,width,canonical.entries[:canonical.count],options,wrap,alignment,max_lines,palette,empty_font,service);
    ParagraphPlan plan=measure_colored_cached(self,value,size,width,canonical.entries[:canonical.count],options,wrap,alignment,max_lines,palette,empty_font,service)!;
    return {.width=plan.width,.height=plan.height};
}
