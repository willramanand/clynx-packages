module application_checks;
import platform::application @public, platform::application::callbacks, platform::application::callback_values, gpui @public, gpui::action, ownership, std::io, libc;
alias app=module platform::application;
excuse { LOOP_FAILURE, QUIT_FAILURE, LAUNCH_FAILURE, POST_FAILURE }
fn void check(bool value,String message) { if (!value) { io::eprintfn("APPLICATION CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected) { if (catch error=#expression) return error==expected; return false; }
struct Trace
{
    uint[16] order; uint order_count,launches,quits,posts,commands,validations,opens;
    uint[8] owned_drops,clone_drops; uint clones;
    bool request_on_launch,allow,mutate_validate,launch_failure,quit_failure,post_failure,reentered;
    gpui::action::Id last_action;
    app::MenuModel replacement;
    app::CommandToken command;
    app::CallbackToken replacement_token;
    callback_values::View{Plain} saved;
}
struct Plain { Trace* trace; }
struct Owned { Trace* trace; uint id; bool is_clone; }
fn Owned? Owned.clone(&self) { self.trace.clones++; return {self.trace,self.id,true}; }
fn void Owned.dispose(&self)
{
    if (self.trace) { if (self.is_clone) { self.trace.clone_drops[self.id]++; } else { self.trace.owned_drops[self.id]++; } }
    *self={};
}
Trace* posting;
fn void? fake_post()
{
    if (posting.post_failure) return POST_FAILURE~;
    posting.posts++; posting.order[posting.order_count++]=2;
}
fn bool? observe(callback_values::View{Plain} capture,app::Runtime* runtime,app::Event event)
{
    Trace* trace=capture.read()!.trace; trace.saved=capture;
    switch (event.kind)
    {
        case app::CallbackKind.LAUNCH:
            trace.launches++; trace.order[trace.order_count++]=1;
            if (trace.request_on_launch) (void)runtime.request_quit()!;
            if (trace.launch_failure) return LAUNCH_FAILURE~;
        case app::CallbackKind.QUIT:
            trace.quits++; trace.order[trace.order_count++]=3;
            if (trace.quit_failure) return QUIT_FAILURE~;
            return false; // Windows ignores quit's bool return.
        case app::CallbackKind.WILL_OPEN_MENU: trace.opens++;
        case app::CallbackKind.VALIDATE_COMMAND:
            trace.validations++;
            if (trace.mutate_validate) { trace.mutate_validate=false; runtime.set_menus(trace.replacement)!; }
            return trace.allow;
        case app::CallbackKind.COMMAND: trace.commands++; trace.last_action=event.action;
        case app::CallbackKind.SYSTEM_SLEEP:
        case app::CallbackKind.SYSTEM_WAKE:
        case app::CallbackKind.KEYBOARD_LAYOUT_CHANGE:
        case app::CallbackKind.POWER_MODE_CHANGE:
        case app::CallbackKind.RESTART:
        case app::CallbackKind.OPEN_URLS:
        case app::CallbackKind.NOTIFICATION_RESPONSE: break;
    }
    return true;
}
fn bool? owned_noop(callback_values::View{Owned} capture,app::Runtime* runtime,app::Event event)
{
    Owned value=capture.clone_owned()!; defer value.dispose();
    value.trace.commands++; return true;
}
fn bool? owned_launch(callback_values::View{Owned} capture,app::Runtime* runtime,app::Event event)
{
    Owned value=capture.clone_owned()!; defer value.dispose(); value.trace.launches++; return false;
}
fn bool? replace_self(callback_values::View{Owned} capture,app::Runtime* runtime,app::Event event)
{
    Owned value=capture.clone_owned()!; defer value.dispose();
    Trace* trace=value.trace;
    Owned replacement={trace,2,false};
    trace.replacement_token=callbacks::adopt{Owned}(runtime,app::CallbackKind.COMMAND,&replacement,&owned_noop)!;
    Owned again=capture.clone_owned()!; defer again.dispose();
    trace.reentered=@fault_is(runtime.dispatch_command(trace.command),app::BUSY) && @fault_is(runtime.close(),app::BUSY);
    return true;
}
fn void register_plain(app::Runtime* runtime,app::CallbackKind kind,Trace* trace)
{ (void)callbacks::subscribe{Plain}(runtime,kind,{trace},&observe)!!; }
fn app::MenuModel model()
{
    app::MenuModel menus; uint root=menus.menu("File café")!!;
    (void)menus.command(root,"Cut",(gpui::action::Id)10,app::OsAction.CUT,true)!!;
    (void)menus.separator(root)!!;
    uint sub=menus.menu("Unavailable",root,true)!!;
    (void)menus.command(sub,"Nested",(gpui::action::Id)11)!!;
    (void)menus.system_services(root,"Services")!!;
    return menus;
}
fn void values()
{
    $assert $defined(app::Runtime.dispose) : "Application Runtime must remain an owned disposable value";
    app::Runtime empty; empty.dispose(); empty.dispose();
    app::MenuModel menus=model(); check(menus.valid() && menus.count==6 && menus.nodes[1].checked && menus.nodes[1].os_action==app::OsAction.CUT,"Copied hierarchy preserves checked/disabled/system and OS action metadata");
    app::MenuModel before=menus;
    check(@fault_is(menus.command(99,"bad",(gpui::action::Id)1),app::INVALID_MENU) && menus.count==before.count,"Invalid parent rejects before model mutation");
    char[1] bad={(char)0xff}; check(@fault_is(menus.menu((String)bad[..]),app::INVALID_MENU),"Malformed UTF8 label rejects as counted copy");
    menus.nodes[1].parent=2; check(!menus.valid(),"Self/cyclic parent reference rejects");
    menus={}; uint root=menus.menu("Full")!!;
    for (uint i=1;i<app::MENU_LIMIT;i++) (void)menus.command(root,"A",(gpui::action::Id)i)!!;
    check(@fault_is(menus.separator(root),app::MENU_FULL) && menus.count==app::MENU_LIMIT,"Bounded model capacity fails without partial insertion");
}
fn void menus_and_callbacks() @noinline
{
    gpui::App core; core.init()!!; app::Runtime runtime; app::init_driver(&runtime,&core,&fake_post)!!;
    Trace* trace=mem::new(Trace); defer mem::free(trace); posting=trace; trace.allow=true;
    app::MenuModel selected=model(); runtime.set_menus(selected)!!; selected.nodes[0].label_storage[0]='?';
    app::MenuSnapshot snapshot=runtime.menus()!!;
    check(snapshot.model.nodes[0].label_storage[0]=='F',"Runtime stores independent counted menu/string copies");
    snapshot.model.nodes[0].label_storage[0]='!'; check(runtime.menus()!!.model.nodes[0].label_storage[0]=='F',"Snapshot mutation cannot edit live menu state");
    register_plain(&runtime,app::CallbackKind.COMMAND,trace); register_plain(&runtime,app::CallbackKind.VALIDATE_COMMAND,trace); register_plain(&runtime,app::CallbackKind.WILL_OPEN_MENU,trace);
    Owned launching={trace,4,false}; app::CallbackToken launch_token=callbacks::adopt{Owned}(&runtime,app::CallbackKind.LAUNCH,&launching,&owned_launch)!!;
    runtime.start()!!;
    check(!launching.trace && trace.launches==1 && trace.owned_drops[4]==1 && trace.clone_drops[4]==1 && @fault_is(launch_token.unsubscribe(),app::STALE_CALLBACK),"Launch capture is taken and released once after its single delivery");
    snapshot=runtime.prepare_menu()!!; trace.command=snapshot.command(2)!!;
    check(trace.opens==1 && runtime.dispatch_command(trace.command)!! && trace.commands==1 && trace.last_action==(gpui::action::Id)10,"Prepare/validate/command callbacks route copied action identity in source order");
    uint validations=trace.validations;
    check(!runtime.dispatch_command(snapshot.command(5)!!)!! && trace.validations==validations,"Disabled ancestor prevents validation and action delivery");
    trace.allow=false; check(!runtime.dispatch_command(trace.command)!! && trace.commands==1,"Dynamic validation can disable an otherwise enabled command"); trace.allow=true;
    check(@fault_is(trace.saved.read(),app::STALE_CALLBACK),"Escaped callback view expires when delivery ends");
    app::Runtime other; app::init_driver(&other,&core,&fake_post)!!; other.start()!!;
    check(@fault_is(other.dispatch_command(trace.command),app::STALE_COMMAND),"Command authority cannot cross application runtimes"); other.close()!!;
    trace.replacement=model(); trace.mutate_validate=true;
    check(@fault_is(runtime.dispatch_command(trace.command),app::STALE_COMMAND) && trace.commands==1,"Revision change inside validation rejects stale selection before action");
    snapshot=runtime.menus()!!; trace.command=snapshot.command(2)!!;
    Owned source={trace,1,false}; app::CallbackToken old=callbacks::adopt{Owned}(&runtime,app::CallbackKind.COMMAND,&source,&replace_self)!!;
    check(!source.trace && runtime.dispatch_command(trace.command)!! && trace.reentered && trace.owned_drops[1]==1 && trace.clone_drops[1]==2,"Self replacement retains running capture/view then drops old owner exactly once");
    check(@fault_is(old.unsubscribe(),app::STALE_CALLBACK),"Replaced callback token cannot unsubscribe newer capture");
    trace.replacement_token.unsubscribe()!!; check(trace.owned_drops[2]==1,"Explicit unsubscribe drops retained replacement exactly once");
    Owned preserved={trace,3,false}; ulong generation=runtime.state.callback_generation; runtime.state.callback_generation=ulong::max;
    check(@fault_is(callbacks::adopt{Owned}(&runtime,app::CallbackKind.COMMAND,&preserved,&owned_noop),app::GENERATION_EXHAUSTED) && preserved.trace==trace,"Generation exhaustion preserves caller capture ownership");
    runtime.state.callback_generation=generation; preserved.dispose();
    app::Runtime copied=runtime; check(@fault_is(copied.status(),app::MOVED),"Copied exclusive Runtime cannot address retained state");
    uint thread=core.thread; core.thread++; check(@fault_is(runtime.menus(),gpui::WRONG_THREAD),"Optimized menu query retains main-thread check"); core.thread=thread;
    check(@fault_is(core.close(),ownership::OWNERS_REMAIN) && runtime.status()!!.phase==app::Phase.RUNNING,"Parent close preflight preserves live service on ownership failure");
    runtime.finish()!!; runtime.close()!!; core.close()!!;
}
fn void? faulting_run(app::Runtime* runtime)
{ runtime.@run() { return LOOP_FAILURE~; }!; }
fn void lifecycle() @noinline
{
    gpui::App core; core.init()!!; app::Runtime runtime; app::init_driver(&runtime,&core,&fake_post)!!;
    Trace* trace=mem::new(Trace); defer mem::free(trace); posting=trace; trace.request_on_launch=true;
    register_plain(&runtime,app::CallbackKind.LAUNCH,trace); register_plain(&runtime,app::CallbackKind.QUIT,trace);
    runtime.start()!!;
    check(trace.launches==1 && !trace.posts && runtime.status()!!.quit_requested && !runtime.request_quit()!!,"Quit requested during launch is coalesced and foreground deferred");
    (void)core.flush()!!;
    check(trace.posts==1 && runtime.status()!!.quit_posted && !runtime.status()!!.quit_requested,"Native quit transport executes only at foreground boundary");
    runtime.finish()!!; runtime.finish()!!;
    check(trace.quits==1 && runtime.status()!!.phase==app::Phase.FINISHED && trace.order_count==3 && trace.order[0]==1 && trace.order[1]==2 && trace.order[2]==3,"Launch/native quit/loop-exit callback order is fixed and quit false does not veto");
    runtime.close()!!; core.close()!!;
    gpui::App failed_core; failed_core.init()!!; app::Runtime failed; app::init_driver(&failed,&failed_core,&fake_post)!!;
    *trace={}; posting=trace; trace.quit_failure=true; register_plain(&failed,app::CallbackKind.QUIT,trace);
    check(@fault_is(faulting_run(&failed),LOOP_FAILURE) && trace.quits==1 && failed.status()!!.phase==app::Phase.FINISHED && failed.status()!!.last_error==QUIT_FAILURE,"Scoped run finishes on loop fault and preserves original fault over quit fault");
    failed.close()!!; failed_core.close()!!;
    gpui::App launch_core; launch_core.init()!!; app::Runtime launch; app::init_driver(&launch,&launch_core,&fake_post)!!;
    *trace={}; posting=trace; trace.launch_failure=true; trace.request_on_launch=true; register_plain(&launch,app::CallbackKind.LAUNCH,trace);
    check(@fault_is(launch.start(),LAUNCH_FAILURE) && launch.status()!!.phase==app::Phase.FAILED && !launch.status()!!.quit_requested,"Launch fault cancels queued quit and leaves an explicitly closable failed service");
    (void)launch_core.flush()!!; check(!trace.posts,"Cancelled launch quit cannot mutate native thread queue later"); launch.close()!!; launch_core.close()!!;
    gpui::App retry_core; retry_core.init()!!; app::Runtime retry; app::init_driver(&retry,&retry_core,&fake_post)!!;
    *trace={}; posting=trace; trace.post_failure=true; retry.start()!!; (void)retry.request_quit()!!;
    check(@fault_is(retry_core.flush(),POST_FAILURE) && !retry.status()!!.quit_requested && !retry.status()!!.quit_posted,"Deferred backend fault clears request and permits recovery");
    trace.post_failure=false; (void)retry.request_quit()!!; (void)retry_core.flush()!!; check(trace.posts==1,"Failed native quit can be retried once transport recovers");
    retry.finish()!!; retry.close()!!; retry_core.close()!!;
    gpui::App cancel_core; cancel_core.init()!!; app::Runtime cancel; app::init_driver(&cancel,&cancel_core,&fake_post)!!;
    *trace={}; posting=trace; cancel.start()!!; (void)cancel.request_quit()!!; cancel.finish()!!; (void)cancel_core.flush()!!;
    check(!trace.posts && !cancel.status()!!.quit_requested,"Loop finish cancels a queued native quit before any later foreground flush"); cancel.close()!!; cancel_core.close()!!;
    gpui::App disposal_core; disposal_core.init()!!; app::Runtime disposal; app::init_driver(&disposal,&disposal_core,&fake_post)!!;
    *trace={}; Owned retained={trace,5,false}; (void)callbacks::adopt{Owned}(&disposal,app::CallbackKind.COMMAND,&retained,&owned_noop)!!;
    disposal.dispose(); disposal.dispose();
    check(disposal.closed && !disposal_core.live_resources && trace.owned_drops[5]==1,"Explicit dispose retires Runtime/capture ownership once; repeated and cleared disposal is inert"); disposal_core.close()!!;
}
fn void run() { values(); menus_and_callbacks(); lifecycle(); io::printn("Application V204 checks passed: copied menus, checked command revisions, scoped capture replacement/lifetimes, caller-driven launch/deferred-quit/finish, fault cleanup and optimized ownership"); }
