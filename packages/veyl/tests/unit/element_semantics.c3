module element_semantics_checks;
import ui,ui::elements @public,ui::accessibility @public,accessibility @public,gpui @public,platform,std::io,libc;
import gpui::entity @public,ui::accessibility::capture,ui::accessibility::window,ui::text_input,text::editing,text,testing @public,testing::view;
import ui::view,ui::views @public,ui::windows @public,ui::window @public,input,input::listeners @public,input::listeners::capture;
import gpui::desktop @public,desktop_checks @public,platform::windowing,platform::desktop @public;
import ui::dynamic @public;
import ownership;
alias el=module ui::elements;alias sem=module ui::accessibility;alias a11y=module accessibility;
alias entity=module gpui::entity;alias sc=module ui::accessibility::capture;alias sw=module ui::accessibility::window;alias edit=module text::editing;
alias lc=module input::listeners::capture;alias ls=module input::listeners;
excuse { FRAME_FAILURE,HANDLER_FAILURE }
fn void check(bool value,String message){if(!value){io::eprintfn("ELEMENT SEMANTICS FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn a11y::NodeId named(a11y::Snapshot* snapshot,String id)
{foreach(node:snapshot.data.nodes[:snapshot.data.count])if(snapshot.has_string(node.id,a11y::StringProperty.AUTHOR_ID)!! && snapshot.string(node.id,a11y::StringProperty.AUTHOR_ID)!!==id)return node.id;return a11y::ROOT;}
fn void basic()
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;el::Tree tree;tree.init(app)!!;
    tree.enable_accessibility("Example")!!;(void)tree.request_accessibility(true)!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,100).column(0,0);el::Frame frame){
        (void)frame.add(frame.root()!!,el::box((el::Key)2,30).width(el::px(70)).on_click((ui::Action)7).accessible_button("Run"))!!;frame.finish()!!;
    }!!;
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;
    check(snapshot.count()!!==2 && snapshot.valid()!!,"Real committed role metadata projects into a checked copied snapshot");
    check(tree.dispatch_accessibility({.target=snapshot.stamp(a11y::ROOT)!!,.action=a11y::Action.FOCUS})!!.fallback==a11y::Builtin.NONE,"Known root/unsupported action is ignored rather than fabricated as a control target");
    tree.close()!!;check(snapshot.valid()!!,"Copied semantic snapshots remain readable after Tree close");app.close()!!;
    mem::free(snapshot);mem::free(app);
}
fn el::Element root()=>el::box((el::Key)1,100).column(0,0);
fn void? draw(el::Tree* tree,el::Element child)
{tree.@frame({0,0,100,100},root();el::Frame frame){(void)frame.add(frame.root()!,child)!;frame.finish()!;}!;}
fn void metadata_and_transactions() @noinline
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Metadata")!!;(void)tree.request_accessibility(true)!!;
    char[6] description={'B','e','f','o','r','e'};sem::Semantics properties={.selected={true,false},.expanded={true,true},.toggled={true,a11y::Toggled.MIXED},.orientation={true,a11y::Orientation.HORIZONTAL}};
    properties.text(a11y::StringProperty.DESCRIPTION,(String)description[..])!!;properties.number(a11y::NumberProperty.VALUE,3.5)!!;properties.number(a11y::NumberProperty.STEP,0.5)!!;properties.index(a11y::IndexProperty.LEVEL,2)!!;
    el::Element child=el::box((el::Key)2,30).width(el::px(70)).bg(ui::rgb(0x123456)).on_click((ui::Action)7).semantics(&properties).accessible_button("Run").accessibility_id("button");
    tree.state.device_scale=1.5f;
    tree.@frame({0,0,100,100},root();el::Frame frame){
        (void)frame.add(frame.root()!!,child)!!;description[0]='X';frame.finish()!!;
    }!!;
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;a11y::NodeId id=named(snapshot,"button");a11y::Node node;snapshot.copy_node(id,&node)!!;
    check(id!=a11y::ROOT && snapshot.string(id,a11y::StringProperty.DESCRIPTION)!!=="Before" && node.role==a11y::Role.BUTTON && node.selected.present && !node.selected.value && node.expanded.value && node.toggled.value==a11y::Toggled.MIXED && node.numbers[(uint)a11y::NumberProperty.VALUE].value==3.5 && node.indices[(uint)a11y::IndexProperty.LEVEL].value==2,"Admission copies UTF8 and actual role/optional/numeric/state properties independently of caller storage");
    check(node.geometry.logical.width==70 && node.geometry.device.width==105 && node.geometry.scale==1.5 && node.actions&(1U<<(uint)a11y::Action.CLICK) && node.actions&(1U<<(uint)a11y::Action.FOCUS),"Committed logical bounds scale exactly once and real Action/focus controls advertise actual builtins");
    ulong epoch=tree.state.committed_epoch;ulong revision=snapshot.revision;sz quads=tree.quads()!!.len;
    el::Path absent={.depth=2};absent.keys[0]=(el::Key)1;absent.keys[1]=(el::Key)999;
    sem::Semantics bad_relation;bad_relation.relate(a11y::RelationKind.LABELLED_BY,absent)!!;
    el::Element invalid=el::box((el::Key)2,20).semantics(&bad_relation).accessible_button("Bad");
    check(@fault_is(draw(&tree,invalid),sem::INVALID_SEMANTICS) && tree.state.committed_epoch==epoch && tree.quads()!!.len==quads,"Late missing relation aborts the complete visual/semantic publication transaction");
    tree.copy_accessibility_snapshot(snapshot)!!;check(snapshot.revision==revision && named(snapshot,"button")==id,"Failed frame preserves old semantic snapshot and keyed identities");
    properties.text(a11y::StringProperty.DESCRIPTION,"Recovered")!!;draw(&tree,child)!!;tree.copy_accessibility_snapshot(snapshot)!!;check(named(snapshot,"button")==id && snapshot.revision==revision+1,"Recovery reuses retained keyed identity despite failed candidate allocations");
    a11y::NodeStamp old=snapshot.stamp(id)!!;
    draw(&tree,el::box((el::Key)3,10))!!;draw(&tree,child)!!;tree.copy_accessibility_snapshot(snapshot)!!;a11y::NodeId returned=named(snapshot,"button");
    check(returned!=id && @fault_is(tree.dispatch_accessibility({.target=old,.action=a11y::Action.CLICK}),a11y::STALE_NODE),"Removed/reintroduced keyed generations receive new identities and old requests cannot alias them");
    char[4096] large;foreach(&byte:large)*byte='x';epoch=tree.state.committed_epoch;revision=snapshot.revision;quads=tree.quads()!!.len;
    sem::Semantics large_value;large_value.text(a11y::StringProperty.VALUE,(String)large[..])!!;
    tree.@frame({0,0,100,100},root();el::Frame frame){
        for(uint i=0;i<16;i++)(void)frame.add(frame.root()!!,el::box((el::Key)(10+i),1).semantics(&large_value).role(a11y::Role.LABEL).bg(ui::rgb(0xffffff)))!!;
        check(@fault_is(frame.finish(),a11y::CAPACITY),"Snapshot text budget rejects late projection before visual publication");
    }!!;
    tree.copy_accessibility_snapshot(snapshot)!!;check(tree.state.committed_epoch==epoch && snapshot.revision==revision && tree.quads()!!.len==quads,"Late projection capacity failure preserves both committed outputs and ownership");
    tree.close()!!;app.close()!!;mem::free(snapshot);mem::free(app);
}
fn void? focus_frame(el::Tree* tree)
{
    sem::Semantics selected={.selected={true,true}};sem::Semantics unicode;unicode.text(a11y::StringProperty.VALUE,"é😀")!;
    tree.@frame({0,0,100,100},root();el::Frame frame){
        el::Node omitted=frame.add(frame.root()!,el::box((el::Key)5,60).column(0,0).role(a11y::Role.GENERIC_CONTAINER))!;
        el::Node group=frame.add(omitted,el::box((el::Key)6,50).column(0,0).role(a11y::Role.LIST_BOX).accessibility_id("group").focusable())!;
        (void)frame.add(group,el::box((el::Key)7,20).semantics(&selected).role(a11y::Role.LIST_BOX_OPTION).accessibility_id("item").aria_active_descendant())!;
        el::Node clip=frame.add(frame.root()!,el::box((el::Key)8,20).width(el::px(10)).column(0,0).clip())!;
        (void)frame.add(clip,el::box((el::Key)9,15).width(el::px(70)).absolute().left(el::px(20)).semantics(&unicode).role(a11y::Role.LABEL).accessibility_id("clipped").opacity(0))!;
        frame.finish()!;
    }!;
}
fn void focus_omission_and_activation() @noinline
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Focus")!!;
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);
    tree.@frame({0,0,100,100},root();el::Frame frame){
        (void)tree.request_accessibility(true)!!;(void)frame.add(frame.root()!!,el::box((el::Key)2,10).accessible_button("Late"))!!;frame.finish()!!;
    }!!;
    check(@fault_is(tree.copy_accessibility_snapshot(snapshot),a11y::NO_SNAPSHOT) && tree.accessibility_status()!!.needs_initial,"Activation after frame begin cannot publish a partial tree and requires a fresh full frame");
    tree.state.device_scale=2;focus_frame(&tree)!!;
    tree.focus(tree.find({(el::Key)1,(el::Key)5,(el::Key)6})!!)!!;focus_frame(&tree)!!;tree.copy_accessibility_snapshot(snapshot)!!;
    a11y::NodeId group=named(snapshot,"group");a11y::NodeId item=named(snapshot,"item");a11y::NodeId clipped=named(snapshot,"clipped");a11y::Node node;snapshot.copy_node(group,&node)!!;
    check(snapshot.count()!!==4 && node.parent==a11y::ROOT && snapshot.real_focus()!!==group && snapshot.focus()!!==item,"GenericContainer omission flattens parents and active descendant replaces only reported focus below the actual focused ancestor");
    snapshot.copy_node(clipped,&node)!!;
    check(node.geometry.logical.width==70 && node.geometry.device.width==140 && snapshot.string(clipped,a11y::StringProperty.VALUE)!!=="é😀","Semantics preserve source full scaled bounds and UTF8 value despite zero paint opacity and empty clipped hit geometry");
    ulong revision=snapshot.revision;
    tree.@frame({0,0,100,100},root();el::Frame frame){
        (void)frame.add(frame.root()!!,el::box((el::Key)2,10).accessible_button("Discard"))!!;
        (void)tree.request_accessibility(false)!!;frame.finish()!!;
    }!!;
    tree.copy_accessibility_snapshot(snapshot)!!;check(snapshot.revision==revision && !tree.accessibility_status()!!.active,"End-of-frame deactivation discards semantic update while allowing visual commit, preserving independent old copied snapshot");
    tree.close()!!;app.close()!!;mem::free(snapshot);mem::free(app);
}
fn void trap_frame(el::Tree* tree,uint item=4,bool scoped=true)
{
    tree.@frame({0,0,100,100},root();el::Frame frame){
        (void)frame.add(frame.root()!!,el::box((el::Key)2,20).on_click((ui::Action)2).accessible_button("Outside").accessibility_id("outside"))!!;
        if(scoped)
        {
            el::Node scope=frame.add(frame.root()!!,el::box((el::Key)3,70).column(0,0).focus_scope().role(a11y::Role.GROUP))!!;
            (void)frame.add(scope,el::box((el::Key)item,20).on_click((ui::Action)3).accessible_button("Inside").accessibility_id("inside"))!!;
        }
        frame.finish()!!;
    }!!;
}
fn void committed_focus_repair() @noinline
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Traps")!!;(void)tree.request_accessibility(true)!!;
    trap_frame(&tree);el::ElementId outside=tree.find({(el::Key)1,(el::Key)2})!!;tree.focus(outside)!!;
    el::FocusTrap trap=tree.push_focus_trap(tree.find({(el::Key)1,(el::Key)3})!!)!!;
    trap_frame(&tree,5);a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;
    check(tree.focused()!!.equals(tree.find({(el::Key)1,(el::Key)3,(el::Key)5})!!) && snapshot.real_focus()!!==a11y::ROOT,"Removed focused child is absent from this painted/semantic frame while trap repair is pending for next frame");
    trap_frame(&tree,5);tree.copy_accessibility_snapshot(snapshot)!!;
    check(snapshot.real_focus()!!==named(snapshot,"inside"),"Next full frame publishes the repaired focus that it actually registers and paints");
    trap_frame(&tree,5,false);tree.copy_accessibility_snapshot(snapshot)!!;
    check(tree.focused()!!.equals(outside) && snapshot.real_focus()!!==a11y::ROOT && @fault_is(tree.pop_focus_trap(trap),el::STALE_FOCUS_TRAP),"Retired trap restores pending public focus without retroactively rewriting this committed semantic snapshot");
    trap_frame(&tree,5,false);tree.copy_accessibility_snapshot(snapshot)!!;
    check(snapshot.real_focus()!!==named(snapshot,"outside"),"Saved focus is reported on the next matching painted frame");
    el::ElementId current=tree.focused()!!;
    draw(&tree,el::box((el::Key)2,20).on_click((ui::Action)2).accessible_button("Outside").accessibility_id("outside").enabled(false))!!;
    tree.copy_accessibility_snapshot(snapshot)!!;
    check(!tree.focused()!!.slot && snapshot.real_focus()!!==a11y::ROOT && current.slot,"Disabled retained node cannot be announced as focused when it has no registered candidate focus entry");
    tree.close()!!;app.close()!!;mem::free(snapshot);mem::free(app);
}
struct Editor {edit::Buffer buffer;ui::text_input::Controller controller;}
struct Model
{
    Editor* editor;text::Font font;sem::Handler[3] editing;sem::Handler custom;ls::Listener pointer;
    uint clicks,semantic_calls,pointer_calls,defaults;bool prevent,fail,custom_click,handler_fail,handler_reenter;
    ui::windows::AnyWindowHandle window;
}
struct Payload {uint* drops;bool fail,reenter;ui::windows::AnyWindowHandle window;}
fn void Payload.dispose(&self){if(self.drops)(*self.drops)++;*self={};}
sem::Control saved_control;
fn void? semantic_action(sc::View{Model,Payload} capture,entity::Context{Model} context,sem::Control control,sem::Event event)
{
    Model model=context.read()!;model.semantic_calls++;
    if(event.request.action==a11y::Action.CLICK){model.clicks+=10;}
    else {(void)control.edit(&model.editor.controller,&model.editor.buffer)!;}
    context.set(model)!;saved_control=control;
    Payload* payload=sem::scope_payload(capture.scope,Payload)!;
    if(payload.reenter || model.handler_reenter)
    {
        ui::windows::AnyWindowHandle window=model.handler_reenter ? model.window:payload.window;
        check(@fault_is(window.remove(),ui::windows::WINDOW_BUSY),"Semantic callbacks cannot retire their active retained Window");
        check(@fault_is(sem::scope_registry(control.scope)!!.tree.close(),el::FRAME_BUSY),"Semantic callbacks cannot free current tree/action scopes");
        check(@fault_is(sem::scope_registry(control.scope)!!.close(),sem::HANDLER_BUSY),"Handler registry cannot close while scoped callback authority is live");
        check(@fault_is(sem::scope_registry(control.scope)!!.tree.dispatch_accessibility(event.request),el::FRAME_BUSY),"Recursive semantic delivery rejects before reusing target/capture userdata");
    }
    if(payload.fail || model.handler_fail)return HANDLER_FAILURE~;
}
fn void? pointer_action(lc::View{Model,uint} capture,entity::Context{Model} context,ls::Control control,ls::Event event)
{Model model=context.read()!;model.pointer_calls+=capture.read()!;context.set(model)!;if(model.prevent)control.prevent_default()!;}
fn void? render(entity::Context{Model} context,el::ComposeContext builder)
{
    Model model=context.read()!;
    sem::Handler[1] custom={model.custom};
    el::Element button=el::box((el::Key)10,25).width(el::px(80)).on_click((ui::Action)7).accessible_button("Run").accessibility_id("button");
    if(model.pointer.registry)button=button.listen(model.pointer)!;
    if(model.custom_click)button=button.a11y_handlers(custom[..])!;
    (void)builder.add(button)!;
    el::Element field=el::box((el::Key)20,30).width(el::px(150)).text_field((ui::Action)8,model.editor.buffer.value()!,20,model.editor.buffer.selection()!,ui::rgb(0xffffff)).font(model.font).accessible_editor("Input").accessibility_id("editor").aria_builtin(a11y::Action.BLUR)!;
    field=field.a11y_handlers(model.editing[..])!;
    (void)builder.add(field)!;
    if(model.fail)return FRAME_FAILURE~;
}
fn void? ordinary(entity::Context{Model} context,el::Tree* tree,input::Event event,ui::Action action)
{
    Model model=context.read()!;model.defaults++;
    if(action==(ui::Action)7)model.clicks++;
    el::ElementId target=tree.find({(el::Key)1,(el::Key)2,(el::Key)20})!;
    edit::Change change=model.editor.controller.dispatch(tree,target,&model.editor.buffer,event,{},tree.default_token()!)!;
    if(try token=tree.default_token()){if(token.present())tree.cancel_default(token)!;}
    context.set(model)!;(void)change;
}
fn void? wrong_handler(entity::Context{uint} context,el::Tree* tree,input::Event event,ui::Action action){}
struct Fixture
{
    testing::Context context;entity::Store{Model} models;entity::Entity{Model} model;ui::view::View{Model} view;
    sem::Registry handlers;ls::Registry listeners;sem::Handler[3] editing;sem::Handler custom;ls::Listener pointer;
    testing::Visual visual;Editor* editor;uint drops;
}
fn void Fixture.init(&self)
{
    self.context.init()!!;self.editor=mem::new(Editor);self.editor.buffer=edit::buffer("A")!!;
    self.context.@app(;gpui::App* app){
        self.models.init(app)!!;self.handlers.init(app)!!;self.listeners.init(app)!!;
        self.model=self.models.new({.editor=self.editor,.font=platform::capabilities().shaped_text ? (text::Font){}:text::font("GPUI-C3-MetricsProbe")!!})!!;
        a11y::Action[3] actions={a11y::Action.SET_VALUE,a11y::Action.REPLACE_SELECTED_TEXT,a11y::Action.SET_TEXT_SELECTION};
        foreach(i,action:actions){Payload value={.drops=&self.drops};self.editing[i]=sc::adopt{Model,Payload}(&self.handlers,action,self.model.downgrade()!!,&value,&semantic_action)!!;}
        Payload custom={.drops=&self.drops};self.custom=sc::adopt{Model,Payload}(&self.handlers,a11y::Action.CLICK,self.model.downgrade()!!,&custom,&semantic_action)!!;
        self.pointer=lc::bind{Model,uint}(&self.listeners,ls::mouse_down(),self.model.downgrade()!!,1,&pointer_action)!!;
        self.model.@update(app;entity::Context{Model} context){Model value=context.read()!!;value.editing=self.editing;value.custom=self.custom;value.pointer=self.pointer;context.set(value)!!;}!!;
        self.view=ui::view::clone_entity{Model}(app,self.model,&render)!!;
    }!!;
    self.visual=testing::view::open_clone{Model}(&self.context,self.view,{0,0,180,100})!!;
    self.visual.window.enable_accessibility("Retained")!!;(void)self.visual.window.request_accessibility(true)!!;(void)self.context.run_until_parked()!!;
}
fn void Fixture.close(&self)
{
    self.context.clear_windows()!!;self.view.release()!!;self.pointer.dispose();foreach(&handler:self.editing)handler.dispose();self.custom.dispose();
    check(self.drops==4,"All adopted semantic captures drop once after frame, Store, and caller pins retire");
    self.handlers.close()!!;self.listeners.close()!!;self.model.release()!!;self.models.close()!!;self.context.close()!!;mem::free(self.editor);
}
fn a11y::ActionRequest request(Fixture* f,a11y::Snapshot* snapshot,String id,a11y::Action action,a11y::ActionData data={})
{f.visual.window.copy_accessibility_snapshot(snapshot)!!;return {snapshot.stamp(named(snapshot,id))!!,action,data};}
fn sw::Result{Model}? dispatch(Fixture* f,a11y::ActionRequest request)
{return sw::dispatch{Model}(testing::view::typed{Model}(f.visual)!,request,&ordinary);}
fn Model model(Fixture* f)
{Model value;f.context.@app(;gpui::App* app){value=f.model.read(app)!!;}!!;return value;}
fn void update(Fixture* f,bool prevent=false,bool custom=false,bool fail=false)
{f.context.@app(;gpui::App* app){f.model.@update(app;entity::Context{Model} context){Model value=context.read()!!;value.prevent=prevent;value.custom_click=custom;value.fail=fail;context.set(value)!!;}!!;}!!;(void)f.context.run_until_parked()!!;}
fn void actual_actions_and_editing() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);
    a11y::ActionRequest click=request(f,snapshot,"button",a11y::Action.CLICK);sw::Result{Model} result=dispatch(f,click)!!;
    check(!result.delivered && result.input_events==2 && result.action==(ui::Action)7 && model(f).clicks==1 && model(f).pointer_calls==1,"Unmatched accessibility Click uses actual generic listener and legacy Action/default model route exactly once");
    (void)f.context.run_until_parked()!!;
    check(@fault_is(dispatch(f,click),a11y::STALE_NODE),"A native request from an older published revision cannot replay after visual/semantic commit");
    update(f,true);result=dispatch(f,request(f,snapshot,"button",a11y::Action.CLICK))!!;
    check(!result.action && model(f).clicks==1 && model(f).pointer_calls==2,"Generic prevent_default blocks actual accessibility-generated click Action using the same T189 token pipeline");
    update(f,false,true);uint defaults=model(f).defaults;uint pointers=model(f).pointer_calls;
    ui::window::WindowHandle{uint} wrong={f.visual.window};
    check(@fault_is(sw::dispatch{uint}(wrong,request(f,snapshot,"button",a11y::Action.CLICK),&wrong_handler),ui::windows::TYPE_MISMATCH) && !model(f).semantic_calls,"Typed Window mismatch rejects before any custom handler userdata is invoked");
    result=dispatch(f,request(f,snapshot,"button",a11y::Action.CLICK))!!;
    check(result.delivered && !result.input_events && model(f).clicks==11 && model(f).defaults==defaults && model(f).pointer_calls==pointers,"Custom typed weak-target handler takes source precedence over built-in input fallback without root borrow conflict");
    check(@fault_is(saved_control.element(),sem::STALE_SEMANTIC_SCOPE),"Copied semantic Control expires at callback completion");
    (void)f.context.run_until_parked()!!;
    result=dispatch(f,request(f,snapshot,"editor",a11y::Action.FOCUS))!!;el::ElementId target=f.visual.find({(el::Key)1,(el::Key)2,(el::Key)20})!!;f.visual.expect_focus(target)!!;
    (void)f.context.run_until_parked()!!;
    a11y::NodeId editor=named(snapshot,"editor");(void)editor;
    a11y::ActionData unicode=a11y::value_data("é😀")!!;
    result=dispatch(f,request(f,snapshot,"editor",a11y::Action.SET_VALUE,unicode))!!;
    check(result.delivered && f.editor.buffer.value()!!=="é😀" && f.editor.controller.history.count==2,"Scoped SetValue changes real UTF8 Buffer and History rather than returning a fabricated semantic result");
    check(f.editor.controller.history.undo(&f.editor.buffer)!!.text_changed && f.editor.buffer.value()!!=="A" && f.editor.buffer.selection()!!.caret==1,"SetValue undo restores original text and original pre-select-all caret");
    if(platform::capabilities().shaped_text)
    {
        (void)f.editor.controller.history.redo(&f.editor.buffer)!!;f.visual.window.refresh()!!;(void)f.context.run_until_parked()!!;f.visual.window.copy_accessibility_snapshot(snapshot)!!;
        a11y::Node node;snapshot.copy_node(named(snapshot,"editor"),&node)!!;a11y::NodeId run=node.selection.anchor.node;
        check(snapshot.character_lengths(run)!!.len==2 && snapshot.character_lengths(run)!![0]==3 && snapshot.character_lengths(run)!![1]==4,"Native-capable retained editor projects combining/emoji grapheme byte lengths and selection into a real synthetic TextRun");
        (void)f.editor.controller.history.undo(&f.editor.buffer)!!;
    }
    f.visual.window.refresh()!!;(void)f.context.run_until_parked()!!;
    f.visual.window.copy_accessibility_snapshot(snapshot)!!;a11y::Node textnode;snapshot.copy_node(named(snapshot,"editor"),&textnode)!!;
    a11y::ActionData selection={.kind=a11y::DataKind.TEXT_SELECTION,.selection={{textnode.selection.anchor.node,0},{textnode.selection.anchor.node,1}}};
    (void)dispatch(f,request(f,snapshot,"editor",a11y::Action.SET_TEXT_SELECTION,selection))!!;
    check(f.editor.buffer.selection()!!.anchor==0 && f.editor.buffer.selection()!!.caret==1,"Native character positions map through copied committed grapheme offsets into actual editor selection");
    (void)f.context.run_until_parked()!!;
    (void)dispatch(f,request(f,snapshot,"editor",a11y::Action.REPLACE_SELECTED_TEXT,a11y::value_data("B")!!))!!;
    check(f.editor.buffer.value()!!=="B","ReplaceSelectedText follows the real existing selection and undo stack");
    (void)f.context.run_until_parked()!!;
    a11y::ActionData bad=a11y::value_data("bad\nline")!!;String prior=f.editor.buffer.value()!!;
    check(@fault_is(dispatch(f,request(f,snapshot,"editor",a11y::Action.SET_VALUE,bad)),edit::INVALID_TEXT) && f.editor.buffer.value()!!==prior,"Invalid single-line editor value fails before Buffer/History mutation and unwinds handler scope");
    (void)dispatch(f,request(f,snapshot,"editor",a11y::Action.BLUR))!!;
    f.visual.expect_focus({})!!;
    f.close();mem::free(snapshot);mem::free(f);
}
fn void handler_faults_and_cache() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();update(f,false,true);
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);
    check(@fault_is(f.handlers.close(),ownership::OWNERS_REMAIN),"Frame and Store pins preflight registry close without dropping live handlers");
    f.context.@app(;gpui::App* app){
        f.model.@update(app;entity::Context{Model} context){Model value=context.read()!!;value.handler_fail=true;value.handler_reenter=true;value.window=f.visual.window;context.set(value)!!;}!!;
    }!!;(void)f.context.run_until_parked()!!;
    check(@fault_is(dispatch(f,request(f,snapshot,"button",a11y::Action.CLICK)),HANDLER_FAILURE) && @fault_is(saved_control.element(),sem::STALE_SEMANTIC_SCOPE),"Callback fault unwinds Tree/Store/registry scopes and suppresses fallback; prior model effects remain caller effects");
    f.context.@app(;gpui::App* app){
        check(f.model.read(app)!!.clicks==10,"Callback model effects before its fault are not claimed rolled back");
        f.model.@update(app;entity::Context{Model} context){Model value=context.read()!!;value.handler_fail=false;context.set(value)!!;}!!;
    }!!;(void)f.context.run_until_parked()!!;
    check(dispatch(f,request(f,snapshot,"button",a11y::Action.CLICK))!!.delivered,"Subsequent independent callback succeeds after fault/reentry guards recover");
    (void)f.context.run_until_parked()!!;
    f.visual.window.copy_accessibility_snapshot(snapshot)!!;ulong revision=snapshot.revision;testing::SceneInfo scene=f.visual.scene_info()!!;
    f.context.@app(;gpui::App* app){f.model.@update(app;entity::Context{Model} context){Model value=context.read()!!;value.fail=true;context.set(value)!!;}!!;}!!;
    check(@fault_is(f.context.run_until_parked(),FRAME_FAILURE),"Actual retained render fault aborts admitted semantic owners");
    f.visual.window.copy_accessibility_snapshot(snapshot)!!;check(snapshot.revision==revision && f.visual.scene_info()!!.epoch==scene.epoch,"Retained view failure preserves old semantic revision and copied inspection/scene epoch together");
    update(f,false,true);
    f.context.@app(;gpui::App* app){
        uint thread=app.thread;app.thread++;check(@fault_is(f.handlers.close(),gpui::WRONG_THREAD),"Handler registry main-thread guard remains ordinary runtime admission");app.thread=thread;
        sem::Registry moved=f.handlers;check(@fault_is(moved.close(),ownership::REGISTRY_MOVED),"Copied exclusive semantic registry fails its anchor");
        ui::views::AnyView source=f.visual.window.root_clone()!!;ui::views::CacheRegistry caches;caches.init(app)!!;ui::views::CachedView cached=caches.cache_clone(source)!!;
        el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Cached")!!;(void)tree.request_accessibility(true)!!;
        for(uint pass=0;pass<2;pass++)tree.@frame({0,0,180,100},root();el::Frame frame){
            (void)cached.mount(frame,frame.root()!!,el::box((el::Key)2,100).width(el::px(180)).column(0,0))!!;frame.finish()!!;
        }!!;
        check(cached.info()!!.skip==ui::views::CacheSkip.UNSUPPORTED && !cached.info()!!.hits && cached.info()!!.renders==2,"Semantic/handler-bearing cached view falls back to real composition with compatible cloned ownership");
        tree.copy_accessibility_snapshot(snapshot)!!;check(named(snapshot,"editor")!=a11y::ROOT,"Uncached fallback projects actual retained editor semantics");
        tree.close()!!;cached.release()!!;caches.close()!!;source.release()!!;
    }!!;
    f.close();mem::free(snapshot);mem::free(f);
}
fn void dynamic_and_dead_weak() @noinline
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;entity::Store{Model} targets;targets.init(app)!!;entity::Entity{Model} target=targets.new({})!!;
    sem::Registry registry;registry.init(app)!!;uint drops=0;Payload payload={.drops=&drops};
    sem::Handler handler=sc::adopt{Model,Payload}(&registry,a11y::Action.CLICK,target.downgrade()!!,&payload,&semantic_action)!!;sem::WeakHandler weak=handler.downgrade()!!;sem::Handler copied=handler;
    ui::dynamic::Registry dynamic;dynamic.init(app)!!;char[4] label={'N','a','m','e'};
    char[3] hint={'o','l','d'};sem::Semantics rich;rich.text(a11y::StringProperty.DESCRIPTION,(String)hint[..])!!;
    sem::Handler[1] handlers={handler};
    ui::dynamic::AnyElement description=dynamic.element(el::box((el::Key)2,20).width(el::px(60)).on_click((ui::Action)7).semantics(&rich).accessible_button((String)label[..]).accessibility_id("dynamic").a11y_handlers(handlers[..])!!)!!;
    handler.dispose();label[0]='X';hint[0]='X';rich.text(a11y::StringProperty.DESCRIPTION,"new")!!;handlers[0]={};check(@fault_is(copied.action(),ownership::STALE_HANDLE),"Assignment never retains an adopted semantic callback owner");
    el::Tree tree;tree.init(app)!!;tree.enable_accessibility("Delayed")!!;(void)tree.request_accessibility(true)!!;
    tree.@frame({0,0,100,100},root();el::Frame frame){(void)description.attach(frame,frame.root()!!)!!;frame.finish()!!;}!!;dynamic.close()!!;
    a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;a11y::NodeId id=named(snapshot,"dynamic");
    check(snapshot.string(id,a11y::StringProperty.LABEL)!!=="Name" && snapshot.string(id,a11y::StringProperty.DESCRIPTION)!!=="old" && !drops,"Delayed description copies rich spec/strings/handler slice before caller mutation and pins adopted handler through later admission");
    sem::Handler upgraded=weak.upgrade()!!;upgraded.dispose();target.release()!!;targets.close()!!;
    sem::SemanticDispatch result=tree.dispatch_accessibility({snapshot.stamp(id)!!,a11y::Action.CLICK,{}})!!;
    check(result.delivered && result.fallback==a11y::Builtin.NONE,"Expired weak target is skipped inside matched custom source handler without triggering unintended built-in fallback");
    tree.close()!!;check(drops==1 && @fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Last frame/Store pin drops capture once and old weak metadata never upgrades after retirement");registry.close()!!;app.close()!!;mem::free(snapshot);mem::free(app);
}
alias host=module gpui::desktop;alias fake=module desktop_checks;alias controls=module platform::windowing;
struct HostModel {uint height,clicks;}
struct HostProbe
{
    fake::Trace trace;a11y::ProviderStatus status;a11y::Snapshot* snapshot;
    uint installations,queries,publications,drains,titles,clears;bool fail_query,fail_publish,queued,fail_title,fail_clear;float scale;
    char[256] title;uint title_length;
}
fn controls::State? host_geometry(void* user,void* target)
{
    HostProbe* probe=user;fake::Terminal* terminal=target;
    return {.bounds={0,0,terminal.width,terminal.height},.restore_bounds={0,0,terminal.width,terminal.height},.dpi=(uint)(probe.scale*96),.scale=probe.scale,.awareness=controls::DpiAwareness.PER_MONITOR_V2,.visible=true,.active=true};
}
fn a11y::ProviderStatus? host_query(void* user,void* target)
{
    HostProbe* probe=user;probe.queries++;
    check(@fault_is(probe.trace.host.close(),host::HOST_BUSY),"Backend status scope cannot reenter checked Host close");
    if(probe.fail_query)return a11y::PROVIDER_FAILED~;
    return probe.status;
}
fn a11y::ProviderStatus? host_install(void* user,void* target)
{
    HostProbe* probe=user;
    if(!probe.status.installed){probe.installations++;ulong generation=probe.status.generation+1;ulong demand=probe.status.demand_serial;probe.status={.installed=true,.generation=generation,.demand_serial=demand};}
    check(@fault_is(ui::windows::access(probe.trace.current)!!.tree.close(),el::FRAME_BUSY),"UIA-capable install protects the checked Tree while native code may reenter");
    return host_query(user,target);
}
fn a11y::ProviderStatus? host_publish(void* user,void* target,a11y::Snapshot* snapshot)
{
    HostProbe* probe=user;probe.publications++;
    check(@fault_is(probe.trace.current.remove(),ui::windows::WINDOW_BUSY) && @fault_is(ui::windows::access(probe.trace.current)!!.tree.close(),el::FRAME_BUSY),"Publication preflights Window/Tree retirement before copied snapshot crosses backend boundary");
    if(probe.fail_publish)return a11y::PROVIDER_FAILED~;
    check(snapshot.valid()!!,"Host sends an independently validated complete copied Snapshot");
    *probe.snapshot=*snapshot;probe.status.published_tree=snapshot.tree;probe.status.published_revision=snapshot.revision;return probe.status;
}
fn void? host_clear(void* user,void* target)
{HostProbe* probe=user;probe.clears++;if(probe.fail_clear)return a11y::PROVIDER_FAILED~;probe.status={.generation=probe.status.generation,.demand_serial=probe.status.demand_serial+1};}
fn void? host_title(void* user,void* target,String title)
{
    HostProbe* probe=user;probe.titles++;
    if(probe.fail_title)return a11y::PROVIDER_FAILED~;
    foreach(i,byte:title)probe.title[i]=byte;probe.title_length=(uint)title.len;
}
fn uint? host_drain(void* user,void* target,a11y::ActionRequest[] output)
{
    HostProbe* probe=user;probe.drains++;
    if(!probe.queued)return 0;if(!output.len)return a11y::CAPACITY~;
    output[0]={.target=probe.snapshot.stamp(named(probe.snapshot,"host-button"))!,.action=a11y::Action.CLICK};probe.queued=false;return 1;
}
fn void? host_render(entity::Context{HostModel} context,el::ComposeContext compose)
{
    HostModel model=context.read()!;
    (void)compose.add(el::box((el::Key)10,(float)model.height).width(el::px(80)).bg(ui::rgb(model.clicks ? 0xff0000:0x0000ff)).on_click((ui::Action)7).accessible_button("Host").accessibility_id("host-button"))!;
}
fn void? host_input(entity::Context{HostModel} context,el::Tree* tree,input::Event event,ui::Action action)
{HostModel model=context.read()!;if(action==(ui::Action)7){model.clicks++;context.set(model)!;}}
fn void host_demand_and_retry() @noinline
{
    gpui::App* app=mem::new(gpui::App);app.init()!!;entity::Store{HostModel} models;models.init(app)!!;entity::Entity{HostModel} model=models.new({24,0})!!;
    ui::views::Registry views;views.init(app)!!;ui::view::View{HostModel} typed=ui::view::clone_entity{HostModel}(app,model,&host_render)!!;
    ui::views::AnyView root_view=ui::view::erase{HostModel}(&views,&typed)!!;
    host::Host desktop;HostProbe* probe=mem::new(HostProbe);probe.scale=1.5f;probe.snapshot=mem::new(a11y::Snapshot);probe.trace.host=&desktop;
    platform::desktop::WindowServices services={.query=&host_geometry,.title=&host_title};
    host::init_driver(&desktop,app,fake::ops(&probe.trace),services)!!;
    ui::windows::AnyWindowHandle handle=desktop.open(&root_view,"AT first",240,150)!!;probe.trace.current=handle;
    check(@fault_is(desktop.enable_semantics(handle,"AT first"),a11y::PROVIDER_UNAVAILABLE) && !ui::windows::access(handle)!!.tree.state.semantics,"Missing optional backend capability rejects before adding semantic owners");
    desktop.state.services.a11y_install=&host_install;desktop.state.services.a11y_status=&host_query;desktop.state.services.a11y_publish=&host_publish;desktop.state.services.a11y_clear=&host_clear;desktop.state.services.a11y_drain=&host_drain;
    a11y::ProviderStatus installed=desktop.enable_semantics(handle,"AT first")!!;
    check(installed.installed && !installed.active && !installed.published_tree,"Host opt-in installs native placeholder authority without an initial Snapshot");
    (void)desktop.draw()!!;check(!probe.publications && handle.semantic_status()!!.revision==0,"Inactive retained rendering does not allocate/publish an initial semantic tree");
    probe.status.active=true;probe.status.demand_serial=1;probe.trace.terminals[0].dirty=true;
    host::RoutedBatch* output=mem::new(host::RoutedBatch);
    check(desktop.next(output,false)!!==host::Step.INPUT && !output.input.count && probe.publications==1 && probe.status.published_tree,"Zero-ordinary-event activation wake samples one new serial, renders full controls and publishes their copied semantics");
    a11y::Node node;probe.snapshot.copy_node(named(probe.snapshot,"host-button"),&node)!!;
    check(node.geometry.scale==1.5 && node.geometry.logical.width==80 && node.geometry.device.width==120,"Host density snapshot drives semantic geometry exactly once");
    ulong revision=probe.snapshot.revision;(void)desktop.draw()!!;(void)desktop.draw()!!;
    check(probe.publications==1 && handle.semantic_status()!!.revision==revision && !app.needs_work()!!,"Repeated demand serial does not request repeated activation/full trees or spin the frame loop");
    uint titles=probe.titles;
    ui::windows::access(handle)!!.tree.@frame({0,0,160,100},root();el::Frame frame){
        check(@fault_is(desktop.set_window_title(handle,"Too early"),el::FRAME_BUSY) && probe.titles==titles,"Active visual transaction rejects title admission before changing native or semantic state");
    }!!;
    probe.fail_title=true;check(@fault_is(desktop.set_window_title(handle,"Failed"),a11y::PROVIDER_FAILED),"Native title failure is returned through the checked boundary");probe.fail_title=false;
    handle.copy_accessibility_snapshot(probe.snapshot)!!;check(probe.snapshot.string(a11y::ROOT,a11y::StringProperty.LABEL)!!=="AT first","Failed native title retains prior semantic title");
    desktop.set_window_title(handle,"Updated title")!!;probe.fail_publish=true;
    check(@fault_is(desktop.draw(),a11y::PROVIDER_FAILED),"Provider failure leaves the newly committed semantic title pending publication");
    handle.copy_accessibility_snapshot(probe.snapshot)!!;check(probe.snapshot.string(a11y::ROOT,a11y::StringProperty.LABEL)!!=="Updated title","Successful native title update copies root label into the next full visual/semantic commit");
    probe.fail_publish=false;(void)desktop.draw()!!;
    check(probe.snapshot.string(a11y::ROOT,a11y::StringProperty.LABEL)!!=="Updated title" && probe.status.published_revision==probe.snapshot.revision,"Pending title publication retries from complete copied snapshot");
    model.@update(app;entity::Context{HostModel} context){context.set((HostModel){30,0})!!;}!!;
    fake::Terminal* terminal=&probe.trace.terminals[0];terminal.events[0]={.kind=input::Kind.KEY_DOWN,.key=input::Key.F5,.key_ticket={1,50}};terminal.count=1;terminal.dirty=true;
    probe.fail_publish=true;uint polls=terminal.polls;output.input.count=99;
    check(@fault_is(desktop.next(output,false),a11y::PROVIDER_FAILED) && terminal.polls==polls+1 && desktop.state.pending_poll && !ui::windows::access(handle)!!.desktop.pending.present() && output.input.count==99,"Post-render accessibility failure holds captured raw input/ticket and leaves caller batch untouched");
    ulong committed=handle.semantic_status()!!.revision;probe.fail_publish=false;
    check(desktop.next(output,false)!!==host::Step.INPUT && terminal.polls==polls+1 && output.input.storage[0].key_ticket.sequence==50 && handle.semantic_status()!!.revision==committed,"Publication retry reuses the complete committed snapshot and held batch without repolling or a second render");
    desktop.key_decision(handle,{1,50},false)!!;
    probe.queued=true;a11y::ActionRequest[1] actions;check(desktop.drain_accessibility_actions(handle,actions[..])!!==1,"Native queue drain remains copied and caller driven");
    sw::Result{HostModel} result=sw::dispatch{HostModel}(ui::window::downcast{HostModel}(handle)!!,actions[0],&host_input)!!;
    check(result.action==(ui::Action)7 && model.read(app)!!.clicks==1,"Copied Host request reaches actual retained button model through ordinary input/default handling");
    (void)desktop.draw()!!;a11y::ActionRequest late=actions[0];
    late.target=probe.snapshot.stamp(named(probe.snapshot,"host-button"))!!;
    uint clears=probe.clears;
    ui::windows::access(handle)!!.tree.@frame({0,0,160,100},root();el::Frame frame){
        check(@fault_is(desktop.clear_accessibility(handle),ui::windows::WINDOW_BUSY) && probe.clears==clears,"Busy auto-semantic clear preflights before native retirement or C3 revocation");
    }!!;
    probe.fail_clear=true;check(@fault_is(desktop.clear_accessibility(handle),a11y::PROVIDER_FAILED) && handle.semantic_status()!!.requested && handle.dispatch_accessibility(late)!!.fallback==a11y::Builtin.CLICK,"Failed native clear preserves admitted C3 active handlers and prior publication");probe.fail_clear=false;
    desktop.clear_accessibility(handle)!!;
    check(@fault_is(handle.dispatch_accessibility(late),sem::STALE_SEMANTICS) && !handle.semantic_status()!!.requested,"Explicit clear immediately rejects an already-copied current request before any next poll/render");
    (void)desktop.draw()!!;
    check(!handle.semantic_status()!!.requested && !ui::windows::access(handle)!!.tree.state.semantics.host_enabled && @fault_is(handle.dispatch_accessibility(late),sem::STALE_SEMANTICS),"Explicit native clear disables auto publication and late requests reject obsolete committed semantics");
    uint publications=probe.publications;installed=desktop.enable_semantics(handle,"AT first")!!;check(installed.generation==2 && !installed.published_tree,"Explicit re-enable uses a new provider generation and empty binding");
    probe.status.active=true;probe.status.demand_serial++;(void)desktop.draw()!!;
    check(probe.publications==publications+1 && probe.status.published_tree && probe.status.published_revision>revision,"Fresh generation/demand publishes a complete new retained tree");
    handle.remove()!!;check(@fault_is(desktop.accessibility_status(handle),ui::windows::STALE_WINDOW),"Closed target cannot address a retired native provider");
    desktop.close()!!;views.close()!!;model.release()!!;models.close()!!;app.close()!!;
    check(probe.trace.opened==probe.trace.closed,"Headless Host fixture balances owned fake window lifetime");
    mem::free(output);mem::free(probe.snapshot);mem::free(probe);mem::free(app);
}
fn void run(){check(sem::SemanticRef::size<=64,"Ordinary Element carries only a bounded compact borrowed semantic view");basic();metadata_and_transactions();focus_omission_and_activation();committed_focus_repair();actual_actions_and_editing();handler_faults_and_cache();dynamic_and_dead_weak();host_demand_and_retry();io::printn("Element semantics V227 projection/actions/editor/Host checks passed; no OS accessibility client");}
fn void copy_fixture_snapshot(a11y::Snapshot* output)
{Fixture* fixture=mem::new(Fixture);fixture.init();fixture.visual.window.copy_accessibility_snapshot(output)!!;fixture.close();mem::free(fixture);}
