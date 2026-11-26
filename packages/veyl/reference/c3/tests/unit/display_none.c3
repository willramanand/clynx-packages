module display_none_checks;
import gpui @public,gpui::entity,ui,ui::elements @public,ui::style,ui::layout,ui::custom,ui::view,ui::views @public;
import ui::accessibility @public,accessibility @public,platform::windowing,platform,text,input,std::io,libc;
import input::listeners @public,input::listeners::capture;
alias el=module ui::elements;alias style=module ui::style;alias custom=module ui::custom;
alias entity=module gpui::entity;alias view=module ui::view;alias views=module ui::views;
fn void check(bool yes,String message){if(!yes){io::eprintfn("DISPLAY NONE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
struct Trace {uint requests,measures,prepaints,paints,drops;}
struct Canvas {Trace* trace;}
struct Layout {uint value;}
struct Paint {uint value;}
fn void Canvas.dispose(&self){self.trace.drops++;*self={};}
fn custom::Layout{Canvas,Layout,Paint}? request(Canvas* value,el::CustomContext context)
{value.trace.requests++;return {.intrinsic={20,20},.state={1}};}
fn ui::layout::Size? measure(Canvas* value,Layout* state,el::CustomContext context,ui::layout::Measurement input)
{value.trace.measures++;return {20,20};}
fn Paint? prepaint(Canvas* value,Layout* state,el::CustomContext context)
{value.trace.prepaints++;return {1};}
fn void? paint(Canvas* value,Layout* state,Paint* prepared,el::CustomContext context)
{value.trace.paints++;context.quad({0,0,20,20},ui::rgb(0xff0000))!;}
fn custom::Callbacks{Canvas,Layout,Paint} callbacks()=>{.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};
fn void values()
{
    el::Element original=el::box((el::Key)2,20).row(2,3).label("Own content",1,ui::rgb(0xff0000));
    el::Element hidden=original.display_none();
    check(hidden.layout_style()!!.display==ui::layout::Display.HIDDEN && hidden.text==original.text,"Display none translates to existing native hidden mode without discarding content");
    style::Refinement absent=style::refinement().with_display_none();
    check(absent.has(style::Field.DISPLAY_NONE)!! && original.refine(absent)!!.no_display,"Refinement preserves explicit none presence");
    style::Refinement shown=absent.merge(style::refinement().with_display_none(false))!!;
    check(shown.has(style::Field.DISPLAY_NONE)!! && !hidden.refine(shown)!!.no_display && !absent.unset(style::Field.DISPLAY_NONE)!!.has(style::Field.DISPLAY_NONE)!!,"Explicit false and unset remain different copied operations");
    check(!style::refinement().inherit(absent)!!.has(style::Field.DISPLAY_NONE)!!,"Display does not enter typography inheritance");
    el::Element roundtrip=original.refine(hidden.style_values()!!.refinement())!!;
    check(roundtrip.no_display && roundtrip.is_row && !roundtrip.display_none(false).no_display,"Style snapshots roundtrip none while retaining the previous container mode");
}
fn void frame_cases() @noinline
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
    tree.enable_accessibility("Display")!!;(void)tree.request_accessibility(true)!!;
    Trace trace;
    accessibility::NodeStamp prior_child;
    text::Font editor_font=platform::capabilities().shaped_text ? (text::Font){}:text::font("GPUI-C3-MetricsProbe")!!;
    for(uint turn=0;turn<3;turn++)
    {
        bool hidden=turn==1;
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0).scroll_y();el::Frame frame)
        {
            el::Node panel=frame.add(frame.root()!!,el::box((el::Key)2,50).width(el::px(60)).column(4,2).label("MIXED",1,ui::rgb(0xff0000)).bg(ui::rgb(0xff0000)).display_none(hidden).accessible_button("Panel"))!!;
            el::Node button=frame.add(panel,el::box((el::Key)3,30).width(el::px(60)).on_click((ui::Action)9).cursor(platform::windowing::CursorStyle.CROSSHAIR).accessible_button("Child").accessibility_id("child"))!!;
            Canvas canvas={&trace};el::Node custom_node=custom::adopt{Canvas,Layout,Paint}(frame,panel,el::box((el::Key)4,20),&canvas,callbacks())!!;
            frame.defer_draw(custom_node)!!;
            (void)frame.add(panel,el::box((el::Key)6,20).width(el::px(60)).text_field((ui::Action)12,"A",12,{},ui::rgb(0xff0000)).font(editor_font))!!;
            el::Node following=frame.add(frame.root()!!,el::box((el::Key)5,10).width(el::px(60)).bg(ui::rgb(0x00ff00)).on_click((ui::Action)10).accessible_button("Shown"))!!;
            frame.layout()!!;
            check(frame.bounds(following)!!.y==(hidden?0:50),"None removes mixed own-content/child-flow allocation from sibling placement");
            if(hidden)check(!frame.bounds(panel)!!.width && !frame.bounds(panel)!!.height && !frame.bounds(button)!!.width,"None zeroes its own and descendant layout geometry");
            frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
        }!!;
        check(tree.hit(6,6)!!.action==(ui::Action)(hidden?10:9),"Hidden subtree contributes no activation hit while the following control moves into its place");
        if(!turn)
        {
            tree.focus(tree.find({(el::Key)1,(el::Key)2,(el::Key)6})!!)!!;
            check(tree.text_input()!!.target.slot && tree.state.field_count==1,"Shown editor owns an active focused text target before the none transition");
            accessibility::Snapshot* snapshot=mem::new(accessibility::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;
            foreach(node:snapshot.data.nodes[:snapshot.data.count])if(snapshot.has_string(node.id,accessibility::StringProperty.AUTHOR_ID)!! && snapshot.string(node.id,accessibility::StringProperty.AUTHOR_ID)!!=="child")prior_child=snapshot.stamp(node.id)!!;
            mem::free(snapshot);check(prior_child.tree!=0,"Shown child supplies a real accessibility action stamp");
        }
        if(hidden)
        {
            check(trace.prepaints==1 && trace.paints==1 && trace.drops==2,"Deferred custom descendants skip prepaint/paint while owned payloads still dispose exactly once");
            foreach(quad:tree.quads()!!)check(!(quad.r==1 && quad.g==0 && quad.b==0),"No hidden subtree pixels enter the committed scene");
            check(tree.cursor_at(2,2)!!==platform::windowing::CursorStyle.POINTING_HAND,"Hidden explicit cursor is not registered");
            check(tree.state.focus_count==1 && tree.state.action_count==0,"Hidden descendants contribute no focus or action routes");
            check(!tree.focused()!!.slot && !tree.text_input()!!.target.slot && !tree.state.field_count && !tree.key(input::Key.ENTER,true)!! && !tree.key(input::Key.ENTER,false)!!,"Committing none clears old focused key and editor text authority");
            check(@fault_is(tree.dispatch_accessibility({.target=prior_child,.action=accessibility::Action.CLICK}),accessibility::STALE_NODE),"Old hidden-child accessibility action authority rejects after publication");
            accessibility::Snapshot* snapshot=mem::new(accessibility::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;
            check(snapshot.count()!!==2,"Hidden subtree is absent from accessibility publication");mem::free(snapshot);
        }
    }
    check(trace.prepaints==2 && trace.paints==2 && trace.drops==3,"Showing the same keyed subtree restores custom callbacks and maintains cleanup");
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0).display_none();el::Frame frame)
    {(void)frame.add(frame.root()!!,el::box((el::Key)2,20).bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!!;frame.finish()!!;}!!;
    check(!tree.quads()!!.len && !tree.hit(2,2)!!.id.slot && tree.state.focus_count==0,"A root with no display suppresses its full viewport subtree");
    tree.close()!!;app.close()!!;
}
struct Model {uint value;}
struct ListenerPayload {uint* drops;}
fn void ListenerPayload.dispose(&self){(*self.drops)++;*self={};}
fn void? listen(input::listeners::capture::View{Model,ListenerPayload} capture,entity::Context{Model} context,input::listeners::Control control,input::listeners::Event event)
{Model value=context.read()!;value.value++;context.set(value)!;}
fn void listener_cases() @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({})!!;
    input::listeners::Registry registry;registry.init(&app)!!;el::Tree tree;tree.init(&app)!!;uint drops;
    ListenerPayload payload={&drops};input::listeners::Listener listener=input::listeners::capture::adopt{Model,ListenerPayload}(&registry,input::listeners::mouse_down(),model.downgrade()!!,&payload,&listen)!!;
    for(uint turn=0;turn<3;turn++)
    {
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            el::Node panel=frame.add(frame.root()!!,el::box((el::Key)2,30).column(0,0).display_none(turn==1))!!;
            (void)frame.add(panel,el::box((el::Key)3,20).width(el::px(40)).listen(listener)!!)!!;frame.finish()!!;
        }!!;
        (void)tree.dispatch_event({.kind=input::Kind.PRESS,.button=input::MouseButton.LEFT,.x=5,.y=5})!!;
        check(model.read(&app)!!.value==(turn==0?1:turn==1?1:2),"Typed listener registration is suppressed and restored with its ancestor display");
    }
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0).display_none();el::Frame frame){frame.layout()!!;}!!;
    (void)tree.dispatch_event({.kind=input::Kind.PRESS,.button=input::MouseButton.LEFT,.x=5,.y=5})!!;
    check(model.read(&app)!!.value==3,"Aborted none frame preserves previously committed listener routing");
    listener.dispose();check(drops==0,"Hidden/current description banks retain explicit capture ownership until retirement");
    tree.close()!!;check(drops==1,"Owned listener capture releases once after Tree teardown");registry.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
fn void virtual_cases() @noinline
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;el::ScrollRegistry scrolls;scrolls.init(&app)!!;el::ScrollHandle handle=scrolls.create()!!;
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {(void)frame.uniform_list(frame.root()!!,el::box((el::Key)2,40).display_none(),{100,20,0,false},handle)!!;frame.finish()!!;}!!;
    check(!tree.quads()!!.len && !tree.state.focus_count,"An excluded virtual list needs no row materialization to commit an empty viewport");
    tree.close()!!;handle.release()!!;scrolls.close()!!;app.close()!!;
}
uint renders;
fn void? render(entity::Context{Model} model,el::ComposeContext context)
{renders++;(void)context.add(el::box((el::Key)3,20).width(el::px(40)).bg(ui::rgb(0xff0000)).on_click((ui::Action)8))!;}
fn void cache_cases() @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render)!!;views::Registry erased;erased.init(&app)!!;views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;views::CachedView cached=cache.cache_clone(erased_view)!!;el::Tree tree;tree.init(&app)!!;renders=0;
    for(uint turn=0;turn<5;turn++)
    {
        bool hidden=turn==2;
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {(void)cached.mount(frame,frame.root()!!,el::box((el::Key)2,30).width(el::px(50)).column(0,0).display_none(hidden))!!;frame.finish()!!;}!!;
        check((tree.quads()!!.len==0)==hidden && (tree.hit(2,2)!!.action==(ui::Action)8)==!hidden,"Cached pixels/input disappear on none and return after showing");
    }
    check(cached.info()!!.hits>=2,"Shown cache frames still reuse retained snapshots across none transitions");
    tree.close()!!;cached.release()!!;cache.close()!!;erased_view.release()!!;erased.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
fn void run() @noinline
{values();frame_cases();listener_cases();virtual_cases();cache_cases();io::printn("Display none passed: copied styles, native mixed-content/root geometry, subtree paint/input/focus/a11y suppression, deferred custom cleanup, typed listener rollback, virtual lists and cache transitions");}
