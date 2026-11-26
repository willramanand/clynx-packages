// Wrapped frame reuse adapts pinned GPUI LineLayoutCache, Zed Industries,
// Apache-2.0. Clamp-aware keys and atomic base/wrapper admission are C3 policy.
module text;
fn bool wrapped_matches(WrappedLine line,LineRequest* request,LineWrapOptions options) @private
{
    if (!line.system) return false;
    WrappedLineData* data=wrapped_line_resource(line)!!;
    return same_line_wrap(data.options,options) && line_matches(data.original,request);
}
fn WrappedLine? cached_wrapped_line(LineCache* cache,LineRequest* request,LineWrapOptions options) @private @noinline
{
    foreach (line : cache.state.current.wrapped[:cache.state.current.wrapped_count])
    { if (wrapped_matches(line,request,options)) return line.clone(); }
    if (cache.state.current.wrapped_count==LINE_CACHE_FRAME_LIMIT || cache.state.current.wrapped_used==LINE_CACHE_USE_LIMIT) return TEXT_FULL~;
    foreach (&line : cache.state.previous.wrapped[:cache.state.previous.wrapped_count])
    {
        if (!wrapped_matches(*line,request,options)) continue;
        WeakWrappedLine use=line.downgrade()!; WrappedLine result=line.clone()!;
        cache.state.current.wrapped[cache.state.current.wrapped_count++]=line.take();
        cache.state.current.wrapped_uses[cache.state.current.wrapped_used++]=use;
        return result;
    }
    PendingLine base=prepare_cached_line(cache,request)!; defer base.dispose();
    WrappedLine staged=base.caller.wrap(options)!; defer staged.dispose();
    WeakWrappedLine use=staged.downgrade()!; WrappedLine result=staged.clone()!;
    publish_cached_line(cache,&base);
    cache.state.current.wrapped[cache.state.current.wrapped_count++]=staged.take();
    cache.state.current.wrapped_uses[cache.state.current.wrapped_used++]=use;
    return result;
}
fn WrappedLine? LineCache.layout_wrapped_line(&self,String value,float size,FontId id,LineWrapOptions wrap={},LineOptions options={})
{
    line_cache_ok(self)!; wrap=wrap.canonical()!;
    LineRequest request=line_request(self.system,value,size,id,options)!;
    return cached_wrapped_line(self,&request,wrap);
}
fn WrappedLine? LineCache.layout_wrapped_line_runs(&self,String value,float size,FontIdRun[] entries,LineWrapOptions wrap={},LineOptions options={},FontId empty_font={})
{
    line_cache_ok(self)!; wrap=wrap.canonical()!;
    LineRequest request=line_runs_request(self.system,value,size,entries,options,empty_font)!;
    return cached_wrapped_line(self,&request,wrap);
}
