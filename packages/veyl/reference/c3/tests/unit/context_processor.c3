module context_processor_checks;
import gpui @public,gpui::entity @public,ui::processor @public,ui::windows @public,ui::view,ui::views,ui::elements,ownership,std::io,libc;
alias entity=module gpui::entity;alias windows=module ui::windows;alias process=module ui::processor;alias view=module ui::view;alias views=module ui::views;alias el=module ui::elements;
struct Model {uint value;}
struct Payload {uint offset;bool reenter,release;}
struct Owned {uint value;gpui::FocusHandle focus;}
struct Receipt {uint value;gpui::FocusHandle focus;}
struct Mortal {bool live;}
alias Registry=process::Registry{Model,Payload,uint,uint};
alias Processor=process::Processor{Model,Payload,uint,uint};
alias Capture=process::View{Model,Payload,uint,uint};
alias OwnedRegistry=process::Registry{Model,Owned,uint,Receipt};
alias OwnedProcessor=process::Processor{Model,Owned,uint,Receipt};
alias OwnedCapture=process::View{Model,Owned,uint,Receipt};
struct Fixture {gpui::App app;entity::Store{Model} store;entity::Entity{Model} root;views::Registry erased;windows::Registry windows;windows::AnyWindowHandle a,b;Registry processors;}
excuse { EXPECTED_FAULT }
Capture expired;entity::Context{Model} expired_model;windows::Context expired_window;
Processor* current;Processor* peer;Registry* active_registry;
uint calls,owned_drops,receipt_drops,target_drops;
fn void check(bool value,String message){if(!value){io::eprintfn("CONTEXT PROCESSOR CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Owned.dispose(&self){if(self.focus.app){owned_drops++;self.focus.dispose();}*self={};}
fn Owned? Owned.clone(&self)=>{self.value,self.focus.clone()!};
fn void Receipt.dispose(&self){if(self.focus.app){receipt_drops++;self.focus.dispose();}*self={};}
fn void Mortal.dispose(&self){if(self.live)target_drops++;*self={};}
fn void? render(entity::Context{Model} model,el::ComposeContext builder){}
fn windows::AnyWindowHandle Fixture.create_window(&self)
{
    view::View{Model} typed=view::clone_entity{Model}(&self.app,self.root,&render)!!;defer typed.release()!!;
    views::AnyView erased=view::erase_clone{Model}(&self.erased,typed)!!;
    return self.windows.create(&erased)!!;
}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.store.init(&self.app)!!;self.root=self.store.new({1})!!;
    self.erased.init(&self.app)!!;self.windows.init(&self.app)!!;
    self.a=self.create_window();self.b=self.create_window();self.processors.init(&self.app)!!;
}
fn void Fixture.close(&self)
{
    self.processors.close()!!;self.windows.remove_all()!!;self.windows.close()!!;
    self.erased.close()!!;self.root.release()!!;self.store.close()!!;self.app.close()!!;
}
fn uint? calculate(Capture capture,entity::Context{Model} model,uint event,windows::Context window)
{
    calls++;expired=capture;expired_model=model;expired_window=window;
    Payload state=capture.read()!;
    if(state.reenter)
    {
        check(@fault_is(current.invoke_scoped(1,window,model.app()!),process::PROCESSOR_BUSY),"Same processor cannot recursively borrow capture or target");
        check(@fault_is(peer.invoke_scoped(1,window,model.app()!),process::PROCESSOR_BUSY),"Distinct processor in running registry has explicit registry-wide BUSY limitation");
        check(@fault_is(active_registry.close(),process::PROCESSOR_BUSY),"Registry cannot close during invocation");
        Payload extra={.offset=9};check(@fault_is(process::adopt{Model,Payload,uint,uint}(active_registry,model,&extra,&calculate),process::PROCESSOR_BUSY)&&extra.offset==9,"Reentrant capture admission preserves source");
    }
    state.reenter=false;capture.set(state)!;
    if(state.release)current.release()!;
    Model value=model.read()!;value.value+=event+state.offset;model.set(value)!;window.refresh()!;

    // Callback effects remain performed when the callback returns a fault.
    if(event==100)return EXPECTED_FAULT~;
    return value.value;
}
fn Receipt? owned_calculate(OwnedCapture capture,entity::Context{Model} model,uint event,windows::Context window)
{
    Owned copy=capture.clone_owned()!;defer copy.dispose();
    Owned replacement={copy.value+1,copy.focus.clone()!};capture.adopt_state(&replacement)!;
    check(!replacement.focus.app,"Owned capture adoption clears source");
    Owned taken=capture.take_state()!;defer taken.dispose();
    Owned final_state={taken.value+1,taken.focus.clone()!};capture.adopt_state(&final_state)!;
    return {event+copy.value,copy.focus.clone()!};
}
fn uint? mortal_calculate(process::View{Mortal,uint,uint,uint} capture,entity::Context{Mortal} model,uint event,windows::Context window)
{check(model.app()! == window.app()!,"Disposable non-root target receives caller Window/App");return event+capture.read()!;}
fn void run() @noinline
{
    calls=owned_drops=receipt_drops=target_drops=0;
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    Fixture* foreign=mem::new(Fixture);defer mem::free(foreign);foreign.init();
    entity::Entity{Model} target=f.store.new({10})!!;entity::WeakEntity{Model} weak_target=target.downgrade()!!;
    gpui::ReleaseWatch release=target.watch_release(&f.app)!!;
    Processor owner,other;target.@update(&f.app;entity::Context{Model} model)
    {
        owner=process::bind{Model,Payload,uint,uint}(&f.processors,model,{.offset=3},&calculate)!!;
        other=process::bind{Model,Payload,uint,uint}(&f.processors,model,{.offset=1},&calculate)!!;
        check(@fault_is(f.processors.close(),ownership::OWNERS_REMAIN),"Registry close preserves live processor owners");
        Payload unchanged={.offset=7};check(@fault_is(process::adopt{Model,Payload,uint,uint}(&foreign.processors,model,&unchanged,&calculate),gpui::WRONG_APP)&&unchanged.offset==7,"Wrong-App construction preserves capture source");
    }!!;
    target.release()!!;check(!release.status()!!.released,"Processor strongly retains non-root target after external release");
    check(owner.invoke(2,f.a,&f.app)!!==15&&owner.invoke(4,f.b,&f.app)!!==22,"Typed results follow target updates using either caller Window");
    check(f.root.read(&f.app)!!.value==1,"Processor target is independent of caller Window root");
    check(@fault_is(expired.read(),process::STALE_PROCESSOR_SCOPE)&&@fault_is(expired_model.read(),gpui::STALE_CONTEXT)&&@fault_is(expired_window.app(),windows::STALE_WINDOW_SCOPE),"Capture, entity and Window scopes expire after return");
    uint before=calls;
    check(@fault_is(owner.invoke(1,f.a,&foreign.app),gpui::WRONG_APP)&&@fault_is(owner.invoke(1,foreign.a,&f.app),gpui::WRONG_APP)&&calls==before,"Foreign App and foreign Window reject before callback");
    uint thread=f.app.thread;f.app.thread++;check(@fault_is(owner.invoke(1,f.a,&f.app),gpui::WRONG_THREAD),"Processor ownership remains thread checked");f.app.thread=thread;
    ulong identity=f.processors.app_identity;f.processors.app_identity++;
    check(@fault_is(owner.invoke(1,f.a,&f.app),gpui::WRONG_APP),"Registry checks its originating App identity before lease access");f.processors.app_identity=identity;
    f.app.global_mutating=true;check(@fault_is(owner.invoke(1,f.a,&f.app),gpui::GLOBAL_BUSY),"Guarded resource disposal cannot reenter processor invocation");f.app.global_mutating=false;
    current=&owner;peer=&other;active_registry=&f.processors;
    f.a.@update(&f.app;windows::Context window)
    {
        check(@fault_is(owner.invoke_scoped(1,expired_window,&f.app),windows::STALE_WINDOW_SCOPE),"Saved Window scope cannot authorize later call");
        entity::Entity{Model} pinned=weak_target.upgrade()!!;defer pinned.release()!!;
        pinned.@update(&f.app;entity::Context{Model} model){check(@fault_is(owner.invoke_scoped(1,window,&f.app),gpui::BORROW_CONFLICT),"Existing target update rejects processor reentry");}!!;
    }!!;
    // Set reentry capture through a fresh processor; ordinary captures remain private.
    entity::Entity{Model} pinned=weak_target.upgrade()!!;
    Processor nested;pinned.@update(&f.app;entity::Context{Model} model){nested=process::bind{Model,Payload,uint,uint}(&f.processors,model,{.reenter=true},&calculate)!!;}!!;
    pinned.release()!!;current=&nested;check(nested.invoke(1,f.a,&f.app)!!==23,"Registry-wide reentry rejection leaves successful callback usable");nested.release()!!;current=&owner;
    check(@fault_is(owner.invoke(100,f.a,&f.app),EXPECTED_FAULT)&&owner.invoke(1,f.a,&f.app)!!==130,"Callback faults propagate, preserve performed edits and release all invocation guards");
    f.a.@update(&f.app;windows::Context window)
    {check(owner.invoke_scoped(0,window,&f.app)!!==133&&window.info()!!.id.equals(f.a.id),"Scoped result invocation preserves caller Window authority until its enclosing scope exits");}!!;
    process::WeakProcessor{Model,Payload,uint,uint} weak=owner.downgrade()!!;Processor cloned=owner.clone()!!;Processor borrowed=owner;owner.release()!!;
    check(@fault_is(borrowed.invoke(1,f.a,&f.app),ownership::STALE_HANDLE),"Assignment aliases a lease and becomes stale after its owner releases");
    Processor upgraded=weak.upgrade()!!;upgraded.release()!!;Processor moved=cloned.take();check(!cloned.registry,"Explicit take clears its source");moved.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE)&&!release.status()!!.released,"Final closure lease expires while separate processor still retains target");
    other.release()!!;check(release.status()!!.released,"Last processor releases retained target exactly at final closure disposal");release.cancel()!!;
    // Release the external processor from its own callback: the invocation pin
    // must keep capture and target alive through result forwarding and cleanup.
    target=f.store.new({4})!!;release=target.watch_release(&f.app)!!;
    target.@update(&f.app;entity::Context{Model} model){owner=process::bind{Model,Payload,uint,uint}(&f.processors,model,{.release=true},&calculate)!!;}!!;
    target.release()!!;current=&owner;check(owner.invoke(2,f.a,&f.app)!!==6&&!owner.registry&&release.status()!!.released,"Self-release completes typed result before disposing pinned capture and target");release.cancel()!!;
    OwnedRegistry owned_registry;owned_registry.init(&f.app)!!;Owned source={8,f.app.focus_handle()!!};gpui::WeakFocusHandle focus=source.focus.downgrade()!!;OwnedProcessor owned;
    f.root.@update(&f.app;entity::Context{Model} model)
    {
        check(@fault_is(process::adopt{Model,Owned,uint,Receipt}(&owned_registry,model,&source,null),gpui::INVALID_CALLBACK)&&source.focus.app,"Failed owned capture admission preserves source resource");
        owned=process::adopt{Model,Owned,uint,Receipt}(&owned_registry,model,&source,&owned_calculate)!!;
    }!!;
    check(!source.focus.app,"Successful capture adoption clears owned source");Receipt receipt=owned.invoke(5,f.b,&f.app)!!;
    check(receipt.value==13&&owned_drops==3,"Owned payload clone, replacement, take and typed owned result forwarding use independent leases");
    owned.release()!!;owned_registry.close()!!;check(owned_drops==4,"Final processor release disposes adopted replacement exactly once");
    gpui::FocusHandle retained=focus.upgrade()!!;retained.release()!!;receipt.dispose();check(receipt_drops==1&&@fault_is(focus.upgrade(),ownership::STALE_HANDLE),"Caller explicitly disposes returned owned result after processor destruction");
    owned_registry.dispose();
    OwnedRegistry cloned_registry;cloned_registry.init(&f.app)!!;Owned preserved={20,f.app.focus_handle()!!};focus=preserved.focus.downgrade()!!;
    f.root.@update(&f.app;entity::Context{Model} model){owned=process::bind_clone{Model,Owned,uint,Receipt}(&cloned_registry,model,preserved,&owned_calculate)!!;}!!;
    check(preserved.focus.app!=null,"Explicit bind_clone preserves caller-owned capture source");preserved.dispose();
    receipt=owned.invoke(2,f.a,&f.app)!!;check(receipt.value==22,"Explicit capture clone stays usable after caller source disposal");
    owned.release()!!;cloned_registry.close()!!;receipt.dispose();check(@fault_is(focus.upgrade(),ownership::STALE_HANDLE),"Capture clone and returned result independently release every cloned resource");
    entity::Store{Mortal} mortal_store;mortal_store.init(&f.app)!!;Mortal mortal={true};entity::Entity{Mortal} mortal_target=mortal_store.adopt(&mortal)!!;
    process::Registry{Mortal,uint,uint,uint} mortal_registry;mortal_registry.init(&f.app)!!;process::Processor{Mortal,uint,uint,uint} mortal_processor;
    mortal_target.@update(&f.app;entity::Context{Mortal} model){mortal_processor=process::bind{Mortal,uint,uint,uint}(&mortal_registry,model,7,&mortal_calculate)!!;}!!;
    mortal_target.release()!!;check(!target_drops&&mortal_processor.invoke(4,f.a,&f.app)!!==11,"Strong retention keeps disposable arbitrary target usable");
    mortal_processor.release()!!;check(target_drops==1,"Retained disposable target drops exactly once");mortal_registry.close()!!;mortal_store.close()!!;
    windows::AnyWindowHandle stale=f.b;f.b.remove()!!;
    f.root.@update(&f.app;entity::Context{Model} model){owner=process::bind{Model,Payload,uint,uint}(&f.processors,model,{},&calculate)!!;}!!;
    check(@fault_is(owner.invoke(1,stale,&f.app),windows::STALE_WINDOW),"Retired Window cannot invoke processor");owner.release()!!;
    foreign.close();f.close();
    check(@fault_is(owner.invoke(1,stale,&f.app),process::REGISTRY_CLOSED),"Closed registry rejects stale processor access");
    io::printn("Context processor checks passed: strong arbitrary targets, typed results, caller Windows, explicit capture/result owners and guarded fault cleanup");
}



