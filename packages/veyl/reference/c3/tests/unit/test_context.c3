module test_context_checks;
import testing @public,testing::view,gpui @public,gpui::entity @public,gpui::frame,gpui::background @public,gpui::tasks;
import gpui::event_subscription,gpui::emission,gpui::event_values,ui,ui::elements @public,ui::view,ui::views,ui::window;
import image,ui::text_input,text,text::editing,input,ownership,platform,gpu,std::io,libc;
alias testview=module testing::view;
alias entity=module gpui::entity;
alias el=module ui::elements;
alias view=module ui::view;
alias edit=module text::editing;
excuse { RENDER_FAILURE,INPUT_FAILURE,FRAME_FAILURE }
struct Editor {edit::Buffer buffer;ui::text_input::Controller controller;}
struct Model {testing::Context* test;Editor* editor;text::Font font;uint count,events;bool fail_render,fail_input,redraw;}
struct Message {uint amount;}
struct FrameData {testing::Context* test;uint* calls;bool fail;}
fn void check(bool value,String message){if(!value){io::eprintfn("TEST CONTEXT FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
// Borrowed test source; only image_metrics owns/releases its explicit lease.
image::Owner inspection_image;
fn void? render(entity::Context{Model} context,el::ComposeContext builder)
{
    Model model=context.read()!;
    (void)builder.add(el::box((el::Key)10,24).width(el::px(80)).bg(ui::rgb(model.count ? 0xff0000:0x0000ff)).on_click((ui::Action)7))!;
    Editor* editor=model.editor;
    (void)builder.add(el::box((el::Key)20,28).width(el::px(150)).text_field((ui::Action)8,editor.buffer.value()!,16,editor.buffer.selection()!,ui::rgb(0xffffff)).bg(ui::rgb(0x101010)).font(model.font))!;
    if(inspection_image.registry){
        (void)builder.add(el::box((el::Key)30,24).picture(inspection_image))!;
        (void)builder.add(el::box((el::Key)40,24).picture(inspection_image))!;
    }
    if(model.redraw)context.notify()!;
    if(model.fail_render)return RENDER_FAILURE~;
}
fn void? input_handler(entity::Context{Model} context,el::Tree* tree,input::Event event,ui::Action action)
{
    Model model=context.read()!;
    check(@fault_is(model.test.run_until_parked(),testing::CONTEXT_BUSY),"Input callback cannot recursively step its owning Context");
    if(action==(ui::Action)7)model.count++;
    el::ElementId target=tree.find({(el::Key)1,(el::Key)2,(el::Key)20})!;
    edit::Change change=model.editor.controller.dispatch(tree,target,&model.editor.buffer,event)!;
    if(action || change.changed())context.set(model)!;
    if(model.fail_input)return INPUT_FAILURE~;
}
fn void? receive(entity::WeakEntity{Model} source,event_values::View{Message} event,entity::Context{Model} context)
{Model model=context.read()!;model.events+=event.read()!.amount;context.set(model)!;}
fn void? frame_ready(frame::View{FrameData} capture,gpui::App* app,gpui::FrameTick tick)
{
    FrameData data=capture.read()!;(*data.calls)++;
    check(tick.now_ms==data.test.status()!.now_ms && @fault_is(data.test.present(),testing::CONTEXT_BUSY),"Frame callback sees virtual clock and rejects nested presentation");
    if(data.fail)return FRAME_FAILURE~;
}
fn void? compute(background::Context{uint,uint} context){context.complete(context.read()!*2)!;}
struct Fixture {testing::Context test;entity::Store{Model} models;entity::Entity{Model} model;view::View{Model} root;testing::Visual visual;Editor* editor;}
fn void Fixture.init(&self)
{
    self.test.init(100)!!;self.editor=mem::new(Editor);self.editor.buffer=edit::buffer("A")!!;
    self.test.@app(;gpui::App* app){self.models.init(app)!!;self.model=self.models.new({.test=&self.test,.editor=self.editor,.font=platform::capabilities().shaped_text ? (text::Font){}:text::font("GPUI-C3-MetricsProbe")!!})!!;self.root=view::clone_entity{Model}(app,self.model,&render)!!;}!!;
    self.visual=testview::open_clone{Model}(&self.test,self.root,{0,0,200,100})!!;
    (void)self.test.run_until_parked()!!;
}
fn void Fixture.close(&self)
{
    self.test.clear_windows()!!;self.root.release()!!;self.model.release()!!;self.models.close()!!;self.test.close()!!;mem::free(self.editor);
}
fn void clocks_and_owners() @noinline
{
    testing::Context[8] contexts;
    foreach(i,&context:contexts)context.init((ulong)i*100)!!;
    testing::Context extra;check(@fault_is(extra.init(),testing::CLOCK_CAPACITY),"Eight clock slots are bounded without silently sharing a current clock");
    (void)contexts[2].advance_to(999)!!;
    contexts[0].@app(;gpui::App* app){check(app.now()!!==0,"Unrelated context retains its independent clock");}!!;
    contexts[2].@app(;gpui::App* app){check(app.now()!!==999,"Each fixed no-userdata thunk reads only its reserved slot");}!!;
    check(@fault_is(contexts[2].advance_to(998),testing::INVALID_TIME) && contexts[2].status()!!.now_ms==999,"Backward time rejects atomically");
    (void)contexts[2].advance_to(ulong::max)!!;check(@fault_is(contexts[2].advance_ms(1),testing::TIME_OVERFLOW),"Time overflow rejects before mutating the clock");
    testing::Context moved=contexts[0];check(@fault_is(moved.status(),testing::CONTEXT_MOVED),"Copied exclusive Context fails its address anchor");
    uint thread=contexts[0].thread;contexts[0].thread++;check(@fault_is(contexts[0].run_until_parked(),gpui::WRONG_THREAD),"Owning-thread checks remain ordinary optimized guards");contexts[0].thread=thread;
    foreach(&context:contexts)context.close()!!;extra.init(5)!!;
    gpui::Clock saved_clock;
    extra.@app(;gpui::App* app){saved_clock=app.clock;app.clock=&platform::ticks;}!!;
    check(@fault_is(extra.advance_ms(1),testing::CLOCK_REPLACED) && extra.status()!!.now_ms==5,"External App clock replacement is rejected before virtual time advances");
    extra.@app(;gpui::App* app){app.clock=saved_clock;(void)app.frame_scheduler()!!;app.effect_count=1;}!!;
    check(@fault_is(extra.close(),gpui::INVALID_EFFECT) && extra.status()!!.now_ms==5,"Invalid App close input is rejected before either harness registry or clock is retired");
    extra.@app(;gpui::App* app){check(app.frames!=null,"Rejected close preserves allocated frame state");app.effect_count=0;}!!;
    extra.close()!!;extra.dispose();
}
fn void real_ui() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();
    el::ElementId button=f.visual.find({(el::Key)1,(el::Key)2,(el::Key)10})!!;
    el::ElementId editor=f.visual.find({(el::Key)1,(el::Key)2,(el::Key)20})!!;
    f.visual.expect_bounds(button,{0,0,80,24})!!;
    check(f.visual.hit(5,5)!!.id.equals(button) && f.visual.scene_info()!!.quads>1,"Real retained layout, hit geometry and CPU scene are inspectable");
    ui::Action action=testview::click{Model}(f.visual,5,5,&input_handler)!!;f.test.expect_action(action,(ui::Action)7)!!;
    check(f.visual.activations(button)!!==1,"Primary click goes through real tree arming/release and updates the counter model");
    (void)testview::click{Model}(f.visual,1,35,&input_handler)!!;f.visual.expect_focus(editor)!!;
    if(platform::capabilities().shaped_text){testview::type_text{Model}(f.visual,"é😀",&input_handler)!!;f.visual.expect_text(editor,"é😀A")!!;}
    else{(void)testview::simulate{Model}(f.visual,{.kind=input::Kind.KEY_DOWN,.key=input::Key.A,.modifiers=input::CONTROL},&input_handler)!!;testview::type_text{Model}(f.visual,"B",&input_handler)!!;f.visual.expect_text(editor,"B")!!;}
    ui::Rect caret=f.visual.caret(editor)!!;check(caret.width>0 && caret.height>0,"Real editor/controller commits selection and visible caret geometry");
    check(@fault_is(f.visual.expect_text(editor,"wrong"),testing::ASSERTION_FAILED) && f.test.failure()!!.kind==testing::AssertionKind.TEXT && f.test.failure()!!.actual_length>0,"Assertion faults carry copied actual/expected text and allow recovery");
    char[2] invalid={0xc0,0x80};ulong before=f.test.status()!!.events;
    check(@fault_is(testview::type_text{Model}(f.visual,(String)invalid[..],&input_handler),input::INVALID_EVENT) && f.test.status()!!.events==before,"Malformed UTF8 rejects before injecting any prefix events");
    gpu::Quad[1] short_output;short_output[0].x=123;
    check(@fault_is(f.visual.copy_quads(short_output[..]),gpui::CAPACITY) && short_output[0].x==123,"Scene-copy capacity failure leaves caller output unchanged");
    check(@fault_is(f.test.close(),ownership::OWNERS_REMAIN) && f.test.status()!!.windows==1,"Close ownership preflight preserves live window/clock/context");
    f.close();mem::free(f);
}
fn void update_flags(Fixture* f,bool render_fail=false,bool input_fail=false,bool redraw=false)
{
    f.test.@app(;gpui::App* app){f.model.@update(app;entity::Context{Model} model){Model value=model.read()!!;value.fail_render=render_fail;value.fail_input=input_fail;value.redraw=redraw;model.set(value)!!;}!!;}!!;
}
fn void steps_and_frames() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();
    el::ElementId button=f.visual.find({(el::Key)1,(el::Key)2,(el::Key)10})!!;
    testing::Geometry committed=f.visual.geometry(button)!!;testing::SceneInfo scene=f.visual.scene_info()!!;
    update_flags(f,true);
    check(@fault_is(f.test.run_until_parked(),RENDER_FAILURE) && !f.test.status()!!.busy && f.test.status()!!.last_error==RENDER_FAILURE,"Failed render returns its fault and releases test/window/frame scopes");
    check(f.visual.geometry(button)!!.bounds.width==committed.bounds.width && f.visual.scene_info()!!.epoch==scene.epoch,"Failed render preserves Context-owned committed geometry and prior actual scene");
    update_flags(f);(void)f.test.run_until_parked()!!;
    ui::windows::AnyWindowHandle handle=f.visual.handle()!!;handle.refresh()!!;check(handle.render()!!,"External retained render succeeds outside the harness");
    check(@fault_is(f.visual.geometry(button),testing::STALE_INSPECTION),"Uncaptured external publication cannot expose working-frame geometry as committed inspection");
    handle.refresh()!!;(void)f.test.run_until_parked()!!;f.visual.expect_bounds(button,{0,0,80,24})!!;
    update_flags(f,false,false,true);
    check(@fault_is(f.test.run_until_parked(3),testing::STEP_LIMIT) && !f.test.status()!!.busy,"Self-invalidating real view hits explicit pass bound and remains recoverable");
    update_flags(f);(void)f.test.run_until_parked()!!;
    update_flags(f,false,true);
    check(@fault_is(testview::simulate{Model}(f.visual,{.kind=input::Kind.KEY_DOWN,.key=input::Key.TAB},&input_handler),INPUT_FAILURE) && !f.test.status()!!.busy,"Input handler failure unwinds typed model/window scopes without pretending rollback");
    update_flags(f);(void)f.test.run_until_parked()!!;
    uint calls=0;gpui::FrameHandle frame;
    f.test.@app(;gpui::App* app){frame=frame::schedule{FrameData}(app.frame_scheduler()!!,{&f.test,&calls,false},&frame_ready,10)!!;}!!;
    (void)f.test.advance_ms(9)!!;check(!calls,"Virtual time before frame deadline does not run callbacks");
    (void)f.test.advance_ms(1)!!;check(!calls && frame.status()!!.phase==gpui::FramePhase.READY,"Due foreground frame timer prepares a callback without inventing presentation");
    check(f.test.present()!!.frame_callbacks==1 && calls==1 && f.test.present()!!.frame_callbacks==0,"Explicit CPU presentation delivers each ready frame callback once after render");frame.dispose();
    f.test.@app(;gpui::App* app){frame=frame::schedule{FrameData}(app.frame_scheduler()!!,{&f.test,&calls,true},&frame_ready,0)!!;}!!;
    check(@fault_is(f.test.present(),FRAME_FAILURE) && !f.test.status()!!.busy && frame.status()!!.phase==gpui::FramePhase.FAILED,"Frame callback fault leaves exact failed request status and recovers harness admission");frame.dispose();
    f.close();mem::free(f);
}
fn void event_background_cleanup() @noinline
{
    Fixture* f=mem::new(Fixture);f.init();gpui::Subscription subscription;tasks::Task{uint} task;
    f.test.@app(;gpui::App* app){
        subscription=event_subscription::subscribe{Model,Message,Model}(app,f.model,f.model,&receive)!!;
        f.model.@update(app;entity::Context{Model} model){emission::emit{Model,Message}(model,{3})!!;}!!;
        task=background::spawn{uint,uint}(app,21,&compute)!!;
    }!!;
    (void)f.test.run_until_parked()!!;
    f.test.@app(;gpui::App* app){check(f.model.read(app)!!.events==3,"Real typed emitted event drains through App.flush into retained root model");}!!;
    for(uint i=0;i<8 && !task.is_finished()!!;i++)(void)f.test.wait_background(1000)!!;
    check(task.is_finished()!! && task.read_result()!!==42,"Explicit bounded real-background wait hands copied result back to owning thread");
    uint result=task.take_result()!!;
    f.test.@app(;gpui::App* app){f.model.@update(app;entity::Context{Model} model){Model value=model.read()!!;value.count=result;model.set(value)!!;}!!;}!!;
    (void)f.test.run_until_parked()!!;check(f.visual.scene_info()!!.quads>0,"Background result participates in actual retained presentation");subscription.cancel()!!;
    ui::views::AnyView retained=f.visual.handle()!!.root_clone()!!;ui::views::AnyWeakView weak=retained.downgrade()!!;retained.release()!!;
    f.test.clear_windows()!!;f.root.release()!!;f.model.release()!!;f.models.close()!!;
    check(@fault_is(f.test.close(),ownership::OWNERS_REMAIN) && f.test.status()!!.now_ms==100,"Owned weak view metadata prevents partial registry/context teardown");weak.release()!!;
    check(@fault_is(f.test.close(),ownership::OWNERS_REMAIN) && !f.test.status()!!.busy,"App preflight detects external task owner before either owned registry closes");task.release()!!;
    f.test.close()!!;check(@fault_is(f.visual.info(),testing::CONTEXT_CLOSED),"Non-retaining Visual rejects after explicit Context close");mem::free(f.editor);mem::free(f);
}
fn void image_metrics()
{
    Fixture* f=mem::new(Fixture);defer mem::free(f);f.init();
    usz baseline=f.visual.scene_info()!!.image_bytes;
    check(baseline==(usz)image::WIDTH*image::HEIGHT*4,"Default inspection image-byte metric preserves compact shared page zero");
    image::Registry images;images.init()!!;
    char[] pixels=mem::new_array(char,640*600*4);defer mem::free(pixels);
    image::Owner source=image::rgba(&images,640,600,pixels)!!;inspection_image=source;
    f.visual.handle()!!.refresh()!!;(void)f.test.run_until_parked()!!;
    check(f.visual.scene_info()!!.image_bytes==baseline+640*600*4,"Scene inspection counts one owned large page once when two elements share its image identity");
    inspection_image={};f.visual.handle()!!.refresh()!!;(void)f.test.run_until_parked()!!;
    check(f.visual.scene_info()!!.image_bytes==baseline,"Following shared-only scene removes retired extra page bytes from inspection");
    source.release()!!;images.close()!!;f.close();
}
fn void run(){clocks_and_owners();real_ui();steps_and_frames();event_background_cleanup();image_metrics();io::printn("Portable test Context checks passed: independent virtual clocks, real counter/editor/events/background/frame scheduling, committed inspection, failed-step recovery and ownership; no native window");}
