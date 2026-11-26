// V284: text-sized ownership bounds retain checked lease identity and rollback.
module text_capacity_checks;
import text @public, ownership, ownership::bounded_lease @public, fractional_text_checks, std::io;
alias checks=module fractional_text_checks;
struct Probe { uint* drops; }
fn void Probe.dispose(&self) { (*self.drops)++; }
alias Pool=bounded_lease::Registry{Probe,512,4096};
alias Token=bounded_lease::Owner{Probe,512,4096};
alias Weak=bounded_lease::Weak{Probe,512,4096};
fn void pool_bounds() @noinline
{
    uint drops; Pool* pool=mem::new(Pool); defer mem::free(pool);
    Token[512] objects;
    foreach (&token : objects) *token=pool.new({&drops})!!;
    checks::check(checks::@fault_is(pool.new({&drops}),ownership::CAPACITY),"Text pool admits512 objects and rejects513 without adopting caller payload");
    Weak weak=objects[0].downgrade()!!; Weak forged=weak; forged.slot=513;
    checks::check(checks::@fault_is(forged.upgrade(),ownership::STALE_HANDLE),"Forged weak beyond explicit pool rejects before indexing");
    Token alias_token=objects[0]; objects[0].release()!!;
    checks::check(checks::@fault_is(alias_token.clone(),ownership::STALE_HANDLE) && checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Assignment aliases the retired lease and weak identity expires");
    objects[0]=pool.new({&drops})!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Text slot reuse cannot revive weak generation");
    foreach (&token : objects) token.release()!!;
    checks::check(drops==513,"Each adopted object disposes once");
    Token root=pool.new({&drops})!!; Token[] pins=mem::new_array(Token,4095); defer mem::free(pins);
    foreach (&token : pins) *token=root.clone()!!;
    checks::check(checks::@fault_is(root.clone(),ownership::CAPACITY) && checks::@fault_is(pool.new({&drops}),ownership::CAPACITY),"4096-lease exhaustion rejects clone and rolls back partial object admission");
    foreach (&token : pins) token.release()!!;
    Token moved=root.take(); checks::check(!root.registry && pool.slots[0].strong==1,"Explicit take clears source and clone release balances strong counts");
    Pool* copied=mem::new(Pool); defer mem::free(copied); *copied=*pool;
    checks::check(checks::@fault_is(copied.close(),ownership::REGISTRY_MOVED),"Moved explicit pool header rejects close");
    Token redirected=moved; redirected.registry=copied;
    checks::check(checks::@fault_is(redirected.clone(),ownership::STALE_HANDLE),"Moved header rejects owner resolution");
    moved.release()!!; pool.close()!!;
    pool.slots[0].generation=ulong::max;
    checks::check(checks::@fault_is(pool.new({&drops}),ownership::GENERATION_EXHAUSTED),"Object generation exhaustion remains a runtime fault");
    pool.slots[0].generation=0;
    foreach (&entry : pool.leases) entry.generation=ulong::max;
    checks::check(checks::@fault_is(pool.new({&drops}),ownership::CAPACITY) && !pool.slots[0].alive,"Exhausted lease generations reject publication and restore dead object slot");
    Pool* fresh=mem::new(Pool); defer mem::free(fresh);
    ulong identity=bounded_lease::next_registry_identity{Probe,512,4096};
    bounded_lease::next_registry_identity{Probe,512,4096}=ulong::max;
    checks::check(checks::@fault_is(fresh.new({&drops}),ownership::GENERATION_EXHAUSTED) && !fresh.anchor,"Registry identity exhaustion rejects before publishing header");
    bounded_lease::next_registry_identity{Probe,512,4096}=identity;
}
fn void two_generations() @noinline
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    for (uint generation=0;generation<2;generation++)
    {
        for (uint i=0;i<text::LINE_CACHE_FRAME_LIMIT;i++)
        {
            text::LineResource raw={mem::new(text::TextLineData)};
            text::TextLine line={&system,system.state.lines.new(raw)!!};
            text::WrappedLineResource wrapped={mem::new(text::WrappedLineData)}; wrapped.data.original=line.clone()!!;
            text::WrappedLine wrapper={&system,system.state.wrapped_lines.new(wrapped)!!};
            service.cache.state.current.lines[i]=line.take();
            service.cache.state.current.wrapped[i]=wrapper.take();
            service.cache.state.current.count++; service.cache.state.current.wrapped_count++;
        }
        if (!generation) service.finish_frame()!!;
    }
    text::TextLine original=service.cache.state.previous.lines[0].clone()!!;
    text::StyledTextLine[text::LINE_OBJECT_CAPACITY] styles;
    foreach (&style : styles)
    {
        text::StyledTextLineResource resource={mem::new(text::StyledTextLineData)};
        resource.data.original=original.clone()!!;
        *style={&system,system.state.styled_lines.new(resource)!!};
    }
    text::LineCacheState* saved=service.cache.state;
    text::LineOwner first=saved.previous.lines[0].token;
    text::WindowTextTransaction transaction; transaction.begin(&service)!!;
    checks::check(service.cache.state.current.count==128 && service.cache.state.previous.count==128 && service.cache.state.current.wrapped_count==128 && service.cache.state.previous.wrapped_count==128,"Two complete128-entry raw/wrapped generations clone with512 retained style owners");
    transaction.rollback()!!;
    checks::check(service.cache.state==saved && saved.previous.lines[0].token.lease==first.lease && saved.previous.lines[0].token.generation==first.generation,"Rollback restores original full cache and exact lease identities");
    foreach (&style : styles) style.release()!!;
    original.release()!!; service.close()!!; system.close()!!;
}
fn void run()
{
    pool_bounds(); two_generations();
    io::printn("Text capacity V284 passed:512 objects/4096 leases, adversarial identity/generation/moved/weak guards, two128-entry generations plus retained styles and transactional rollback");
}
