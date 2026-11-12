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
    gpui::WeakFocusHandle same=clone.downgrade()!!;
    check(weak.id()!!.equals(id) && weak.equals(same)!!,"V239 copied weak identity compares without acquiring an owner");
    owner.set_tab_index(-13)!!; clone.set_tab_stop(true)!!;
    check(clone.id()!!.equals(id) && clone.info()!!.tab_index==-13 && owner.info()!!.tab_stop,"Independent owner clones share physical focus identity and tab properties");
    check(@fault_is(app.close(),ownership::OWNERS_REMAIN),"Unbound focus owners block App closure");
    owner.release()!!;
    check(@fault_is(copied.info(),ownership::STALE_HANDLE) && clone.id()!!.equals(id),"Assignment aliases a lease; releasing it expires aliases while independent clone survives");
    gpui::FocusHandle upgraded=weak.upgrade()!!; clone.release()!!;
    gpui::FocusHandle moved=upgraded.take(); check(!upgraded.app && moved.id()!!.equals(id),"Take clears caller source and preserves its explicit owner lease");
    moved.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && !app.live_resources,"Final independent owner retires weak identity and its app resource");
    check(weak.id()!!.equals(id) && weak.equals(same)!!,"V239 matching retired weak generations still compare while the parent header lives");
    gpui::FocusHandle replacement=app.focus_handle()!!;
    check(!replacement.id()!!.equals(id) && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Reused object slots cannot revive old weak generations");
    check(!weak.equals(replacement.downgrade()!!)!! && weak.id()!!.equals(id),"V239 replacement generation differs without invalidating copied retired identity");
    uint thread=app.thread; app.thread++;
    check(@fault_is(replacement.info(),gpui::WRONG_THREAD) && @fault_is(replacement.clone(),gpui::WRONG_THREAD) && @fault_is(weak.upgrade(),gpui::WRONG_THREAD),"Optimized main-thread checks precede owning and weak registry access"); app.thread=thread;
    app.thread++;
    check(@fault_is(weak.id(),gpui::WRONG_THREAD) && @fault_is(weak.equals(same),gpui::WRONG_THREAD),"V239 weak equality checks main-thread ownership even for retired self identity"); app.thread=thread;
    gpui::App copied_app=app; gpui::FocusHandle wrong=replacement; wrong.app=&copied_app;
    check(@fault_is(wrong.info(),gpui::APP_MOVED),"Moved parent App rejects before focus lease inspection");
    gpui::WeakFocusHandle moved_weak=weak; moved_weak.app=&copied_app;
    check(@fault_is(moved_weak.id(),gpui::APP_MOVED) && @fault_is(weak.equals(moved_weak),gpui::APP_MOVED),"V239 both equality operands reject moved parents before registry access");
    gpui::WeakFocusHandle last=replacement.downgrade()!!; replacement.release()!!; app.close()!!;
    check(!app.focus_state && @fault_is(last.upgrade(),gpui::APP_CLOSED),"App teardown frees lazy registry only after owners retire; old weak wrapper checks closed parent first");
    check(@fault_is(last.id(),gpui::APP_CLOSED) && @fault_is(last.equals(last),gpui::APP_CLOSED),"V239 closed App rejects weak identity before touching its freed registry");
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
    check(weak.equals(weak)!! && weak.id()!!.equals(original.id()!!) && !app.dirty,"V239 weak equality and copied ID consume no lease at full256 capacity");
    foreach (i,slot : app.focus_state.leases.slots) check(slot.generation==generations[i],"Failed lease-exhausted construction consumes no provisional object generation");
    leases[0].release()!!; gpui::FocusHandle recovered=weak.upgrade()!!; recovered.release()!!;
    for (uint i=1;i<255;i++) leases[i].release()!!;
    original.release()!!; app.close()!!;
}
fn void weak_identity_admission()
{
    gpui::WeakFocusHandle empty;
    check(@fault_is(empty.id(),ownership::STALE_HANDLE),"V239 empty weak wrapper is not an identity");
    gpui::App app; app.init()!!; gpui::App foreign; foreign.init()!!;
    gpui::FocusHandle a=app.focus_handle()!!; gpui::FocusHandle b=foreign.focus_handle()!!;
    gpui::WeakFocusHandle weak=a.downgrade()!!; gpui::WeakFocusHandle other=b.downgrade()!!;
    check(!weak.equals(other)!! && !other.equals(weak)!!,"V239 independently checked live foreign App weak identities compare false");
    gpui::WeakFocusHandle malformed=weak; malformed.token.slot=0;
    check(@fault_is(malformed.id(),ownership::STALE_HANDLE),"V239 zero weak slot is not an issued identity");
    malformed=weak; malformed.token.slot=65;
    check(@fault_is(malformed.equals(weak),ownership::STALE_HANDLE),"V239 out of range weak slot rejects before index access");
    malformed=weak; malformed.token.generation=0;
    check(@fault_is(malformed.id(),ownership::STALE_HANDLE),"V239 zero generation is not an issued identity");
    malformed=weak; malformed.token.generation++;
    check(@fault_is(malformed.id(),ownership::STALE_HANDLE),"V239 future unissued generation is not an identity");
    malformed=weak; malformed.token.registry_identity++;
    check(@fault_is(malformed.id(),ownership::STALE_HANDLE),"V239 registry identity mismatch rejects copied weak token");
    malformed=weak; malformed.token.registry=other.token.registry;
    check(@fault_is(malformed.id(),ownership::STALE_HANDLE),"V239 foreign token registry is rejected without dereferencing it");
    malformed=weak; malformed.app_identity++;
    check(@fault_is(malformed.id(),gpui::WRONG_APP),"V239 parent App identity mismatch rejects before registry access");
    gpui::FocusLeases* anchor=app.focus_state.leases.anchor; app.focus_state.leases.anchor=null;
    check(@fault_is(weak.id(),ownership::STALE_HANDLE),"V239 moved registry header rejects nonacquiring identity"); app.focus_state.leases.anchor=anchor;
    a.release()!!; b.release()!!; app.close()!!; foreign.close()!!;
}
fn void run()
{
    ownership(); capacities(); weak_identity_admission();
    io::printn("Owned focus V178 passed: lazy app registry, explicit aliases/clones/take/weak, shared tab properties, object/lease capacity rollback and optimized parent/thread guards");
}
