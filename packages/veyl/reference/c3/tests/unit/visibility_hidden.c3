module visibility_hidden_checks;
import gpui @public,gpui::entity,ui,ui::elements @public,ui::style,ui::layout,ui::custom,ui::view,ui::views @public;
import ui::accessibility @public,ui::accessibility::capture,accessibility @public,platform::windowing,platform,text,input,std::io,libc;
import input::listeners @public,input::listeners::capture;
alias el=module ui::elements;alias style=module ui::style;alias custom=module ui::custom;
alias entity=module gpui::entity;alias view=module ui::view;alias views=module ui::views;
alias sem=module ui::accessibility;alias a11y=module accessibility;
fn void check(bool yes,String message){if(!yes){io::eprintfn("VISIBILITY HIDDEN FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
struct Trace {uint requests,measures,prepaints,paints,drops;}
struct Canvas {Trace* trace;}
struct Unit {bool ready;}
fn void Canvas.dispose(&self){self.trace.drops++;*self={};}
fn custom::Layout{Canvas,Unit,Unit}? request(Canvas* value,el::CustomContext context)
{value.trace.requests++;return {.intrinsic={20,20},.state={true}};}
fn ui::layout::Size? measure(Canvas* value,Unit* state,el::CustomContext context,ui::layout::Measurement input)
{value.trace.measures++;return {20,20};}
fn Unit? prepaint(Canvas* value,Unit* state,el::CustomContext context)
{value.trace.prepaints++;return {true};}
fn void? paint(Canvas* value,Unit* state,Unit* prepared,el::CustomContext context)
{value.trace.paints++;context.quad({0,0,20,20},ui::rgb(0xff0000))!;}
fn custom::Callbacks{Canvas,Unit,Unit} callbacks()=>{.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};
fn void values()
{
    el::Element original=el::box((el::Key)2,20).row(2,3);
    el::Element hidden=original.hidden();
    check(hidden.paint_visibility==el::Visibility.HIDDEN && !hidden.no_display && hidden.layout_style()!!.display==original.layout_style()!!.display,"Hidden leaves the native layout display unchanged");
    style::Refinement patch=style::refinement().with_visibility(el::Visibility.HIDDEN);
    check(patch.has(style::Field.VISIBILITY)!! && original.refine(patch)!!.paint_visibility==el::Visibility.HIDDEN,"Copied explicit hidden refinement");
    style::Refinement shown=patch.merge(style::refinement().with_visibility(el::Visibility.VISIBLE))!!;
    check(hidden.refine(shown)!!.paint_visibility==el::Visibility.VISIBLE && !patch.unset(style::Field.VISIBILITY)!!.has(style::Field.VISIBILITY)!!,"Explicit visible overrides hidden and differs from unset");
    check(!style::refinement().inherit(patch)!!.has(style::Field.VISIBILITY)!!,"Visibility is not typography inheritance");
    check(original.refine(hidden.style_values()!!.refinement())!!.paint_visibility==el::Visibility.HIDDEN && hidden.visible().paint_visibility==el::Visibility.VISIBLE && hidden.hidden(false).paint_visibility==el::Visibility.VISIBLE,"Snapshots and convenience clearing preserve visibility");
    check(@fault_is(original.refine(style::refinement().with_visibility(bitcast(2U,el::Visibility))),style::INVALID_REFINEMENT) && @fault_is(original.visibility(bitcast(2U,el::Visibility)).style_values(),el::INVALID_ELEMENT),"Unknown visibility rejected by checked admission");
}
fn a11y::NodeId named(a11y::Snapshot* snapshot,String id)
{foreach(node:snapshot.data.nodes[:snapshot.data.count])if(snapshot.has_string(node.id,a11y::StringProperty.AUTHOR_ID)!! && snapshot.string(node.id,a11y::StringProperty.AUTHOR_ID)!!==id)return node.id;return a11y::ROOT;}
fn void frame_cases() @noinline
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
    tree.enable_accessibility("Visibility")!!;(void)tree.request_accessibility(true)!!;
    Trace trace;gpui::FocusHandle focus=app.focus_handle()!!;el::ElementId editor;
    a11y::NodeStamp prior;a11y::NodeId identity;
    text::Font font=platform::capabilities().shaped_text ? (text::Font){}:text::font("GPUI-C3-MetricsProbe")!!;
    for(uint turn=0;turn<3;turn++)
    {
        bool hidden=turn==1;
        tree.@frame({0,0,100,120},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            el::Node panel=frame.add(frame.root()!!,el::box((el::Key)2,80).width(el::px(60)).column(0,0).hidden(hidden).bg(ui::rgb(0xff0000)).accessible_button("Panel"))!!;
            (void)frame.add(panel,el::box((el::Key)3,20).width(el::px(60)).on_click((ui::Action)9).on_action((ui::Action)77).cursor(platform::windowing::CursorStyle.CROSSHAIR).accessible_button("Child").accessibility_id("child"))!!;
            Canvas canvas={&trace};el::Node custom_node=custom::adopt{Canvas,Unit,Unit}(frame,panel,el::box((el::Key)4,20),&canvas,callbacks())!!;frame.defer_draw(custom_node)!!;
            (void)frame.add(panel,el::box((el::Key)6,20).width(el::px(60)).text_field((ui::Action)12,"A",12,{},ui::rgb(0xff0000)).font(font).track_focus(focus).accessible_editor("Editor").accessibility_id("editor"))!!;
            el::Node after=frame.add(frame.root()!!,el::box((el::Key)5,10).width(el::px(60)).bg(ui::rgb(0x00ff00)).on_click((ui::Action)10))!!;
            frame.layout()!!;check(frame.bounds(after)!!.y==80 && frame.bounds(panel)!!.height==80,"Hidden retains allocation and sibling position");
            frame.prepaint()!!;check(frame.bounds(custom_node)!!.width>0 && trace.prepaints==turn+1,"Hidden deferred custom prepaint retains usable geometry");frame.paint()!!;frame.commit()!!;
        }!!;
        editor=tree.find({(el::Key)1,(el::Key)2,(el::Key)6})!!;
        a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;
        a11y::NodeId child=named(snapshot,"child");check(child!=a11y::ROOT && named(snapshot,"editor")!=a11y::ROOT,"Hidden retains prepaint a11y descriptions");
        if(!turn){identity=child;prior=snapshot.stamp(child)!!;tree.focus(editor)!!;check(tree.text_input()!!.target.slot!=0,"Visible focused editor supplies text input");}
        if(hidden)
        {
            check(child==identity && @fault_is(tree.dispatch_accessibility({.target=prior,.action=a11y::Action.CLICK}),a11y::STALE_NODE),"Retained hidden a11y identity still rejects old publication stamps");
            check(tree.focused()!!.equals(editor) && focus.is_focused(&tree)!!,"Tracked programmatic focus survives hidden paint");
            check(!tree.text_input()!!.target.slot && !tree.state.field_count && !tree.key(input::Key.ENTER,true)!! && !tree.key(input::Key.ENTER,false)!!,"Hidden focused editor has no text or key default authority");
            check(tree.state.action_count==0,"Hidden skips keyboard action/context registration");
            check(!tree.hit(6,6)!!.id.slot && tree.cursor_at(2,2)!!==platform::windowing::CursorStyle.ARROW,"Hidden activation and cursor registration are absent");
            foreach(quad:tree.quads()!!)check(!(quad.r==1 && quad.g==0 && quad.b==0),"Hidden subtree contributes no red pixels including escaped deferred paint");
            check(trace.paints==1 && trace.drops==2,"Hidden runs prepaint and drops captures while skipping paint");
            tree.focus_next()!!;check(tree.focused()!!.equals(tree.find({(el::Key)1,(el::Key)5})!!),"Tab order excludes retained hidden focus handles");tree.focus(editor)!!;
        }
        mem::free(snapshot);
    }
    check(trace.prepaints==3 && trace.paints==2 && trace.drops==3 && tree.text_input()!!.target.slot,"Shown hidden shown restores paint and text authority without losing focus");
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0).hidden();el::Frame frame)
    {(void)frame.add(frame.root()!!,el::box((el::Key)2,20).visible().bg(ui::rgb(0xff0000)).on_click((ui::Action)1))!!;frame.finish()!!;}!!;
    check(!tree.quads()!!.len && !tree.hit(2,2)!!.id.slot,"Visible child cannot escape hidden ancestor paint");
    tree.close()!!;focus.release()!!;app.close()!!;
}
struct Model {uint mouse,key,semantic;}
struct Payload {uint* drops;}
fn void Payload.dispose(&self){(*self.drops)++;*self={};}
fn void? listen(input::listeners::capture::View{Model,Payload} capture,entity::Context{Model} context,input::listeners::Control control,input::listeners::Event event)
{Model value=context.read()!;if(event.kind==input::listeners::Kind.MOUSE_DOWN){value.mouse++;}else{value.key++;}context.set(value)!;}
fn void? semantic(ui::accessibility::capture::View{Model,Payload} capture,entity::Context{Model} context,sem::Control control,sem::Event event)
{Model value=context.read()!;value.semantic++;context.set(value)!;}
fn void listener_cases() @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({})!!;
    input::listeners::Registry registry;registry.init(&app)!!;sem::Registry semantics;semantics.init(&app)!!;el::Tree tree;tree.init(&app)!!;
    tree.enable_accessibility("Handlers")!!;(void)tree.request_accessibility(true)!!;
    uint drops;Payload p={&drops};input::listeners::Listener mouse=input::listeners::capture::adopt{Model,Payload}(&registry,input::listeners::mouse_down(),model.downgrade()!!,&p,&listen)!!;
    p={&drops};input::listeners::Listener key=input::listeners::capture::adopt{Model,Payload}(&registry,input::listeners::key_down(),model.downgrade()!!,&p,&listen)!!;
    p={&drops};sem::Handler handler=ui::accessibility::capture::adopt{Model,Payload}(&semantics,a11y::Action.INCREMENT,model.downgrade()!!,&p,&semantic)!!;
    sem::Handler[1] handlers={handler};
    for(uint turn=0;turn<3;turn++)
    {
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {el::Node panel=frame.add(frame.root()!!,el::box((el::Key)2,30).column(0,0).hidden(turn==1))!!;
         (void)frame.add(panel,el::box((el::Key)3,20).width(el::px(40)).focusable().listen(mouse)!!.listen(key)!!.a11y_handlers(handlers[..])!!.accessible_button("Action").accessibility_id("target"))!!;frame.finish()!!;}!!;
        tree.focus(tree.find({(el::Key)1,(el::Key)2,(el::Key)3})!!)!!;
        (void)tree.dispatch_event({.kind=input::Kind.PRESS,.button=input::MouseButton.LEFT,.x=5,.y=5})!!;
        tree.focus(tree.find({(el::Key)1,(el::Key)2,(el::Key)3})!!)!!;
        (void)tree.dispatch_event({.kind=input::Kind.KEY_DOWN,.key=input::Key.A})!!;
        a11y::Snapshot* snapshot=mem::new(a11y::Snapshot);tree.copy_accessibility_snapshot(snapshot)!!;a11y::NodeId id=named(snapshot,"target");
        a11y::Node copy;snapshot.copy_node(id,&copy)!!;check((copy.actions&(1U<<(uint)a11y::Action.INCREMENT))!=0,"Hidden node retains advertised prepaint action properties");
        check(tree.dispatch_accessibility({.target=snapshot.stamp(id)!!,.action=a11y::Action.INCREMENT})!!.delivered==(turn!=1),"A11y handler registration follows visible paint");mem::free(snapshot);
        Model got=model.read(&app)!!;uint expected=turn==0?1:turn==1?1:2;check(got.mouse==expected && got.key==expected && got.semantic==expected,"Hidden suppresses mouse, raw keyboard and semantic handlers, shown restores them");
    }
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0).hidden();el::Frame frame){frame.layout()!!;}!!;
    (void)tree.dispatch_event({.kind=input::Kind.PRESS,.button=input::MouseButton.LEFT,.x=5,.y=5})!!;check(model.read(&app)!!.mouse==3,"Aborted hidden frame preserves committed listener routes");
    mouse.dispose();key.dispose();handler.dispose();check(drops==0,"Description banks retain captures across hidden frames");tree.close()!!;check(drops==3,"Each explicit capture drops once after teardown");semantics.close()!!;registry.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
uint renders;
fn void? render(entity::Context{Model} model,el::ComposeContext context)
{renders++;(void)context.add(el::box((el::Key)3,20).width(el::px(40)).bg(ui::rgb(0xff0000)).on_click((ui::Action)8))!;}
fn void cache_cases() @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render)!!;views::Registry erased;erased.init(&app)!!;views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;views::CachedView cached=cache.cache_clone(erased_view)!!;el::Tree tree;tree.init(&app)!!;renders=0;
    for(uint turn=0;turn<6;turn++)
    {
        bool hidden=turn==2 || turn==3;
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0).hidden(hidden);el::Frame frame)
        {(void)cached.mount(frame,frame.root()!!,el::box((el::Key)2,30).width(el::px(50)).column(0,0))!!;frame.finish()!!;}!!;
        check((tree.quads()!!.len==0)==hidden && (tree.hit(2,2)!!.action==(ui::Action)8)==!hidden,"Ancestor hidden prevents stale cached pixels and input, shown restores both");
    }
    check(cached.info()!!.hits>=2,"Visible snapshots still reuse around hidden transitions");tree.close()!!;cached.release()!!;cache.close()!!;erased_view.release()!!;erased.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
fn void geometry_cases() @noinline
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,40).width(el::px(60)).on_click((ui::Action)8))!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)3,40).width(el::px(60)).absolute().left(el::px(0)).top(el::px(0)).hidden().on_click((ui::Action)9))!!;
        frame.finish()!!;
    }!!;
    check(tree.hit(2,2)!!.action==(ui::Action)8,"Normal hidden element does not occlude the visible control below");
    el::ScrollRegistry registry;registry.init(&app)!!;el::ScrollHandle handle=registry.create()!!;handle.set_offset({0,30})!!;
    for(uint turn=0;turn<2;turn++)
    {
        tree.@frame({0,0,100,20},el::box((el::Key)1,0).column(0,0).scroll_y().track_scroll(handle).hidden(turn==0);el::Frame frame)
        {
            (void)frame.add(frame.root()!!,el::box((el::Key)2,40))!!;
            (void)frame.add(frame.root()!!,el::box((el::Key)3,40).on_click((ui::Action)4))!!;frame.finish()!!;
        }!!;
        check(handle.info()!!.bound && !handle.info()!!.pending && handle.offset()!!.y==30 && handle.info()!!.maximum.y==60 && handle.child_bounds(0)!!.y==-30,"Hidden retains scroll geometry and applies explicit prepaint requests");
        if(!turn){el::ScrollResult result=tree.scroll(2,2,10)!!;check(result.consumed==0 && result.remaining==10,"Hidden scroll handler does not consume wheel input");}
    }
    tree.close()!!;handle.release()!!;registry.close()!!;app.close()!!;
}
fn void run() @noinline
{values();frame_cases();listener_cases();cache_cases();geometry_cases();io::printn("Visibility hidden passed: retained layout/prepaint/a11y/focus, suppressed subtree paint/listeners/tab/text/semantic handlers, deferred/cache transitions and cleanup");}
