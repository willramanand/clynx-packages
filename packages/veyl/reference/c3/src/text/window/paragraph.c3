// Selected shape_text semantics: GPUI f0d896f2c18a543335eb155f729d36b624695591,
// Zed Industries, Apache-2.0. Checked retained C3 ownership is original.
module text;
fn void? paragraph_styled_request(TextSystem* system,String value,float size,TextRuns styles,LineOptions options,Font empty_font,StyledRequestWork* work) @private
{
    work.styles=styles;
    if (!value.len) { work.request=line_request(system,value,size,system.resolve_font(empty_font)!,options)!; return; }
    FontRuns fonts=font_runs_for_styles(styles).canonical(value)!;
    work.request={value,size,fonts.entries[0].font,fonts,options,{},{}};
    // shape_text includes background changes, unlike single-line glyph_groups.
    if (styles.count>1)
    {
        work.request.boundaries.count=styles.count;
        foreach (i,entry : styles.entries[:styles.count]) work.request.boundaries.lengths[i]=entry.length;
    }
    foreach (style : styles.entries[:styles.count])
    {
        DecorationRun decoration={style.length,style.color,style.background,style.underline,style.strikethrough,style.has_background};
        if (work.decorations.count && same_paint(work.decorations.entries[work.decorations.count-1],decoration))
        { work.decorations.entries[work.decorations.count-1].length+=decoration.length; }
        else { work.decorations.entries[work.decorations.count++]=decoration; }
    }
}
fn StyledWrappedLines? WindowTextSystem.shape_text(&self,String value,float size,TextRun[] runs,ParagraphLineOptions paragraph={},LineOptions options={},Font empty_font={}) @noinline
{
    TextSystem* system=self.system()!; valid_paragraph(value,size)!;
    paragraph=paragraph.canonical()!; options=options.canonical()!;
    if (runs.len>FONT_RUN_LIMIT) return TEXT_FULL~;
    TextRun[FONT_RUN_LIMIT] filtered; uint count=0;
    foreach (run : runs) if (run.length) filtered[count++]=run;
    TextRuns styles=paragraph_styles(value,filtered[:count])!;
    foreach (&entry : styles.entries[:styles.count])
    { entry.font=system.get_font_for_id(system.resolve_font(entry.font)!)!; }
    styles=styles.canonical_paragraph(value)!;
    // Validate every physical line and complete UTF8 style coverage before a
    // native layout or cache publication. LF bytes consume styles, never paint.
    PhysicalLines physical=physical_lines(value)!;
    LineCache staged=self.cache; staged.anchor=&staged;
    staged.state=mem::new(LineCacheState); *staged.state=*self.cache.state;
    bool committed=false;
    defer { if (!committed) paragraph_discard_cache(staged.state,self.cache.state); }
    StyledWrappedLines result; bool returned=false;
    defer { if (!returned) result.dispose(); }
    StyledRequestWork* work=mem::new(StyledRequestWork); defer mem::free(work);
    uint wrapped_boundaries=0;
    foreach (piece : physical.lines[:physical.count])
    {
        *work={};
        String local=value[piece.start:piece.length];
        TextRuns local_styles=paragraph_slice_styles(value,styles,piece.start,piece.length)!;
        paragraph_styled_request(system,local,size,local_styles,options,empty_font,work)!;
        LineWrapOptions wrap=paragraph.wrap;
        if (wrap.enabled && paragraph.has_clamp)
        {
            // GPUI subtracts soft boundaries, not physical lines or row count.
            // Some(0) and exhausted budgets still retain one overflowing row.
            uint remaining=paragraph.line_clamp>wrapped_boundaries ? paragraph.line_clamp-wrapped_boundaries : 0;
            wrap.max_lines=remaining ? remaining : 1;
        }
        WrappedLine original=cached_wrapped_line(&staged,&work.request,wrap)!; defer original.dispose();
        wrapped_boundaries+=original.plan()!.count-1;
        StyledWrappedLineResource resource={mem::new(StyledWrappedLineData)}; bool published=false;
        defer { if (!published) resource.dispose(); }
        resource.data.original=original.take(); resource.data.styles=work.styles; resource.data.decorations=work.decorations;
        StyledWrappedLineOwner token=system.state.styled_wrapped_lines.new(resource)!; published=true;
        result.lines[result.count++]={system,token};
    }
    // All fallible work completed. Original cache lease values transfer once;
    // freeing the old storage must not release those transferred owners.
    mem::free(self.cache.state); self.cache.state=staged.state; committed=true;
    returned=true; return result;
}
