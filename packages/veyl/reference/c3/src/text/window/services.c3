// Selected WindowTextSystem layout/shape-line/width contracts: GPUI,
// f0d896f2c18a543335eb155f729d36b624695591, Zed, Apache-2.0.
// No native window is required. Parent storage and owner cleanup remain explicit.
module text;
import input, platform;
struct WindowTextSystem { LineCache cache; }
fn void? WindowTextSystem.init(&self,TextSystem* system)
{
    if (self.cache.anchor) return LINE_CACHE_INITIALIZED~;
    if (!system) return TEXT_SYSTEM_CLOSED~;
    text_system_ok(system)!;
    if (system.state.window_services==uint::max) return TEXT_FULL~;
    self.cache.init(system)!; system.state.window_services++;
}
fn void? WindowTextSystem.close(&self)
{
    line_cache_owner_ok(&self.cache)!;
    TextSystem* system=self.cache.system; text_system_ok(system)!;
    self.cache.close()!; system.state.window_services--;
}
fn void WindowTextSystem.dispose(&self) { if (self.cache.anchor && !self.cache.closed) self.close()!!; }
fn TextSystem*? WindowTextSystem.system(&self) { line_cache_ok(&self.cache)!; return self.cache.system; }
fn LineLayoutIndex? WindowTextSystem.layout_index(&self) => self.cache.layout_index();
fn void? WindowTextSystem.finish_frame(&self) => self.cache.finish_frame();
fn void? WindowTextSystem.reuse_layouts(&self,LineLayoutIndex start,LineLayoutIndex end) => self.cache.reuse_layouts(start,end);
fn void? WindowTextSystem.truncate_layouts(&self,LineLayoutIndex index) => self.cache.truncate_layouts(index);
struct StyledRequestWork @private { LineRequest request; TextRuns styles,groups; DecorationRuns decorations; }
fn bool same_paint(DecorationRun a,DecorationRun b) @private
    => same_color(a.color,b.color) && a.has_background==b.has_background && same_color(a.background,b.background) && same_decoration(a.underline,b.underline) && same_decoration(a.strikethrough,b.strikethrough);
fn void? styled_request(TextSystem* system,String value,float size,TextRun[] entries,LineOptions options,LineForceWidth force,Font empty_font,StyledRequestWork* work) @private @noinline
{
    text_system_ok(system)!; valid(value,size)!; options=options.canonical()!; force=force.canonical()!;
    if (entries.len>FONT_RUN_LIMIT) return TEXT_FULL~;
    TextRun[FONT_RUN_LIMIT] filtered; uint count=0;
    foreach (entry : entries) if (entry.length) filtered[count++]=entry;
    work.styles=text_runs(value,filtered[:count])!;
    foreach (&entry : work.styles.entries[:work.styles.count])
    { entry.font=system.get_font_for_id(system.resolve_font(entry.font)!)!; }
    work.styles=work.styles.canonical(value)!;
    if (!value.len)
    { work.request=line_request(system,value,size,system.resolve_font(empty_font)!,options,force)!; return; }
    FontRuns fonts=font_runs_for_styles(work.styles).canonical(value)!;
    work.request={value,size,fonts.entries[0].font,fonts,options,force,{}};
    work.groups=glyph_groups(work.styles);
    if (work.groups.count>1)
    {
        work.request.boundaries.count=work.groups.count;
        foreach (i,entry : work.groups.entries[:work.groups.count]) work.request.boundaries.lengths[i]=entry.length;
    }
    foreach (style : work.styles.entries[:work.styles.count])
    {
        DecorationRun decoration={style.length,style.color,style.background,style.underline,style.strikethrough,style.has_background};
        if (work.decorations.count && same_paint(work.decorations.entries[work.decorations.count-1],decoration))
        { work.decorations.entries[work.decorations.count-1].length+=decoration.length; }
        else { work.decorations.entries[work.decorations.count++]=decoration; }
    }
}
fn TextLine? WindowTextSystem.layout_line(&self,String value,float size,TextRun[] runs,LineOptions options={},LineForceWidth force={},Font empty_font={}) @noinline
{
    TextSystem* system=self.system()!;
    StyledRequestWork* work=mem::new(StyledRequestWork); defer mem::free(work);
    styled_request(system,value,size,runs,options,force,empty_font,work)!;
    return cached_line(&self.cache,&work.request);
}
fn StyledTextLine? WindowTextSystem.shape_line(&self,String value,float size,TextRun[] runs,LineOptions options={},LineForceWidth force={},Font empty_font={}) @noinline
{
    TextSystem* system=self.system()!;
    StyledRequestWork* work=mem::new(StyledRequestWork); defer mem::free(work);
    styled_request(system,value,size,runs,options,force,empty_font,work)!;
    PendingLine pending=prepare_cached_line(&self.cache,&work.request)!; defer pending.dispose();
    StyledTextLineResource resource={mem::new(StyledTextLineData)}; bool published=false;
    defer { if (!published) resource.dispose(); }
    resource.data.original=pending.caller.take(); resource.data.styles=work.styles; resource.data.decorations=work.decorations;
    StyledTextLineOwner token=system.state.styled_lines.new(resource)!; published=true;
    publish_cached_line(&self.cache,&pending);
    return {system,token};
}
fn float? WindowTextSystem.layout_width(&self,FontId id,float size,input::Scalar scalar,LineOptions options={})
{
    (void)self.system()!;
    char[4] bytes; String value=input::encode(scalar,bytes[..])!;
    TextLine line=self.cache.layout_line(value,size,id,options)!; defer line.dispose();
    return line.measurements()!.width;
}
fn float? WindowTextSystem.em_layout_width(&self,FontId id,float size,LineOptions options={})
    => self.layout_width(id,size,(input::Scalar)'m',options);
