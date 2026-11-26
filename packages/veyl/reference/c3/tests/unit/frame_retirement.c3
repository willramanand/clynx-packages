module frame_retirement_checks;
import gpui @public,gpui::entity @public,input,input::listeners @public,input::listeners::capture;
import ui,ui::elements @public,text @public,platform,ui::accessibility @public,std::io,libc;
import ui::list @public,ui::list::callbacks @public,ui::list::callbacks::capture;
alias el=module ui::elements;alias entity=module gpui::entity;
alias ls=module input::listeners;alias lc=module input::listeners::capture;
alias li=module ui::list;alias cb=module ui::list::callbacks;alias cap=module ui::list::callbacks::capture;
struct Model {uint unused;}
struct Fixture
{
    gpui::App app;text::TextSystem system;el::Tree tree;
    entity::Store{Model} models;entity::Entity{Model} model;ls::Registry listeners;
    text::Font font;ui::Scene* expected_scene;ulong expected_epoch,expected_text_frame;
    uint drops;
}
struct Payload {Fixture* fixture;}
fn void check(bool condition,String message)
{if(!condition){io::eprintfn("FRAME RETIREMENT FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch error=#expression)return error==expected;return false;}
fn void? try_frame(el::Tree* tree)
{tree.@frame({0,0,160,100},el::box((el::Key)1,100);el::Frame frame){frame.finish()!;}!;}
fn void Payload.dispose(&self)
{
    Fixture* f=self.fixture;if(!f)return;self.fixture=null;f.drops++;
    check(!f.tree.state.active && f.tree.state.committed_epoch==f.expected_epoch && f.tree.state.scene==f.expected_scene,"V273 final listener disposal observes the newly committed scene and element epoch");
    check(f.tree.accessibility_status()!!.epoch==f.expected_epoch,"V273 final listener disposal observes the newly published semantic epoch");
    check(f.tree.state.window_text.cache.frame==f.expected_text_frame && !f.tree.state.window_text.cache.transaction,"V273 text rotation completes before final listener disposal");
    check(f.tree.quads()!!.len>0 && f.tree.text_pixels()!!.len>0,"V273 committed glyph output remains readable during retirement");
    check(@fault_is(try_frame(&f.tree),el::FRAME_BUSY) && @fault_is(f.tree.close(),el::FRAME_BUSY),"V273 retirement retains the listener busy scope against rebuild/close");
    f.system.clear()!!;
}
fn Payload? Payload.clone(self)=> (Payload){};
fn void? callback(lc::View{Model,Payload} capture,entity::Context{Model} context,ls::Control control,ls::Event event){}
fn void Fixture.init(&self)
{
    self.app.init()!!;self.system.init()!!;self.app.bind_text_system(&self.system)!!;
    self.tree.init(&self.app)!!;self.tree.enable_accessibility("Retirement")!!;(void)self.tree.request_accessibility(true)!!;
    self.models.init(&self.app)!!;self.model=self.models.new({})!!;self.listeners.init(&self.app)!!;
    self.font=text::font(platform::capabilities().shaped_text?"Segoe UI":"GPUI-C3-MetricsProbe")!!;
}
fn void Fixture.close(&self)
{
    self.tree.close()!!;self.listeners.close()!!;self.model.release()!!;self.models.close()!!;
    self.app.unbind_text_system()!!;self.app.close()!!;self.system.close()!!;
}
fn void? draw(Fixture* f,ls::Listener listener={},bool invalidate=false)
{
    el::Element root=el::box((el::Key)1,100).column(0,0);
    if(listener.registry)root=root.listen(listener)!;
    f.tree.@frame({0,0,160,100},root;el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,24).width(el::px(130)).shaped_label("m",20,ui::rgb(0xffffff)).font(f.font).accessible_button("New"))!;
        frame.layout()!;frame.prepaint()!;frame.paint()!;
        f.expected_scene=f.tree.state.staging;f.expected_epoch=frame.epoch;
        f.expected_text_frame=f.tree.state.window_text.cache.frame+1;
        if(invalidate)f.system.clear()!;
        frame.commit()!;
    }!;
}
fn bool same_line(text::WeakTextLine a,text::WeakTextLine b)
{return a.system==b.system && a.token.registry_identity==b.token.registry_identity && a.token.slot==b.token.slot && a.token.generation==b.token.generation;}
struct VariablePayload {el::Tree* tree;ui::Scene** scene;ulong* epoch;uint* drops;}
fn void VariablePayload.dispose(&self)
{
    if(!self.tree)return;(*self.drops)++;
    check(!self.tree.state.active && self.tree.state.scene==*self.scene && self.tree.state.committed_epoch==*self.epoch,"V273 final variable-list capture disposal observes committed output");
    check(!self.tree.state.listeners && !self.tree.state.semantics,"Variable capture regression has no listener or semantic bank guard");
    check(@fault_is(try_frame(self.tree),el::FRAME_BUSY) && @fault_is(self.tree.close(),el::FRAME_BUSY),"Variable capture retirement reserves its own busy scope against rebuild/close");
    *self={};
}
fn void? scroll_callback(cap::View{Model,VariablePayload} capture,entity::Context{Model} context,cb::ScrollEvent event){}
fn void variable_retirement(Fixture* f)
{
    el::Tree tree;tree.init(&f.app)!!;
    li::Registry lists;lists.init(&f.app)!!;li::State state=lists.create(1)!!;state.reset_with_uniform_height(1,20)!!;
    el::ScrollRegistry scrolls;scrolls.init(&f.app)!!;el::ScrollHandle handle=scrolls.create()!!;
    cb::Registry handlers;handlers.init(&f.app)!!;uint drops=0;ui::Scene* scene;ulong epoch;
    VariablePayload payload={&tree,&scene,&epoch,&drops};
    cb::ScrollHandler handler=cap::adopt_scroll{Model,VariablePayload}(&handlers,f.model.downgrade()!!,&payload,&scroll_callback)!!;
    state.set_scroll_handler(&handler)!!;
    tree.@frame({0,0,160,100},el::box((el::Key)1,100).column(0,0);el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!!,el::box((el::Key)2,40),state,handle)!!;
        state.release()!!;frame.layout()!!;
        frame.@variable_rows(list;uint index,el::Node row)
        {(void)frame.add(row,el::box((el::Key)3,20).bg(ui::rgb(0x123456)))!!;}!!;
        frame.prepaint()!!;frame.paint()!!;scene=tree.state.staging;epoch=frame.epoch;frame.commit()!!;
    }!!;
    check(drops==1,"Frame capture releases the variable model's final handler owner exactly once");
    tree.close()!!;handle.release()!!;scrolls.close()!!;lists.close()!!;handlers.close()!!;
}
fn void run()
{
    Fixture* f=mem::new(Fixture);f.init();Payload payload={f};
    ls::Listener listener=lc::adopt{Model,Payload}(&f.listeners,ls::mouse_down(),f.model.downgrade()!!,&payload,&callback)!!;
    draw(f,listener)!!;listener.dispose();check(!f.drops,"Committed bank retains the adopted payload");
    text::WindowTextSystem* service=&f.tree.state.window_text;
    text::WeakTextLine original=service.cache.state.previous.uses[0];
    ulong epoch=f.system.epoch;draw(f)!!;
    check(f.drops==1 && f.system.epoch>epoch,"Replacing the final listener owner runs its font invalidation exactly once");
    check(same_line(original,service.cache.state.previous.uses[0]),"Publication used the admitted cached line before retirement invalidation");
    draw(f)!!;
    check(service.cache.font_epoch==f.system.epoch && !same_line(original,service.cache.state.previous.uses[0]),"Next frame refreshes the text cache after retirement invalidation");
    ui::Scene* scene=f.tree.state.scene;ulong committed=f.tree.state.committed_epoch;
    text::LineCacheState* cache=service.cache.state;ulong frame=service.cache.frame;
    check(@fault_is(draw(f,{},true),text::STALE_LAYOUT_INDEX),"Font change before commit still rejects admission");
    check(f.tree.state.scene==scene && f.tree.state.committed_epoch==committed && service.cache.state==cache && service.cache.frame==frame && !service.cache.transaction,"Rejected admission rolls back text and preserves the committed scene");
    draw(f)!!;variable_retirement(f);f.close();mem::free(f);
    io::printn("Frame retirement passed: final listener font invalidation follows visual/semantic publication; precommit invalidation rolls back");
}
