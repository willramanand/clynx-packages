module action_value_checks;
import gpui @public,gpui::typed_action,gpui::unit_action,ownership,std::io,libc,std::thread;
struct Number {long value;}
struct Other {long value;}
struct Unit {char marker;}
struct Trace {uint clones,drops;bool fail_clone;}
struct Owned {String text;Trace* trace;}
excuse {CLONE_FAULT}
fn bool Number.equals(self,Number other)=>self.value==other.value;
fn bool Other.equals(self,Other other)=>self.value==other.value;
fn bool Owned.equals(self,Owned other)=>self.text==other.text;
fn Owned? Owned.clone(self)
{self.trace.clones++;if(self.trace.fail_clone)return CLONE_FAULT~;return {self.text.copy(mem),self.trace};}
fn void Owned.dispose(&self){self.trace.drops++;mem::free(self.text);*self={};}
fn void check(bool value,String message)
{if(!value){io::eprintfn("ACTION VALUE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
alias NumberView=typed_action::View{Number};
alias OwnedView=typed_action::View{Owned};
NumberView escaped;OwnedView escaped_owned;
struct Foreign {gpui::ActionOwner owner;gpui::WeakAction weak;bool rejected;}
fn int foreign_access(void* argument)
{
    Foreign* state=argument;
    state.rejected=@fault_is(state.owner.concrete_type(),gpui::WRONG_THREAD) &&
        @fault_is(state.owner.clone(),gpui::WRONG_THREAD) && @fault_is(state.weak.upgrade(),gpui::WRONG_THREAD) &&
        @fault_is(state.owner.release(),gpui::WRONG_THREAD);return 0;
}
fn void plain_and_scopes()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;
    check(gpui::App::size<=65536 && !app.action_catalog,"App action catalog stays lazy and App header bounded");
    gpui::ActionType number=typed_action::declare{Number}(app,{.name="Number",.namespace_name="test",.no_json=true})!!;
    gpui::ActionType other=typed_action::declare{Other}(app,{.name="Other",.no_json=true})!!;
    gpui::ActionOwner a=typed_action::create{Number}(number,{7})!!;
    gpui::ActionOwner b=typed_action::create{Number}(number,{7})!!;
    gpui::ActionOwner c=typed_action::create{Number}(number,{8})!!;
    gpui::ActionOwner different=typed_action::create{Other}(other,{7})!!;
    check(a.equals(b)!! && !a.equals(c)!! && !a.equals(different)!!,"Concrete type plus payload equality");
    gpui::ActionOwner alias_owner=a;gpui::WeakAction weak=a.downgrade()!!;
    gpui::ActionOwner upgrade=weak.upgrade()!!;
    gpui::@with_action(a;gpui::ActionView view)
    {
        escaped=typed_action::downcast{Number}(view)!!;
        check(escaped.read()!!.value==7,"Checked typed read");
        check(@fault_is(typed_action::downcast{Other}(view),gpui::ACTION_TYPE_MISMATCH),"Wrong concrete downcast rejects");
        a.release()!!;check(escaped.read()!!.value==7,"Private scope pin survives caller release");
    }!!;
    check(@fault_is(escaped.read(),ownership::STALE_HANDLE),"Escaped scope cannot reuse retired lease");
    check(@fault_is(alias_owner.clone(),ownership::STALE_HANDLE),"Assigned alias does not retain");
    gpui::ActionOwner moved=upgrade.take();check(!upgrade.app,"Take clears original owner");
    check(@fault_is(app.close(),ownership::OWNERS_REMAIN),"App close retains live payloads");
    Foreign state={moved,weak,false};thread::Thread worker;worker.create(&foreign_access,&state)!!;worker.join()!!;
    check(state.rejected,"Actual foreign thread rejects read clone weak upgrade and release");
    moved.release()!!;check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final release invalidates weak generation");
    gpui::ActionOwner reused=typed_action::create{Number}(number,{9})!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Slot reuse cannot resurrect weak");
    gpui::App app_copy=*app;gpui::ActionType forged=number;forged.app=&app_copy;
    Number value={3};check(@fault_is(typed_action::adopt{Number}(forged,&value),gpui::APP_MOVED) && value.value==3,"Moved App rejects admission without taking payload");
    reused.release()!!;b.release()!!;c.release()!!;different.release()!!;
    app.close_action_catalog()!!;
    check(@fault_is(typed_action::create{Number}(number,{4}),gpui::ACTION_CATALOG_CLOSED),"Closed catalog rejects creation");
    app.close()!!;check(@fault_is(weak.upgrade(),gpui::APP_CLOSED),"Stale weak checks closed App before retired service");
}
fn void owned_and_capacity()
{
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init()!!;Trace trace;
    gpui::ActionType type=typed_action::declare{Owned}(app,{.name="Owned",.no_json=true})!!;
    Owned source={"alpha".copy(mem),&trace};gpui::ActionOwner a=typed_action::adopt{Owned}(type,&source)!!;
    check(!source.trace && !trace.clones,"Adoption takes owner only after admission");
    gpui::ActionOwner b=a.clone()!!;check(trace.clones==1 && a.equals(b)!!,"Public clone performs concrete clone");
    gpui::@with_action(a;gpui::ActionView view)
    {
        escaped_owned=typed_action::downcast{Owned}(view)!!;Owned copy=escaped_owned.clone_owned()!!;
        check(trace.clones==2 && copy.text=="alpha","Owned downcast explicitly clones");
        copy.text[0]='A';check(copy.text=="Alpha","Cloned string owns writable independent data");
        copy.dispose();
    }!!;
    // Distinct semantic clones must have independent allocations, not merely a
    // shared pointer with a counter. Clone a view and mutate only that clone.
    gpui::@with_action(b;gpui::ActionView view)
    {Owned copy=typed_action::downcast{Owned}(view)!!.clone_owned()!!;check(copy.text=="alpha","Earlier clone remains unchanged");copy.dispose();}!!;
    check(a.equals(b)!!,"Mutating an explicit owned clone leaves both immutable actions unchanged");
    trace.fail_clone=true;uint drops=trace.drops;
    check(@fault_is(a.clone(),CLONE_FAULT) && trace.drops==drops,"Clone failure leaves original and no new owner");trace.fail_clone=false;
    gpui::ActionOwner[126] fillers;
    foreach(&owner:fillers)*owner=a.clone()!!;
    Owned rejected={"kept".copy(mem),&trace};
    check(@fault_is(typed_action::adopt{Owned}(type,&rejected),ownership::CAPACITY) && rejected.text=="kept","Capacity failure does not take caller owner");
    drops=trace.drops;
    check(@fault_is(a.clone(),ownership::CAPACITY) && trace.drops==drops+1,"Clone admission rollback disposes semantic copy exactly once");
    rejected.dispose();foreach(&owner:fillers)owner.release()!!;
    a.release()!!;b.release()!!;check(app.live_resources==0 && trace.drops==trace.clones+1,"All action and rejected payload allocations dispose exactly once");app.close()!!;
}
fn void run(){plain_and_scopes();owned_and_capacity();io::printfn("Typed action value checks passed");}
