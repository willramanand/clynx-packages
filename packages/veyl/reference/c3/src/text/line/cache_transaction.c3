// Original checked text-frame transaction. Both generations have explicit
// owners. Assignment only transfers ownership where the source is cleared.
module text;
import platform;
struct WindowTextTransaction
{
    WindowTextTransaction* anchor; WindowTextSystem* service;
    LineCacheState* original; ulong cache_identity,font_epoch,frame;
    uint thread; bool active;
}
fn void? clone_transaction_frame(LineFrame* source,LineFrame* target) @private
{
    // Weak use indices identify resources, and remain valid through the owned
    // original frame even when working owners are transferred by reuse.
    target.used=source.used; target.uses=source.uses;
    target.wrapped_used=source.wrapped_used; target.wrapped_uses=source.wrapped_uses;
    foreach (line : source.lines[:source.count])
    {
        TextLine copy;
        if (line.system) copy=line.clone()!;
        target.lines[target.count++]=copy.take();
    }
    foreach (line : source.wrapped[:source.wrapped_count])
    {
        WrappedLine copy;
        if (line.system) copy=line.clone()!;
        target.wrapped[target.wrapped_count++]=copy.take();
    }
}
fn void? text_transaction_ok(WindowTextTransaction* transaction) @private
{
    if (!transaction.anchor || !transaction.active) return TEXT_TRANSACTION_CLOSED~;
    if (transaction.anchor!=transaction) return TEXT_TRANSACTION_MOVED~;
    if (transaction.thread!=platform::thread_id()) return WRONG_THREAD~;
    LineCache* cache=&transaction.service.cache;
    line_cache_owner_ok(cache)!; text_system_ok(cache.system)!;
    if (cache.identity!=transaction.cache_identity || cache.transaction!=transaction || !transaction.original) return TEXT_TRANSACTION_CLOSED~;
}
fn void? WindowTextTransaction.begin(&self,WindowTextSystem* service)
{
    if (self.anchor && self.anchor!=self) return TEXT_TRANSACTION_MOVED~;
    if (self.active) return TEXT_TRANSACTION_ACTIVE~;
    if (!service) return LINE_CACHE_CLOSED~;
    LineCache* cache=&service.cache; line_cache_owner_ok(cache)!;
    if (cache.transaction) return TEXT_TRANSACTION_ACTIVE~;
    line_cache_ok(cache)!;
    LineCacheState* working=mem::new(LineCacheState); bool published=false;
    defer
    {
        if (!published) { working.current.dispose(); working.previous.dispose(); mem::free(working); }
    }
    clone_transaction_frame(&cache.state.current,&working.current)!;
    clone_transaction_frame(&cache.state.previous,&working.previous)!;
    self.anchor=self; self.service=service; self.original=cache.state;
    self.cache_identity=cache.identity; self.font_epoch=cache.font_epoch;
    self.frame=cache.frame; self.thread=platform::thread_id(); self.active=true;
    cache.state=working; cache.transaction=self; published=true;
}
fn void? WindowTextTransaction.preflight_commit(&self)
{
    text_transaction_ok(self)!;
    LineCache* cache=&self.service.cache;
    if (cache.font_epoch!=self.font_epoch || cache.system.epoch!=self.font_epoch || cache.frame!=self.frame) return STALE_LAYOUT_INDEX~;
    if (cache.frame==ulong::max) return LINE_CACHE_IDENTITY_EXHAUSTED~;
}
fn void? WindowTextTransaction.commit(&self)
{
    self.preflight_commit()!;
    LineCache* cache=&self.service.cache;
    // Preflight exhausted every checked failure before ownership publication.
    cache.transaction=null; cache.finish_frame()!!;
    self.original.current.dispose(); self.original.previous.dispose();
    mem::free(self.original); self.original=null; self.active=false;
}
fn void? WindowTextTransaction.rollback(&self)
{
    text_transaction_ok(self)!;
    LineCache* cache=&self.service.cache;
    cache.state.current.dispose(); cache.state.previous.dispose(); mem::free(cache.state);
    cache.state=self.original; self.original=null;
    cache.font_epoch=self.font_epoch; cache.frame=self.frame;
    cache.transaction=null; self.active=false;
}
fn void WindowTextTransaction.dispose(&self) { if (self.active) self.rollback()!!; }
