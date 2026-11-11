module text;
struct LineRequest @private { String value; uint size; Font primary; FontRuns fonts; LineOptions options; }
fn LineRequest? line_request(TextSystem* system,String value,uint size,FontId id,LineOptions options) @private
{
    Font font=system.get_font_for_id(id)!; valid(value,size)!; options=options.canonical()!;
    FontRuns fonts;
    if (value.len) { fonts.count=1; fonts.entries[0]={(uint)value.len,font}; }
    return {value,size,font,fonts,options};
}
fn LineRequest? line_runs_request(TextSystem* system,String value,uint size,FontIdRun[] entries,LineOptions options,FontId empty_font) @private
{
    valid(value,size)!; options=options.canonical()!;
    if (entries.len>FONT_RUN_LIMIT) return INVALID_TEXT~;
    if (!value.len && !entries.len) return line_request(system,value,size,empty_font,options);
    FontRun[FONT_RUN_LIMIT] converted;
    foreach (i,entry : entries) converted[i]={entry.length,system.get_font_for_id(entry.font)!};
    FontRuns fonts=font_runs(value,converted[:entries.len])!;
    if (!fonts.count) return INVALID_TEXT~;
    return {value,size,fonts.entries[0].font,fonts,options};
}
fn bool line_matches(TextLine line,LineRequest* request) @private
{
    if (!line.system) return false;
    TextLineData* data=line_resource(line)!!;
    return data.size==request.size && (String)data.storage[:data.length]==request.value &&
        same_font(data.primary,request.primary) && same_runs(data.fonts,request.fonts) && same_options(data.options,request.options);
}
fn TextLine? cached_line(LineCache* cache,LineRequest* request) @private @noinline
{
    foreach (line : cache.state.current.lines[:cache.state.current.count])
    { if (line_matches(line,request)) return line.clone(); }
    if (cache.state.current.count==LINE_CACHE_FRAME_LIMIT || cache.state.current.used==LINE_CACHE_USE_LIMIT) return TEXT_FULL~;
    foreach (&line : cache.state.previous.lines[:cache.state.previous.count])
    {
        if (!line_matches(*line,request)) continue;
        WeakTextLine use=line.downgrade()!; TextLine result=line.clone()!;
        cache.state.current.lines[cache.state.current.count++]=line.take();
        cache.state.current.uses[cache.state.current.used++]=use;
        return result;
    }
    TextLine staged=retain_layout(cache.system,request.value,request.size,request.primary,request.fonts,request.options)!;
    defer staged.dispose();
    WeakTextLine use=staged.downgrade()!; TextLine result=staged.clone()!;
    cache.state.current.lines[cache.state.current.count++]=staged.take();
    cache.state.current.uses[cache.state.current.used++]=use;
    return result;
}
fn TextLine? LineCache.layout_line(&self,String value,uint size,FontId id,LineOptions options={})
{
    line_cache_ok(self)!;
    LineRequest request=line_request(self.system,value,size,id,options)!;
    return cached_line(self,&request);
}
fn TextLine? LineCache.layout_line_runs(&self,String value,uint size,FontIdRun[] entries,LineOptions options={},FontId empty_font={})
{
    line_cache_ok(self)!;
    LineRequest request=line_runs_request(self.system,value,size,entries,options,empty_font)!;
    return cached_line(self,&request);
}
