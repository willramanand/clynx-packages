module text;
struct LineRequest @private { String value; float size; Font primary; FontRuns fonts; LineOptions options; LineForceWidth force; LineBoundaries boundaries; }
fn LineRequest? line_request(TextSystem* system,String value,float size,FontId id,LineOptions options,LineForceWidth force={}) @private
{
    Font font=system.get_font_for_id(id)!; valid(value,size)!; options=options.canonical()!;
    FontRuns fonts;
    if (value.len) { fonts.count=1; fonts.entries[0]={(uint)value.len,font}; }
    return {value,size,font,fonts,options,force.canonical()!,{}};
}
fn LineRequest? line_runs_request(TextSystem* system,String value,float size,FontIdRun[] entries,LineOptions options,FontId empty_font,LineForceWidth force={}) @private
{
    valid(value,size)!; options=options.canonical()!;
    if (entries.len>FONT_RUN_LIMIT) return INVALID_TEXT~;
    if (!value.len && !entries.len) return line_request(system,value,size,empty_font,options,force);
    FontRun[FONT_RUN_LIMIT] converted;
    foreach (i,entry : entries) converted[i]={entry.length,system.get_font_for_id(entry.font)!};
    FontRuns fonts=font_runs(value,converted[:entries.len])!;
    if (!fonts.count) return INVALID_TEXT~;
    return {value,size,fonts.entries[0].font,fonts,options,force.canonical()!,{}};
}
fn bool line_matches(TextLine line,LineRequest* request) @private
{
    if (!line.system) return false;
    TextLineData* data=line_resource(line)!!;
    return data.size==request.size && (String)data.storage[:data.length]==request.value &&
        same_font(data.primary,request.primary) && same_runs(data.fonts,request.fonts) && same_options(data.options,request.options) && same_force_width(data.force_option,request.force) && same_boundaries(data.boundaries,request.boundaries);
}
enum PendingLineKind : uint @private { CURRENT, PREVIOUS, NEW }
struct PendingLine @private
{
    TextLine caller,staged; WeakTextLine use; PendingLineKind kind; uint previous;
}
fn void PendingLine.dispose(&self) { self.caller.dispose(); self.staged.dispose(); *self={}; }
fn PendingLine? prepare_cached_line(LineCache* cache,LineRequest* request) @private @noinline
{
    PendingLine work; bool published=false;
    defer { if (!published) work.dispose(); }
    foreach (line : cache.state.current.lines[:cache.state.current.count])
    {
        if (!line_matches(line,request)) continue;
        work.caller=line.clone()!; published=true; return work;
    }
    if (cache.state.current.count==LINE_CACHE_FRAME_LIMIT || cache.state.current.used==LINE_CACHE_USE_LIMIT) return TEXT_FULL~;
    foreach (i,line : cache.state.previous.lines[:cache.state.previous.count])
    {
        if (!line_matches(line,request)) continue;
        work.use=line.downgrade()!; work.caller=line.clone()!;
        work.kind=PendingLineKind.PREVIOUS; work.previous=(uint)i; published=true; return work;
    }
    work.staged=retain_layout(cache.system,request.value,request.size,request.primary,request.fonts,request.options,request.force,request.boundaries)!;
    work.use=work.staged.downgrade()!; work.caller=work.staged.clone()!;
    work.kind=PendingLineKind.NEW; published=true; return work;
}
fn void publish_cached_line(LineCache* cache,PendingLine* work) @private
{
    if (work.kind==PendingLineKind.CURRENT) return;
    if (work.kind==PendingLineKind.PREVIOUS)
    { cache.state.current.lines[cache.state.current.count++]=cache.state.previous.lines[work.previous].take(); }
    else { cache.state.current.lines[cache.state.current.count++]=work.staged.take(); }
    cache.state.current.uses[cache.state.current.used++]=work.use;
    work.kind=PendingLineKind.CURRENT;
}
fn TextLine? cached_line(LineCache* cache,LineRequest* request) @private @noinline
{
    PendingLine work=prepare_cached_line(cache,request)!; defer work.dispose();
    publish_cached_line(cache,&work); return work.caller.take();
}
fn TextLine? LineCache.layout_line(&self,String value,float size,FontId id,LineOptions options={},LineForceWidth force={})
{
    line_cache_ok(self)!;
    LineRequest request=line_request(self.system,value,size,id,options,force)!;
    return cached_line(self,&request);
}
fn TextLine? LineCache.layout_line_runs(&self,String value,float size,FontIdRun[] entries,LineOptions options={},FontId empty_font={},LineForceWidth force={})
{
    line_cache_ok(self)!;
    LineRequest request=line_runs_request(self.system,value,size,entries,options,empty_font,force)!;
    return cached_line(self,&request);
}
