// Selected previous/current cache behavior adapts pinned GPUI line_layout.rs,
// Zed Industries, Apache-2.0. Bounds, typed frame indices and explicit C3 owners
// replace source growing maps and Arc ownership.
module text;
import platform;
const LINE_CACHE_FRAME_LIMIT=128;
const LINE_CACHE_USE_LIMIT=1024;
// Two full cache generations, retained views and staged transactions share these
// text-only pools. Other resource registries retain their original bounds.
const LINE_OBJECT_CAPACITY=512;
const LINE_LEASE_CAPACITY=4096;
excuse { LINE_CACHE_CLOSED, LINE_CACHE_MOVED, LINE_CACHE_INITIALIZED, STALE_LAYOUT_INDEX, LINE_CACHE_IDENTITY_EXHAUSTED, TEXT_TRANSACTION_ACTIVE, TEXT_TRANSACTION_CLOSED, TEXT_TRANSACTION_MOVED }
struct LineLayoutIndex { ulong cache,font_epoch,frame; uint position,wrapped_position; }
struct LineFrame @private
{
    TextLine[LINE_CACHE_FRAME_LIMIT] lines; uint count;
    WeakTextLine[LINE_CACHE_USE_LIMIT] uses; uint used;
    WrappedLine[LINE_CACHE_FRAME_LIMIT] wrapped; uint wrapped_count;
    WeakWrappedLine[LINE_CACHE_USE_LIMIT] wrapped_uses; uint wrapped_used;
}
fn void LineFrame.dispose(&self)
{
    for (uint i=self.wrapped_count;i>0;i--) self.wrapped[i-1].dispose();
    for (uint i=self.count;i>0;i--) self.lines[i-1].dispose();
    *self={};
}
struct LineCacheState @private { LineFrame current,previous; }
struct LineCache
{
    LineCache* anchor; TextSystem* system; LineCacheState* state;
    ulong identity,font_epoch,frame; uint thread; bool closed;
    WindowTextTransaction* transaction;
}
ulong next_line_cache_identity=1;
fn void? line_cache_owner_ok(LineCache* cache) @private
{
    if (!cache.anchor || cache.closed) return LINE_CACHE_CLOSED~;
    if (cache.anchor!=cache) return LINE_CACHE_MOVED~;
    if (cache.thread!=platform::thread_id()) return WRONG_THREAD~;
    if (!cache.state || !cache.identity || !cache.frame) return INVALID_TEXT~;
}
fn void? line_cache_ok(LineCache* cache) @private
{
    line_cache_owner_ok(cache)!; text_system_ok(cache.system)!;
    if (cache.font_epoch!=cache.system.epoch)
    {
        cache.state.current.dispose(); cache.state.previous.dispose();
        cache.font_epoch=cache.system.epoch;
    }
}
fn void? LineCache.init(&self,TextSystem* system)
{
    if (self.anchor) return LINE_CACHE_INITIALIZED~;
    if (!system) return TEXT_SYSTEM_CLOSED~;
    text_system_ok(system)!;
    if (next_line_cache_identity==ulong::max) return LINE_CACHE_IDENTITY_EXHAUSTED~;
    self.state=mem::new(LineCacheState); self.anchor=self; self.system=system;
    self.identity=next_line_cache_identity++; self.font_epoch=system.epoch;
    self.frame=1; self.thread=platform::thread_id();
}
fn void? LineCache.close(&self)
{
    line_cache_owner_ok(self)!;
    if (self.transaction) return TEXT_TRANSACTION_ACTIVE~;
    self.state.current.dispose(); self.state.previous.dispose();
    mem::free(self.state); self.state=null; self.closed=true;
}
fn void LineCache.dispose(&self) { if (self.anchor && !self.closed) self.close()!!; }
fn LineLayoutIndex? LineCache.layout_index(&self)
{ line_cache_ok(self)!; return {self.identity,self.font_epoch,self.frame,self.state.current.used,self.state.current.wrapped_used}; }
fn void? LineCache.finish_frame(&self)
{
    line_cache_owner_ok(self)!;
    if (self.transaction) return TEXT_TRANSACTION_ACTIVE~;
    line_cache_ok(self)!;
    if (self.frame==ulong::max) return LINE_CACHE_IDENTITY_EXHAUSTED~;
    self.state.previous.dispose();
    self.state.previous=self.state.current; self.state.current={}; self.frame++;
}
