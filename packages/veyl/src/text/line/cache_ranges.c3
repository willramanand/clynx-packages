module text;
fn bool same_line_token(WeakTextLine a,WeakTextLine b) @private
{
    return a.system==b.system && a.token.registry==b.token.registry && a.token.registry_identity==b.token.registry_identity &&
        a.token.slot==b.token.slot && a.token.generation==b.token.generation;
}
fn int frame_line(LineFrame* frame,WeakTextLine use) @private
{
    foreach (i,line : frame.lines[:frame.count])
    { if (line.system && same_line_token(line.downgrade()!!,use)) return (int)i; }
    return -1;
}
fn bool valid_layout_index(LineCache* cache,LineLayoutIndex index,ulong frame) @private
{ return index.cache==cache.identity && index.font_epoch==cache.font_epoch && index.frame==frame; }
fn void? LineCache.truncate_layouts(&self,LineLayoutIndex index)
{
    line_cache_ok(self)!;
    if (!valid_layout_index(self,index,self.frame)) return STALE_LAYOUT_INDEX~;
    if (index.position>self.state.current.used) return INVALID_TEXT~;
    self.state.current.used=index.position;
}
fn void? LineCache.reuse_layouts(&self,LineLayoutIndex start,LineLayoutIndex end)
{
    line_cache_ok(self)!;
    if (!valid_layout_index(self,start,self.frame-1) || !valid_layout_index(self,end,self.frame-1)) return STALE_LAYOUT_INDEX~;
    if (start.position>end.position || end.position>self.state.previous.used) return INVALID_TEXT~;
    uint count=end.position-start.position;
    if (count>LINE_CACHE_USE_LIMIT-self.state.current.used) return TEXT_FULL~;
    bool[LINE_CACHE_FRAME_LIMIT] selected; uint needed;
    for (uint i=start.position;i<end.position;i++)
    {
        WeakTextLine use=self.state.previous.uses[i];
        if (frame_line(&self.state.current,use)>=0) continue;
        int index=frame_line(&self.state.previous,use);
        if (index<0) return INVALID_TEXT~;
        if (!selected[index]) { selected[index]=true; needed++; }
    }
    if (needed>LINE_CACHE_FRAME_LIMIT-self.state.current.count) return TEXT_FULL~;
    foreach (i,take : selected)
    {
        if (take) self.state.current.lines[self.state.current.count++]=self.state.previous.lines[i].take();
    }
    for (uint i=start.position;i<end.position;i++) self.state.current.uses[self.state.current.used++]=self.state.previous.uses[i];
}
