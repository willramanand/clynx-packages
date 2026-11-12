module element_listeners_checks;
import input,input::listeners @public,input::listeners::capture,gpui @public,gpui::entity @public;
import ui,ui::elements @public,ui::dynamic @public,ui::text_input,ui::views @public,ui::view,ui::windows @public,ui::window;
import testing @public,testing::view,text,text::editing,platform,ownership,std::io,libc;
alias el=module ui::elements;alias entity=module gpui::entity;alias lc=module input::listeners::capture;alias ls=module input::listeners;
alias tv=module testing::view;alias edit=module text::editing;
excuse { CALLBACK_FAILURE,RENDER_FAILURE }
fn void check(bool value,String message){if(!value){io::eprintfn("ELEMENT LISTENERS FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
enum Mode { LOG,STOP,PREVENT,UNDO_STOP,FAIL,REENTER,FOCUS_ABA }
struct Model {uint[128] log;uint count,clicks,aux;ls::Click last;input::Modifiers modifiers;input::Kind input_kind;}
struct Payload {uint tag;Mode mode;uint* drops;el::Tree* tree;el::ElementId alternate;ui::windows::AnyWindowHandle window;}
fn void Payload.dispose(&self){if(self.drops)(*self.drops)++;*self={};}
alias CaptureView=lc::View{Model,Payload};
CaptureView saved_capture;ls::Control saved_control;
fn void? attempted_frame(el::Tree* tree)
{tree.@frame({0,0,100,100},el::box((el::Key)1,100).column(0,0);el::Frame frame){frame.finish()!;}!;}
fn void? callback(CaptureView capture,entity::Context{Model} context,ls::Control control,ls::Event event)
{
    Payload payload=capture.clone_owned()!;
    defer payload.dispose();
    Model model=context.read()!;model.log[model.count++]=payload.tag;
    if(event.kind==ls::Kind.CLICK){model.clicks++;model.last=event.click;}
    if(event.kind==ls::Kind.AUX_CLICK){model.aux++;model.last=event.click;}
    if(event.input.kind==input::Kind.MODIFIERS_CHANGED || event.input.kind==input::Kind.MODIFIERS_SYNC){model.modifiers=event.input.modifiers;model.input_kind=event.input.kind;}
    context.set(model)!;saved_capture=capture;saved_control=control;
    switch(payload.mode)
    {
        case Mode.STOP:control.stop_propagation()!;
        case Mode.PREVENT:control.prevent_default()!;
        case Mode.UNDO_STOP:control.stop_propagation()!;control.propagate()!;
        case Mode.FAIL:control.prevent_default()!;return CALLBACK_FAILURE~;
        case Mode.REENTER:
            check(@fault_is(payload.tree.close(),el::FRAME_BUSY),"Callback cannot free its dispatching Tree");
            check(@fault_is(attempted_frame(payload.tree),el::FRAME_BUSY),"Callback cannot overwrite its dispatch bank through rebuild");
            check(@fault_is(payload.tree.dispatch(event.input),el::FRAME_BUSY),"Callback cannot recursively dispatch its Tree");
            if(payload.window.registry)
            {
                check(@fault_is(payload.window.remove(),ui::windows::WINDOW_BUSY),"Window remove preflights before retiring live routes/storage");
                check(@fault_is(payload.window.registry.remove_all(),ui::windows::WINDOW_BUSY),"Remove-all is a nonmutating preflight during dispatch");
            }
        case Mode.FOCUS_ABA:
            el::ElementId prior=payload.tree.focused()!;payload.tree.focus(payload.alternate)!;payload.tree.focus(prior)!;
        default:
    }
}
// Test clone copies borrowed routing references and carries no adopted drop.
fn Payload? Payload.clone(self){Payload result=self;result.drops=null;return result;}
struct Fixture {gpui::App app;entity::Store{Model} store;entity::Entity{Model} model;ls::Registry listeners;el::Tree tree;uint drops;}
fn void Fixture.init(&self)
{self.app.init(&platform::ticks)!!;self.store.init(&self.app)!!;self.model=self.store.new({})!!;self.listeners.init(&self.app)!!;self.tree.init(&self.app)!!;}
fn ls::Listener make(Fixture* f,ls::Spec spec,uint tag,Mode mode=Mode.LOG)
{
    Payload payload={.tag=tag,.mode=mode,.drops=&f.drops,.tree=&f.tree};
    return lc::adopt{Model,Payload}(&f.listeners,spec,f.model.downgrade()!!,&payload,&callback)!!;
}
fn void Fixture.close(&self)
{self.tree.close()!!;self.listeners.close()!!;self.model.release()!!;self.store.close()!!;self.app.close()!!;}
fn void clear_log(Fixture* f)
{f.model.@update(&f.app;entity::Context{Model} context){context.set((Model){})!!;}!!;}
fn Model read(Fixture* f)=>f.model.read(&f.app)!!;
fn input::Event mouse(input::Kind kind,input::MouseButton button=input::MouseButton.LEFT,float x=5,float y=5)
{return {.kind=kind,.x=x,.y=y,.button=button,.click_count=2};}
fn void frame(Fixture* f,el::Element root,el::Element child)
{f.tree.@frame({0,0,100,100},root;el::Frame builder){(void)builder.add(builder.root()!!,child)!!;builder.finish()!!;}!!;}
fn el::Element root()=>el::box((el::Key)1,100).column(0,0);
fn el::Element child()=>el::box((el::Key)2,40).width(el::px(80)).on_click((ui::Action)7);
fn void ordering_defaults() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();
    ls::Listener a=make(f,ls::mouse_down(input::MouseButton.LEFT,ls::Phase.CAPTURE),1);
    ls::Listener b=make(f,ls::mouse_down(input::MouseButton.LEFT,ls::Phase.CAPTURE),2);
    ls::Listener c=make(f,ls::mouse_down(),3);ls::Listener d=make(f,ls::mouse_down(),4);
    frame(f,root().listen(a)!!.listen(c)!!,child().listen(b)!!.listen(d)!!);
    a.dispose();b.dispose();c.dispose();d.dispose();
    check(f.drops==0 && @fault_is(f.listeners.close(),ownership::OWNERS_REMAIN),"Committed frame explicitly pins all four adopted captures");
    el::EventResult result=f.tree.dispatch_event(mouse(input::Kind.PRESS))!!;
    Model model=read(f);check(model.count==4 && model.log[0]==1 && model.log[1]==2 && model.log[2]==4 && model.log[3]==3,"Mouse capture follows global registration and bubble reverses that exact order");
    check(result.propagate && !result.default_prevented && f.tree.pointer_down()!!,"Generic stream completes before real primary arming default");
    check(f.tree.dispatch(mouse(input::Kind.RELEASE))!!==(ui::Action)7,"Existing fixed Action remains the real default");
    check(@fault_is(saved_capture.clone_owned(),ls::STALE_LISTENER_SCOPE) && @fault_is(saved_control.prevent_default(),ls::STALE_LISTENER_SCOPE),"Copied capture/control views expire immediately after callback");
    clear_log(f);frame(f,root(),child());check(f.drops==4,"Successful replacement drops old frame capture owners once");
    ls::Listener stop=make(f,ls::mouse_down(input::MouseButton.LEFT,ls::Phase.CAPTURE),5,Mode.STOP);
    frame(f,root().listen(stop)!!,child());stop.dispose();
    result=f.tree.dispatch_event(mouse(input::Kind.PRESS))!!;
    check(!result.propagate && result.consumed && !f.tree.pointer_down()!! && !f.tree.dispatch(mouse(input::Kind.RELEASE))!!,"Capture stop gates real legacy pointer default before arming/action");
    ls::Listener prevent=make(f,ls::mouse_down(),6,Mode.PREVENT);
    ls::Listener undo=make(f,ls::mouse_down(input::MouseButton.LEFT,ls::Phase.CAPTURE),7,Mode.UNDO_STOP);
    frame(f,root().listen(undo)!!,child().listen(prevent)!!);undo.dispose();prevent.dispose();
    result=f.tree.dispatch_event(mouse(input::Kind.PRESS))!!;
    check(result.propagate && result.default_prevented && result.consumed && !f.tree.pointer_down()!!,"Propagate can undo a stop in one callback; prevent_default remains sticky and blocks actual control behavior");
    f.close();mem::free(f);
}
fn void click_source_state() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();ls::Listener click=make(f,ls::click(),10);ls::Listener aux=make(f,ls::aux_click(),11);
    frame(f,root(),child().listen(click)!!.listen(aux)!!);click.dispose();aux.dispose();
    (void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;
    // Re-render with the same keyed element and captured owners.
    ls::Listener retained=f.tree.state.listeners.current.nodes[1].owners.items[0].clone()!!;
    ls::Listener retained_aux=f.tree.state.listeners.current.nodes[1].owners.items[1].clone()!!;
    frame(f,root(),child().listen(retained)!!.listen(retained_aux)!!);retained.dispose();retained_aux.dispose();
    check(!f.tree.dispatch(mouse(input::Kind.RELEASE,input::MouseButton.RIGHT))!! && read(f).clicks==1 && read(f).last.down.button==input::MouseButton.LEFT && read(f).last.up.button==input::MouseButton.RIGHT,"Pinned generic click uses DOWN button across render; legacy primary Action stays isolated from right UP");
    (void)f.tree.dispatch(mouse(input::Kind.PRESS,input::MouseButton.BACK))!!;(void)f.tree.dispatch(mouse(input::Kind.RELEASE))!!;
    check(read(f).aux==1 && read(f).last.down.click_count==2,"Aux clicks retain source down metadata and allow source mixed UP quirk");
    (void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;(void)f.tree.dispatch(mouse(input::Kind.RELEASE,input::MouseButton.LEFT,99,99))!!;(void)f.tree.dispatch(mouse(input::Kind.RELEASE))!!;
    check(read(f).clicks==1,"Release outside clears pending click without a later phantom click");
    el::ElementId target=f.tree.find({(el::Key)1,(el::Key)2})!!;f.tree.focus(target)!!;
    (void)f.tree.dispatch({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER})!!;
    (void)f.tree.dispatch({.kind=input::Kind.KEY_UP,.key=input::Key.SPACE})!!;
    check(read(f).clicks==2 && read(f).last.source==ls::ClickSource.KEYBOARD && read(f).last.key==input::Key.SPACE,"Pinned keyboard click remembers focus generation, not activation key equality");
    (void)f.tree.dispatch({.kind=input::Kind.KEY_DOWN,.key=input::Key.SPACE,.modifiers=input::SHIFT})!!;(void)f.tree.dispatch({.kind=input::Kind.KEY_UP,.key=input::Key.SPACE,.modifiers=input::SHIFT})!!;
    check(read(f).clicks==2,"Generic source activation requires an unmodified Enter/Space");
    f.close();mem::free(f);
}
fn void ownership_failure_reentry() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();ls::Listener listener=make(f,ls::mouse_down(),1,Mode.REENTER);
    ls::WeakListener weak=listener.downgrade()!!;ls::Listener copy=listener;
    frame(f,root(),child().listen(listener)!!);listener.dispose();
    check(@fault_is(copy.spec(),ownership::STALE_HANDLE),"Assignment aliases an owner; frame admission owns its separate clone");
    ls::Listener upgraded=weak.upgrade()!!;upgraded.dispose();
    (void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;
    el::ElementId previous=f.tree.find({(el::Key)1,(el::Key)2})!!;
    f.tree.@frame({0,0,100,100},root();el::Frame builder){(void)builder.add(builder.root()!!,child())!!;}!!;
    check(f.tree.find({(el::Key)1,(el::Key)2})!!.equals(previous) && f.drops==0,"Aborted frame preserves committed listener geometry/owners");
    (void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;
    ls::Listener bad=make(f,ls::mouse_down(),2,Mode.FAIL);frame(f,root(),child().listen(bad)!!);bad.dispose();
    check(@fault_is(f.tree.dispatch(mouse(input::Kind.PRESS)),CALLBACK_FAILURE) && @fault_is(f.tree.default_token(),ls::STALE_DEFAULT_TOKEN),"Callback fault expires default authority and unwinds callback/tree guards");
    frame(f,root(),child());check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Retired frame never revives weak listener after slot reuse");
    ls::Registry moved=f.listeners;check(@fault_is(moved.close(),ownership::REGISTRY_MOVED),"Exclusive registry address anchor is checked");
    uint thread=f.app.thread;f.app.thread++;check(@fault_is(f.listeners.close(),gpui::WRONG_THREAD),"Main-thread listener checks survive unchecked optimized mode");f.app.thread=thread;
    f.close();mem::free(f);
}
fn void editor_frame(Fixture* f,ls::Listener listener,edit::Buffer* buffer)
{
    text::Font font=platform::capabilities().shaped_text ? (text::Font){} : text::font("GPUI-C3-MetricsProbe")!!;
    el::Element value=el::box((el::Key)2,30).width(el::px(100)).text_field((ui::Action)8,buffer.value()!!,16,buffer.selection()!!,ui::rgb(0xffffff)).font(font).listen(listener)!!;
    frame(f,root(),value);
}
fn void editor_tokens() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();edit::Buffer* buffer=mem::new(edit::Buffer);*buffer=edit::buffer("A")!!;
    ui::text_input::Controller* controller=mem::new(ui::text_input::Controller);
    ls::Listener listener=make(f,ls::key_down(ls::Phase.CAPTURE),1,Mode.PREVENT);
    editor_frame(f,listener,buffer);el::ElementId target=f.tree.find({(el::Key)1,(el::Key)2})!!;f.tree.focus(target)!!;
    input::Event backspace={.kind=input::Kind.KEY_DOWN,.key=input::Key.BACKSPACE};
    el::EventResult result=f.tree.dispatch_event(backspace)!!;
    check(@fault_is(controller.dispatch(&f.tree,target,buffer,backspace),ls::MISSING_DEFAULT_TOKEN),"A listener-enabled editor requires explicit per-dispatch authority rather than invoking callbacks twice");
    edit::DispatchOutcome prevented=controller.dispatch_outcome(&f.tree,target,buffer,backspace,{},result.token)!!;
    check(!prevented.handled&&!prevented.change.changed()&&buffer.value()!!=="A","Capture prevent_default blocks handling and real editor mutation before History/selection changes");
    check(@fault_is(controller.dispatch(&f.tree,target,buffer,backspace,{},result.token),ls::STALE_DEFAULT_TOKEN),"Explicit default authority is one-use even when prevented");
    (void)buffer.select(0,1)!!;
    input::Event typed={.kind=input::Kind.TEXT,.scalar=(input::Scalar)'B'};
    ls::DefaultToken first=f.tree.dispatch_event(typed)!!.token;
    ls::DefaultToken second=f.tree.dispatch_event(typed)!!.token;
    check(first.serial!=second.serial && @fault_is(controller.dispatch(&f.tree,target,buffer,typed,{},first),ls::STALE_DEFAULT_TOKEN),"Consecutive byte-identical events receive distinct authorities; no persistent value matching");
    check(controller.dispatch(&f.tree,target,buffer,typed,{},second)!!.text_changed && buffer.value()!!=="B","Explicit fresh token authorizes actual UTF8 editor input once");
    editor_frame(f,listener,buffer);
    ls::DefaultToken old=f.tree.dispatch_event(typed)!!.token;editor_frame(f,listener,buffer);
    check(@fault_is(controller.dispatch(&f.tree,target,buffer,typed,{},old),ls::STALE_DEFAULT_TOKEN),"Successful frame publication expires pending defaults");
    ls::DefaultToken cancel=f.tree.dispatch_event(typed)!!.token;f.tree.cancel_default(cancel)!!;
    check(@fault_is(f.tree.cancel_default(cancel),ls::STALE_DEFAULT_TOKEN),"Explicit cancellation also consumes its authority");
    ls::DefaultToken invalid=f.tree.dispatch_event(typed)!!.token;
    check(@fault_is(f.tree.dispatch_event({}),input::INVALID_EVENT) && @fault_is(f.tree.cancel_default(invalid),ls::STALE_DEFAULT_TOKEN),"Invalid next dispatch also expires prior authority before its admission fault");
    ls::DefaultToken closed=f.tree.dispatch_event(typed)!!.token;
    f.tree.close()!!;check(@fault_is(f.tree.cancel_default(closed),el::TREE_CLOSED),"Closed Tree rejects copied default authority without dereferencing freed state");
    listener.dispose();f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;
    mem::free(controller);mem::free(buffer);mem::free(f);
}
fn void hit_order_keys_and_groups() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();
    ls::Listener first=make(f,ls::mouse_down(),1);ls::Listener second=make(f,ls::mouse_down(),2);
    f.tree.@frame({0,0,100,100},root();el::Frame builder){
        el::Node below=builder.add(builder.root()!!,child().absolute().left(el::px(0)).top(el::px(0)).listen(first)!!)!!;
        (void)builder.add(builder.root()!!,el::box((el::Key)3,40).width(el::px(80)).absolute().left(el::px(0)).top(el::px(0)).listen(second)!!)!!;
        builder.defer_draw(below,{.priority=1})!!;builder.finish()!!;
    }!!;
    first.dispose();second.dispose();(void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;
    check(read(f).count==2 && read(f).log[0]==1 && read(f).log[1]==2,"Normal nonoccluding hitboxes both receive mouse listeners in actual deferred paint order");
    ls::Listener a=make(f,ls::key_down(ls::Phase.CAPTURE),3);ls::Listener b=make(f,ls::key_down(ls::Phase.CAPTURE),4);
    ls::Listener c=make(f,ls::key_down(),5);ls::Listener d=make(f,ls::key_down(),6);
    frame(f,root().listen(a)!!.listen(c)!!,child().listen(b)!!.listen(d)!!);a.dispose();b.dispose();c.dispose();d.dispose();clear_log(f);
    el::ElementId focused=f.tree.find({(el::Key)1,(el::Key)2})!!;f.tree.focus(focused)!!;
    (void)f.tree.dispatch({.kind=input::Kind.KEY_DOWN,.key=input::Key.A})!!;
    Model model=read(f);check(model.count==4 && model.log[0]==3 && model.log[1]==4 && model.log[2]==6 && model.log[3]==5,"Keys use focused ancestry capture/root-to-leaf and bubble/leaf-to-root");
    ls::Listener outer=make(f,ls::click(),9);ls::Listener stop=make(f,ls::click(),7,Mode.STOP);ls::Listener follow=make(f,ls::click(),8);
    frame(f,root().listen(outer)!!,child().listen(stop)!!.listen(follow)!!);outer.dispose();stop.dispose();follow.dispose();clear_log(f);
    (void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;(void)f.tree.dispatch(mouse(input::Kind.RELEASE))!!;
    check(read(f).count==2 && read(f).log[0]==7 && read(f).log[1]==8,"Pinned single-element click group runs all members after stop; outer groups/defaults remain stopped");
    ls::Listener click=make(f,ls::click(),10);
    f.tree.@frame({0,0,100,100},root();el::Frame builder){
        (void)builder.add(builder.root()!!,child().listen(click)!!)!!;
        (void)builder.add(builder.root()!!,el::box((el::Key)3,20).focusable())!!;builder.finish()!!;
    }!!;click.dispose();clear_log(f);
    focused=f.tree.find({(el::Key)1,(el::Key)2})!!;el::ElementId other=f.tree.find({(el::Key)1,(el::Key)3})!!;f.tree.focus(focused)!!;
    (void)f.tree.dispatch({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER})!!;
    f.tree.focus(other)!!;f.tree.focus(focused)!!;(void)f.tree.dispatch({.kind=input::Kind.KEY_UP,.key=input::Key.ENTER})!!;
    check(!read(f).clicks,"Focus generation prevents A-to-B-to-A from activating a stale keyboard click");
    ls::Listener key_click=make(f,ls::click(),12);ls::Listener raw_up=make(f,ls::key_up(),13,Mode.PREVENT);ls::Listener ancestor_click=make(f,ls::click(),14);
    frame(f,root().listen(ancestor_click)!!,child().listen(raw_up)!!.listen(key_click)!!);key_click.dispose();raw_up.dispose();ancestor_click.dispose();clear_log(f);
    f.tree.focus(f.tree.find({(el::Key)1,(el::Key)2})!!)!!;
    (void)f.tree.dispatch({.kind=input::Kind.KEY_DOWN,.key=input::Key.ENTER})!!;
    el::EventResult key_result=f.tree.dispatch_event({.kind=input::Kind.KEY_UP,.key=input::Key.ENTER})!!;
    check(read(f).count==2 && read(f).log[0]==12 && read(f).log[1]==13 && key_result.default_prevented,"Pinned focused keyboard click group precedes raw bubble key listeners and does not activate click ancestors");
    ls::Listener clipped=make(f,ls::mouse_down(),11);
    f.tree.@frame({0,0,100,100},root();el::Frame builder){
        el::Node mask=builder.add(builder.root()!!,el::box((el::Key)4,40).width(el::px(10)).column(0,0).clip())!!;
        (void)builder.add(mask,child().absolute().left(el::px(30)).listen(clipped)!!)!!;builder.finish()!!;
    }!!;clipped.dispose();clear_log(f);
    (void)f.tree.dispatch(mouse(input::Kind.PRESS,input::MouseButton.LEFT,35,5))!!;
    check(!read(f).count,"Listener hover uses the same committed clipped bounds, not unmasked element geometry");
    f.close();mem::free(f);
}
fn void staged_owners_and_weak_targets() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();ls::Listener listener=make(f,ls::mouse_down(),1);
    frame(f,root(),child().listen(listener)!!);el::ElementId before=f.tree.find({(el::Key)1,(el::Key)2})!!;
    ls::Listener[254] pins;foreach(&pin:pins)*pin=listener.clone()!!;
    f.tree.@frame({0,0,100,100},root();el::Frame builder){
        uint count=f.tree.state.node_count;
        check(@fault_is(builder.add(builder.root()!!,child().listen(listener)!!),ownership::CAPACITY) && f.tree.state.node_count==count,"Exhausted owner capacity rejects node admission before visible working-node publication");
    }!!;
    check(f.tree.find({(el::Key)1,(el::Key)2})!!.equals(before) && !f.drops,"Failed staged clone preserves all committed listener owners and identity");
    foreach(&pin:pins)pin.dispose();
    ui::dynamic::Registry dynamic;dynamic.init(&f.app)!!;
    ui::dynamic::AnyElement description=dynamic.element(child().listen(listener)!!)!!;listener.dispose();
    f.tree.@frame({0,0,100,100},root();el::Frame builder){
        (void)description.attach(builder,builder.root()!!)!!;builder.finish()!!;
    }!!;dynamic.close()!!;
    check(!f.drops,"Owned dynamic description admits separate explicit frame pins before its capture is retired");
    f.model.release()!!;(void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;
    check(f.tree.pointer_down()!!,"Stale weak target skips its callback while existing primary default remains functional");
    frame(f,root(),child());check(f.drops==1,"Last dynamic/frame listener reference drops adopted capture exactly once");
    f.tree.close()!!;f.listeners.close()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
}
struct ViewModel {ls::Listener borrowed;uint callbacks,defaults;bool prevent;}
fn void? view_render(entity::Context{ViewModel} context,el::ComposeContext compose)
{
    ViewModel model=context.read()!;
    el::Element child=el::box((el::Key)10,40).width(el::px(80)).on_click((ui::Action)7);
    if(model.borrowed.registry)child=child.listen(model.borrowed)!;
    (void)compose.add(child)!;
}
fn void? view_callback(lc::View{ViewModel,uint} capture,entity::Context{ViewModel} context,ls::Control control,ls::Event event)
{
    ViewModel model=context.read()!;model.callbacks+=capture.read()!;
    context.set(model)!;if(model.prevent)control.prevent_default()!;
    // Scoped Window.dispatch marks the route busy before this model borrow.
    gpui::App* app=context.app()!;(void)app;
}
fn void? view_default(entity::Context{ViewModel} context,el::Tree* tree,input::Event event,ui::Action action)
{
    ViewModel model=context.read()!;
    check(model.callbacks>0,"Generic callback updates the root target before the default handler borrows that same model");
    if(action)model.defaults++;
    tree.cancel_default(tree.default_token()!)!;context.set(model)!;
}
fn void retained_view_route() @noinline
{
    testing::Context* test=mem::new(testing::Context);test.init()!!;
    entity::Store{ViewModel}* store=mem::new(entity::Store{ViewModel});entity::Entity{ViewModel} model;
    ui::view::View{ViewModel} root_view;ls::Registry* registry=mem::new(ls::Registry);ls::Listener listener;
    test.@app(;gpui::App* app){
        store.init(app)!!;registry.init(app)!!;model=store.new({})!!;
        listener=lc::bind{ViewModel,uint}(registry,ls::mouse_down(),model.downgrade()!!,1,&view_callback)!!;
        model.@update(app;entity::Context{ViewModel} context){ViewModel value=context.read()!!;value.borrowed=listener;context.set(value)!!;}!!;
        root_view=ui::view::clone_entity{ViewModel}(app,model,&view_render)!!;
    }!!;
    testing::Visual visual=tv::open_clone{ViewModel}(test,root_view,{0,0,100,100})!!;(void)test.run_until_parked()!!;
    (void)tv::dispatch{ViewModel}(visual,mouse(input::Kind.PRESS),&view_default)!!;
    check(tv::dispatch{ViewModel}(visual,mouse(input::Kind.RELEASE),&view_default)!!==(ui::Action)7,"Retained testing route runs generic handlers and then actual fixed-action defaults");
    test.@app(;gpui::App* app){check(model.read(app)!!.callbacks==1 && model.read(app)!!.defaults==1,"Root model callback/default effects both survive checked borrow scopes");}!!;
    // Also test Window retirement preflight when Tree is reached directly.
    el::Tree* tree;
    visual.window.@update(null;ui::windows::Context scope){tree=&ui::windows::context_data(scope)!!.tree;}!!;
    test.@app(;gpui::App* app){
        Payload payload={.mode=Mode.REENTER,.tree=tree,.window=visual.window};
        // Separate target type avoids a callback borrowing the ViewModel below.
        entity::Store{Model} targets;targets.init(app)!!;entity::Entity{Model} target=targets.new({})!!;
        ls::Listener reentry=lc::adopt{Model,Payload}(registry,ls::mouse_down(),target.downgrade()!!,&payload,&callback)!!;
        tree.@frame({0,0,100,100},root();el::Frame frame){(void)frame.add(frame.root()!!,child().listen(reentry)!!)!!;frame.finish()!!;}!!;
        reentry.dispose();(void)tree.dispatch(mouse(input::Kind.PRESS))!!;
        tree.@frame({0,0,100,100},root();el::Frame frame){frame.finish()!!;}!!;
        target.release()!!;targets.close()!!;
    }!!;
    test.clear_windows()!!;root_view.release()!!;listener.dispose();registry.close()!!;model.release()!!;store.close()!!;test.close()!!;
    mem::free(registry);mem::free(store);mem::free(test);
}
fn void cached_reuse_and_ancestry() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();entity::Store{ViewModel}* models=mem::new(entity::Store{ViewModel});models.init(&f.app)!!;
    entity::Entity{ViewModel} model=models.new({})!!;
    ls::Listener listener=lc::bind{ViewModel,uint}(&f.listeners,ls::mouse_down(),model.downgrade()!!,1,&view_callback)!!;
    model.@update(&f.app;entity::Context{ViewModel} context){context.set((ViewModel){.borrowed=listener})!!;}!!;
    ui::view::View{ViewModel} typed=ui::view::clone_entity{ViewModel}(&f.app,model,&view_render)!!;
    ui::views::Registry views;views.init(&f.app)!!;ui::views::AnyView erased=ui::view::erase{ViewModel}(&views,&typed)!!;
    ui::views::CacheRegistry caches;caches.init(&f.app)!!;ui::views::CachedView cached=caches.cache_clone(erased)!!;
    for(uint pass=0;pass<2;pass++)f.tree.@frame({0,0,100,100},root();el::Frame builder){
        (void)cached.mount(builder,builder.root()!!,el::box((el::Key)20,60).width(el::px(90)).column(0,0))!!;builder.finish()!!;
    }!!;
    check(cached.info()!!.skip==ui::views::CacheSkip.NONE && cached.info()!!.hits==1 && cached.info()!!.renders==1 && cached.info()!!.layouts==1,"Listener-bearing cached subtree replays real paint/layout while rebuilding current input owner pins");
    listener.dispose();
    check(@fault_is(f.listeners.close(),ownership::OWNERS_REMAIN),"Cached descriptors and committed bank retain independent listener leases after caller release");
    (void)f.tree.dispatch(mouse(input::Kind.PRESS))!!;
    check(model.read(&f.app)!!.callbacks==1,"Cache-hit input invokes the real typed listener after caller lease release");
    ls::Listener modifier=lc::bind{ViewModel,uint}(&f.listeners,ls::modifiers_changed(),model.downgrade()!!,1,&view_callback)!!;
    model.@update(&f.app;entity::Context{ViewModel} context){ViewModel value=context.read()!!;value.borrowed=modifier;context.set(value)!!;}!!;
    ulong modifier_hits=cached.info()!!.hits;
    for(uint pass=0;pass<2;pass++)f.tree.@frame({0,0,100,100},root();el::Frame builder){
        (void)cached.mount(builder,builder.root()!!,el::box((el::Key)20,60).width(el::px(90)).column(0,0))!!;builder.finish()!!;
    }!!;modifier.dispose();
    f.tree.focus(f.tree.find({(el::Key)1,(el::Key)20,(el::Key)10})!!)!!;
    (void)f.tree.dispatch_event({.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::CONTROL})!!;
    check(cached.info()!!.hits==modifier_hits+1 && model.read(&f.app)!!.callbacks==2,"V257 cached subtree rebuilds fresh modifier listener ownership and committed ancestry on real paint reuse");
    model.@update(&f.app;entity::Context{ViewModel} context){context.set((ViewModel){})!!;}!!;
    ls::Listener ancestor=make(f,ls::key_down(),99);ulong prior_hits=cached.info()!!.hits;
    for(uint pass=0;pass<2;pass++)f.tree.@frame({0,0,100,100},root().listen(ancestor)!!;el::Frame builder){
        (void)cached.mount(builder,builder.root()!!,el::box((el::Key)20,60).width(el::px(90)).column(0,0))!!;builder.finish()!!;
    }!!;
    check(cached.info()!!.hits==prior_hits+1,"A plain subtree adds a genuine cache hit beneath an ancestor listener");
    f.tree.focus(f.tree.find({(el::Key)1,(el::Key)20,(el::Key)10})!!)!!;
    (void)f.tree.dispatch({.kind=input::Kind.KEY_DOWN,.key=input::Key.A})!!;
    check(read(f).count==1 && read(f).log[0]==99,"Cached focused descendants retain committed paths for live ancestor key handlers");
    f.tree.close()!!;ancestor.dispose();listener.dispose();cached.release()!!;caches.close()!!;erased.release()!!;views.close()!!;
    model.release()!!;models.close()!!;mem::free(models);f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
}
fn void v257_modifiers_changed() @noinline
{
    ls::Spec spec=ls::modifiers_changed();
    check(spec.valid(),"V257 modifiers-changed listener admits typed bubbling notification without drag payload");
    ls::Spec invalid=spec;invalid.phase=ls::Phase.CAPTURE;check(!invalid.valid(),"V257 modifiers notification has no capture-phase facade");
    invalid=spec;invalid.any_button=true;check(!invalid.valid(),"V257 modifiers notification rejects mouse-only filters");
    Fixture* f=mem::new(Fixture);f.init();
    ls::Listener root_a=make(f,spec,1);ls::Listener root_b=make(f,spec,2);
    ls::Listener leaf_a=make(f,spec,3);ls::Listener leaf_b=make(f,spec,4);
    frame(f,root().listen(root_a)!!.listen(root_b)!!,child().listen(leaf_a)!!.listen(leaf_b)!!);
    root_a.dispose();root_b.dispose();leaf_a.dispose();leaf_b.dispose();
    f.tree.focus(f.tree.find({(el::Key)1,(el::Key)2})!!)!!;
    el::EventResult result=f.tree.dispatch_event({.kind=input::Kind.MODIFIERS_CHANGED,.modifiers=input::CONTROL|input::SHIFT})!!;
    Model model=read(f);
    check(model.count==4 && model.log[0]==3 && model.log[1]==4 && model.log[2]==1 && model.log[3]==2 && model.modifiers==(input::CONTROL|input::SHIFT) && result.propagate && !result.action,"V257 modifiers bubble leaf to root in registration order with copied actual state");
    check(@fault_is(saved_capture.clone_owned(),ls::STALE_LISTENER_SCOPE) && @fault_is(saved_control.propagate(),ls::STALE_LISTENER_SCOPE),"V257 modifier callback capture and control expire");
    clear_log(f);f.tree.focus({})!!;(void)f.tree.dispatch_event({.kind=input::Kind.MODIFIERS_SYNC,.modifiers=input::ALT})!!;model=read(f);
    check(model.count==2 && model.log[0]==1 && model.log[1]==2 && model.input_kind==input::Kind.MODIFIERS_SYNC && model.modifiers==input::ALT,"V257 no-focus synchronization reaches root listeners without inventing a key");
    clear_log(f);ls::Listener stop=make(f,spec,5,Mode.STOP);ls::Listener after=make(f,spec,6);
    frame(f,root().listen(after)!!,child().listen(stop)!!);stop.dispose();after.dispose();f.tree.focus(f.tree.find({(el::Key)1,(el::Key)2})!!)!!;
    result=f.tree.dispatch_event({.kind=input::Kind.MODIFIERS_CHANGED})!!;
    check(read(f).count==1 && read(f).log[0]==5 && !result.propagate && result.consumed,"V257 modifier stop prevents remaining ancestors");
    clear_log(f);f.tree.invalidate_layout()!!;
    check(@fault_is(f.tree.dispatch_event({.kind=input::Kind.MODIFIERS_CHANGED}),el::STALE_LAYOUT) && !read(f).count,"V257 stale modifier path rejects before callback delivery");
    ls::Listener failure=make(f,spec,7,Mode.FAIL);frame(f,root(),child().listen(failure)!!);failure.dispose();clear_log(f);
    check(@fault_is(f.tree.dispatch_event({.kind=input::Kind.MODIFIERS_CHANGED}),CALLBACK_FAILURE),"V257 modifier callback faults propagate and unwind routing");
    frame(f,root(),child());(void)f.tree.dispatch_event({.kind=input::Kind.MODIFIERS_CHANGED})!!;
    f.close();check(f.drops==7,"V257 committed, replaced and faulting modifier captures dispose exactly once");mem::free(f);
}
fn void run()
{
    ordering_defaults();click_source_state();ownership_failure_reentry();editor_tokens();hit_order_keys_and_groups();staged_owners_and_weak_targets();retained_view_route();cached_reuse_and_ancestry();v257_modifiers_changed();
    io::printn("Element listeners V222: real capture/bubble/default/click state/ownership checks passed; portable typed routing, no OS input");
}
