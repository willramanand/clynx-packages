module window_text_transaction_checks;
import text @public, gpui @public, fractional_text_checks, ownership;
alias checks=module fractional_text_checks;
// Original synthetic resources exercise ownership without a platform font or
// native layout. Each resource has ordinary checked TextLine/ WrappedLine leases.
fn text::TextLine line(text::TextSystem* system)
{
    text::LineResource resource={mem::new(text::TextLineData)};
    return {system,system.state.lines.new(resource)!!};
}
fn void frames() @noinline
{
    text::TextSystem system; system.init()!!;
    text::WindowTextSystem service; service.init(&system)!!;
    text::TextLine previous=line(&system); text::TextLine current=line(&system);
    text::WrappedLineResource wrapped_resource={mem::new(text::WrappedLineData)};
    wrapped_resource.data.original=previous.clone()!!;
    text::WrappedLine wrapped={&system,system.state.wrapped_lines.new(wrapped_resource)!!};
    text::WeakWrappedLine wrapped_weak=wrapped.downgrade()!!;
    service.cache.state.current.wrapped[0]=wrapped.take(); service.cache.state.current.wrapped_count=1;
    service.cache.state.current.wrapped_uses[0]=wrapped_weak; service.cache.state.current.wrapped_used=1;
    text::WeakTextLine previous_weak=previous.downgrade()!!; text::WeakTextLine current_weak=current.downgrade()!!;
    service.cache.state.current.lines[0]=previous.take(); service.cache.state.current.count=1;
    service.cache.state.current.uses[0]=previous_weak; service.cache.state.current.used=1;
    text::LineLayoutIndex start={service.cache.identity,service.cache.font_epoch,service.cache.frame,0,0};
    text::LineLayoutIndex end=service.layout_index()!!; service.finish_frame()!!;
    service.cache.state.current.lines[0]=current.take(); service.cache.state.current.count=1;
    service.cache.state.current.uses[0]=current_weak; service.cache.state.current.used=1;
    text::LineOwner original_previous=service.cache.state.previous.lines[0].token;
    text::LineOwner original_current=service.cache.state.current.lines[0].token;
    text::WrappedLineOwner original_wrapped=service.cache.state.previous.wrapped[0].token;
    text::LineCacheState* original=service.cache.state;
    text::WindowTextTransaction transaction; transaction.begin(&service)!!;
    checks::check(checks::@fault_is(service.close(),text::TEXT_TRANSACTION_ACTIVE) && system.state.window_services==1,"Active transaction prevents service detachment");
    text::WindowTextTransaction copied=transaction;
    checks::check(checks::@fault_is(copied.rollback(),text::TEXT_TRANSACTION_MOVED),"Copied transaction cannot roll back its owner's journal");
    text::WindowTextTransaction nested;
    checks::check(checks::@fault_is(nested.begin(&service),text::TEXT_TRANSACTION_ACTIVE),"Nested text transaction rejects before cloning");
    service.reuse_layouts(start,end)!!;
    text::LineLayoutIndex truncate=service.layout_index()!!; truncate.position=0;
    truncate.wrapped_position=0; service.truncate_layouts(truncate)!!; transaction.rollback()!!;
    checks::check(service.cache.state==original && service.cache.state.previous.lines[0].token.lease==original_previous.lease && service.cache.state.previous.lines[0].token.generation==original_previous.generation && service.cache.state.current.lines[0].token.lease==original_current.lease && service.cache.state.current.used==1 && service.cache.state.previous.used==1,"Abort after reuse/truncate restores both generations and original owner leases");
    text::TextLine upgraded=previous_weak.upgrade()!!; upgraded.dispose();
    checks::check(service.cache.state.previous.wrapped[0].token.lease==original_wrapped.lease && service.cache.state.previous.wrapped[0].token.generation==original_wrapped.generation && service.cache.state.previous.wrapped_used==1,"Rollback restores the original wrapped lease and use indices");
    text::WrappedLine wrapped_upgraded=wrapped_weak.upgrade()!!; wrapped_upgraded.dispose();
    transaction.begin(&service)!!; ulong frame=service.cache.frame;
    service.reuse_layouts(start,end)!!; transaction.preflight_commit()!!; transaction.commit()!!;
    checks::check(service.cache.frame==frame+1 && !service.cache.state.current.used && service.cache.state.previous.used==2 && checks::@fault_is(transaction.commit(),text::TEXT_TRANSACTION_CLOSED),"Successful commit rotates exactly once and retains reused owners");
    service.cache.frame=ulong::max; transaction.begin(&service)!!;
    checks::check(checks::@fault_is(transaction.preflight_commit(),text::LINE_CACHE_IDENTITY_EXHAUSTED) && checks::@fault_is(transaction.commit(),text::LINE_CACHE_IDENTITY_EXHAUSTED),"Generation exhaustion preflights before cache rotation");
    transaction.rollback()!!; checks::check(service.cache.frame==ulong::max,"Exhausted transaction still rolls back");
    service.cache.frame=3; transaction.begin(&service)!!; ulong epoch=service.cache.font_epoch;
    system.clear()!!;
    checks::check(checks::@fault_is(transaction.preflight_commit(),text::STALE_LAYOUT_INDEX),"Parent epoch changes invalidate commit before publication");
    transaction.rollback()!!;
    checks::check(service.cache.font_epoch==epoch,"Rollback restores saved cache epoch before ordinary stale-cache cleanup");
    service.close()!!; system.close()!!;
}
fn void clone_capacity() @noinline
{
    text::TextSystem system; system.init()!!;
    text::WindowTextSystem service; service.init(&system)!!;
    uint attachments=system.state.window_services; system.state.window_services=uint::max;
    text::WindowTextSystem rejected;
    checks::check(checks::@fault_is(rejected.init(&system),text::TEXT_FULL) && !rejected.cache.anchor,"Attachment overflow rejects before publishing a cache");
    system.state.window_services=attachments;
    text::TextLine first=line(&system); text::TextLine second=line(&system);
    text::TextLine[] held=mem::new_array(text::TextLine,text::LINE_LEASE_CAPACITY-3); defer mem::free(held);
    foreach (&entry : held) *entry=first.clone()!!;
    service.cache.state.current.lines[0]=first.take(); service.cache.state.current.count=1;
    service.cache.state.previous.lines[0]=second.take(); service.cache.state.previous.count=1;
    text::LineCacheState* original=service.cache.state;
    text::WindowTextTransaction transaction;
    checks::check(checks::@fault_is(transaction.begin(&service),ownership::CAPACITY) && service.cache.state==original && !service.cache.transaction && !transaction.active,"Snapshot clone exhaustion cleans partial owners and preserves original frames");
    foreach (&entry : held) entry.dispose();
    transaction.begin(&service)!!; transaction.dispose();
    service.close()!!; system.close()!!;
}
fn void parent_binding() @noinline
{
    gpui::App app; app.init()!!; text::TextSystem system; system.init()!!;
    checks::check(!app.text_system_binding()!!.found,"Unbound app returns an absent checked text binding");
    app.bind_text_system(&system)!!; gpui::TextSystemBinding binding=app.text_system_binding()!!;
    gpui::MissingGlyphBridge* bridge=gpui::missing_bridge(&app)!!;
    gpui::prepare_missing_worker(bridge)!!; app.cancel_tasks()!!;
    checks::check(bridge.finished && app.text_system_binding()!!.identity==binding.identity,"Checked text binding remains available after reporting worker shutdown");
    text::WindowTextSystem service; service.init(&system)!!;
    checks::check(binding.found && binding.system==&system && binding.identity && checks::@fault_is(app.unbind_text_system(),ownership::OWNERS_REMAIN) && app.text_system_binding()!!.identity==binding.identity,"Empty service blocks unbind before reporting or binding ownership changes");
    service.close()!!; app.unbind_text_system()!!;
    checks::check(!app.text_system_binding()!!.found,"Detached service permits complete text unbinding");
    app.close()!!; system.close()!!;
}
fn void run() { frames(); clone_capacity(); parent_binding(); }
