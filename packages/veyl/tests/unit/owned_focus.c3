module owned_focus_checks;
import gpui @public, ownership, platform, std::io, libc;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("OWNED FOCUS V178 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void ownership()
{
    gpui::App app; app.init()!!;
    check(!app.focus_state,"Owned focus storage starts lazy");
    gpui::FocusHandle owner=app.focus_handle()!!; gpui::FocusId id=owner.id()!!;
    check(app.focus_state && app.live_resources==1 && !owner.info()!!.tab_index && !owner.info()!!.tab_stop,"New unbound handle has one app resource and pinned zero/false tab defaults");
    gpui::FocusHandle copied=owner; gpui::FocusHandle clone=owner.clone()!!;
    gpui::WeakFocusHandle weak=owner.downgrade()!!;
    owner.set_tab_index(-13)!!; clone.set_tab_stop(true)!!;
    check(clone.id()!!.equals(id) && clone.info()!!.tab_index==-13 && owner.info()!!.tab_stop,"Independent owner clones share physical focus identity and tab properties");
    check(@fault_is(app.close(),ownership::OWNERS_REMAIN),"Unbound focus owners block App closure");
    owner.release()!!;
    check(@fault_is(copied.info(),ownership::STALE_HANDLE) && clone.id()!!.equals(id),"Assignment aliases a lease; releasing it expires aliases while independent clone survives");
    gpui::FocusHandle upgraded=weak.upgrade()!!; clone.release()!!;
    gpui::FocusHandle moved=upgraded.take(); check(!upgraded.app && moved.id()!!.equals(id),"Take clears caller source and preserves its explicit owner lease");
    moved.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && !app.live_resources,"Final independent owner retires weak identity and its app resource");
    gpui::FocusHandle replacement=app.focus_handle()!!;
    check(!replacement.id()!!.equals(id) && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Reused object slots cannot revive old weak generations");
    uint thread=app.thread; app.thread++;
    check(@fault_is(replacement.info(),gpui::WRONG_THREAD) && @fault_is(replacement.clone(),gpui::WRONG_THREAD) && @fault_is(weak.upgrade(),gpui::WRONG_THREAD),"Optimized main-thread checks precede owning and weak registry access"); app.thread=thread;
    gpui::App copied_app=app; gpui::FocusHandle wrong=replacement; wrong.app=&copied_app;
    check(@fault_is(wrong.info(),gpui::APP_MOVED),"Moved parent App rejects before focus lease inspection");
    gpui::WeakFocusHandle last=replacement.downgrade()!!; replacement.release()!!; app.close()!!;
    check(!app.focus_state && @fault_is(last.upgrade(),gpui::APP_CLOSED),"App teardown frees lazy registry only after owners retire; old weak wrapper checks closed parent first");
}
fn void capacities()
{
    gpui::App app; app.init()!!;
    gpui::FocusHandle[64] objects;
    foreach (&owner : objects) *owner=app.focus_handle()!!;
    app.dirty=false; ulong[64] generations;
    foreach (i,slot : app.focus_state.leases.slots) generations[i]=slot.generation;
    check(@fault_is(app.focus_handle(),ownership::CAPACITY) && app.live_resources==64 && !app.dirty,"Fixed64 object exhaustion leaves app invalidation/resource counts unchanged");
    foreach (i,slot : app.focus_state.leases.slots) check(slot.generation==generations[i] && slot.alive,"Failed focus construction preserves every published object generation");
    foreach (&owner : objects) owner.release()!!;
    gpui::FocusHandle original=app.focus_handle()!!; gpui::WeakFocusHandle weak=original.downgrade()!!;
    gpui::FocusHandle[255] leases; foreach (&owner : leases) *owner=original.clone()!!;
    app.dirty=false; foreach (i,slot : app.focus_state.leases.slots) generations[i]=slot.generation;
    check(@fault_is(original.clone(),ownership::CAPACITY) && @fault_is(weak.upgrade(),ownership::CAPACITY) && @fault_is(app.focus_handle(),ownership::CAPACITY) && app.live_resources==1 && !app.dirty,"Fixed256 independent leases bound constructors/clones/weak upgrades without partial publication or invalidation");
    foreach (i,slot : app.focus_state.leases.slots) check(slot.generation==generations[i],"Failed lease-exhausted construction consumes no provisional object generation");
    leases[0].release()!!; gpui::FocusHandle recovered=weak.upgrade()!!; recovered.release()!!;
    for (uint i=1;i<255;i++) leases[i].release()!!;
    original.release()!!; app.close()!!;
}
fn void run()
{
    ownership(); capacities();
    io::printn("Owned focus V178 passed: lazy app registry, explicit aliases/clones/take/weak, shared tab properties, object/lease capacity rollback and optimized parent/thread guards");
}
