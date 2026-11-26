module element_cursor_checks;
import ui,ui::elements @public,ui::style,ui::custom,ui::layout,ui::views @public,ui::view,gpui @public,gpui::entity;
import platform::cursor,platform::windowing,platform,input,std::io,std::math,libc,element_cursor_host_checks;
alias el=module ui::elements;alias cw=module platform::windowing;alias cursor=module platform::cursor;alias style=module ui::style;alias custom=module ui::custom;alias views=module ui::views;alias entity=module gpui::entity;alias view=module ui::view;
excuse {EXPECTED_PAINT_FAILURE}
fn void check(bool yes,String message){if(!yes){io::eprintfn("ELEMENT CURSOR FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? ordinary(el::Tree* tree,bool arrow=false,bool clear=false)
{
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0).cursor(cw::CursorStyle.POINTING_HAND);el::Frame frame){
        el::Element first=el::box((el::Key)2,20).width(el::px(30)).cursor(arrow?cw::CursorStyle.ARROW:cw::CursorStyle.IBEAM);if(clear)first=first.clear_cursor();
        (void)frame.add(frame.root()!,first)!;
        (void)frame.add(frame.root()!,el::box((el::Key)3,10).width(el::px(30)).absolute().left(el::px(15)).top(el::px(0)).cursor(cw::CursorStyle.CROSSHAIR))!;
        el::Node clipped=frame.add(frame.root()!,el::box((el::Key)4,10).width(el::px(10)).column(0,0).clip())!;
        (void)frame.add(clipped,el::box((el::Key)5,10).width(el::px(30)).absolute().left(el::px(5)).cursor(cw::CursorStyle.OPERATION_NOT_ALLOWED).enabled(false))!;
        frame.finish()!;
    }!;
}
// B511: copied authored requests take precedence; clear/absence retains the
// original facade's action/editor inference rather than erasing its behavior.
fn void legacy_fallback_cases()
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
    for(uint mode=0;mode<3;mode++){
        el::Element child=el::box((el::Key)2,30).on_click((ui::Action)1);
        if(mode)child=child.cursor(cw::CursorStyle.ARROW);
        if(mode==2)child=child.clear_cursor();
        tree.@frame({0,0,100,90},el::box((el::Key)1,0).column(0,0);el::Frame frame){(void)frame.add(frame.root()!!,child)!!;frame.finish()!!;}!!;
        check(tree.cursor_at(1,1)!!==(mode==1?cw::CursorStyle.ARROW:cw::CursorStyle.POINTING_HAND),"B511 explicitArrow overrides legacy action inference; absent/cleared authored request restores it");
        check(tree.cursor_at(150,150)!!==cw::CursorStyle.ARROW,"B511 legacy fallback defaults outside committed interactive hits");
    }
    tree.close()!!;app.close()!!;
}
struct Canvas {uint* paints;bool fail;cw::CursorStyle style;}
struct CanvasLayout {uint value;}
struct CanvasPaint {uint value;}
el::CustomContext escaped;
fn custom::Layout{Canvas,CanvasLayout,CanvasPaint}? request(Canvas* value,el::CustomContext context)=>{.intrinsic={10,10},.state={1}};
fn ui::layout::Size? measure(Canvas* value,CanvasLayout* state,el::CustomContext context,ui::layout::Measurement input)=>{10,10};
fn CanvasPaint? prepaint(Canvas* value,CanvasLayout* state,el::CustomContext context)
{check(@fault_is(context.window_cursor(cw::CursorStyle.ARROW),el::WRONG_PHASE),"Window cursor request is paint-only");return{1};}
fn void? paint(Canvas* value,CanvasLayout* state,CanvasPaint* painted,el::CustomContext context)
{(*value.paints)++;context.window_cursor(value.style)!;escaped=context;if(value.fail)return EXPECTED_PAINT_FAILURE~;context.quad({0,0,2,2},ui::rgb(0xffffff))!;}
fn custom::Callbacks{Canvas,CanvasLayout,CanvasPaint} callbacks()=>{.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};
fn void? imperative(el::Tree* tree,uint* paints,bool fail=false)
{
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0).cursor(cw::CursorStyle.IBEAM);el::Frame frame){
        Canvas first={paints,false,cw::CursorStyle.CROSSHAIR};(void)custom::adopt{Canvas,CanvasLayout,CanvasPaint}(frame,frame.root()!,el::box((el::Key)2,10),&first,callbacks())!;
        Canvas last={paints,fail,cw::CursorStyle.POINTING_HAND};(void)custom::adopt{Canvas,CanvasLayout,CanvasPaint}(frame,frame.root()!,el::box((el::Key)3,10),&last,callbacks())!;
        frame.layout()!;frame.prepaint()!;frame.paint()!;
        check(@fault_is(escaped.window_cursor(cw::CursorStyle.ARROW),el::STALE_CUSTOM_SCOPE),"Escaped imperative context cannot append after paint callback scope");frame.commit()!;
    }!;
}
struct Model {bool imperative;}
uint renders,paints;
fn void? render(entity::Context{Model} model,el::ComposeContext context)
{
    renders++;Model current=model.read()!;(void)context.add(el::box((el::Key)3,10).width(el::px(30)).cursor(cw::CursorStyle.IBEAM).bg(ui::rgb(0x335577)))!;
    if(current.imperative){Canvas canvas={&paints,false,cw::CursorStyle.CROSSHAIR};(void)custom::adopt{Canvas,CanvasLayout,CanvasPaint}(context.frame,context.root()!,el::box((el::Key)4,10),&canvas,callbacks())!;}
}
fn void? draw_cached(el::Tree* tree,views::CachedView cached)
{tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame){(void)cached.mount(frame,frame.root()!,el::box((el::Key)2,30).width(el::px(50)).column(0,0).cursor(cw::CursorStyle.POINTING_HAND))!;frame.finish()!;}!;}
fn void cache_cases() @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render)!!;views::Registry erased;erased.init(&app)!!;views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;views::CachedView cached=cache.cache_clone(erased_view)!!;el::Tree tree;tree.init(&app)!!;renders=paints=0;
    draw_cached(&tree,cached)!!;draw_cached(&tree,cached)!!;
    check(cached.info()!!.hits==1&&renders==1&&tree.cursor_at(5,5)!!==cw::CursorStyle.IBEAM&&tree.cursor_at(40,20)!!==cw::CursorStyle.POINTING_HAND,"Genuine cached hit re-registers clipped POD cursors without listener bank or extra cache owner");
    model.@update(&app;entity::Context{Model} target){target.set({true})!!;}!!;(void)app.flush()!!;draw_cached(&tree,cached)!!;uint before=paints;ulong hits=cached.info()!!.hits;draw_cached(&tree,cached)!!;
    check(paints==before+1&&cached.info()!!.hits==hits&&cached.info()!!.skip==views::CacheSkip.UNSUPPORTED&&tree.cursor_at(70,70)!!==cw::CursorStyle.CROSSHAIR,"Imperative window cursor explicitly disables enclosing cache capture and cannot disappear on replay");
    tree.close()!!;cached.release()!!;cache.close()!!;erased_view.release()!!;erased.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
uint hides,reads;bool requested_visible=true;
fn void? fake_hide(){hides++;requested_visible=false;}
fn bool? fake_read(){reads++;return requested_visible;}
fn void run() @noinline
{
    cursor::Service service={&fake_hide,&fake_read,platform::thread_id()};check(service.is_visible()!!,"Copied visibility service is explicitly injected for headless tests");service.hide_until_mouse_moves()!!;
    check(!service.is_visible()!!&&hides==1,"Requested visibility is copied and not an OS-global assertion");service.thread++;uint calls=reads;check(@fault_is(service.is_visible(),cursor::WRONG_THREAD)&&reads==calls&&@fault_is(service.hide_until_mouse_moves(),cursor::WRONG_THREAD)&&hides==1,"Service thread guards precede callbacks");
    style::Refinement base=style::refinement().cursor(cw::CursorStyle.IBEAM);style::Refinement clear=base.merge(style::refinement().clear_cursor())!!;
    check((uint)style::Field.OPACITY==57&&(uint)style::Field.CURSOR==58&&(uint)style::Field.TEXT_RENDERING==59&&style::LOW_FIELD_COUNT==60&&(uint)style::Field.MIN_WIDTH==64&&(uint)style::Field.IMAGE_GRAYSCALE==74&&(uint)style::Field.DISPLAY_NONE==75&&(uint)style::Field.VISIBILITY==76&&style::FIELD_COUNT==77,"Existing style field identities preserved; reserved60-63 retained and extended fields append64-76");
    el::Element description=el::box((el::Key)1,10).cursor(cw::CursorStyle.POINTING_HAND).refine(clear)!!;check(!description.mouse_cursor.enabled&&clear.has(style::Field.CURSOR)!!,"Explicit cursor clear overrides prior request with presence preserved");
    description=description.refine(style::refinement().cursor(cw::CursorStyle.ARROW))!!;style::Style snapshot=description.style_values()!!;check(snapshot.mouse_cursor.enabled&&snapshot.mouse_cursor.style==cw::CursorStyle.ARROW&&el::box((el::Key)2,10).refine(snapshot.refinement())!!.mouse_cursor.enabled,"Explicit Arrow differs from clear and roundtrips copied style");
    check(!style::refinement().inherit(base)!!.has(style::Field.CURSOR)!!,"Text-only inheritance does not acquire a cursor field");check(@fault_is(base.cursor(bitcast(21U,cw::CursorStyle)).validate(),style::INVALID_REFINEMENT),"Unknown cursor rejects refinement admission");
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;check(@fault_is(tree.cursor_at(0,0),el::STALE_LAYOUT),"Uncommitted geometry cannot answer cursor queries");ordinary(&tree)!!;
    check(tree.cursor_at(5,5)!!==cw::CursorStyle.IBEAM&&tree.cursor_at(20,5)!!==cw::CursorStyle.CROSSHAIR&&tree.cursor_at(20,15)!!==cw::CursorStyle.IBEAM&&tree.cursor_at(50,50)!!==cw::CursorStyle.POINTING_HAND,"Nested and frontmost cursor requests use retained paint order");
    check(tree.cursor_at(7,25)!!==cw::CursorStyle.OPERATION_NOT_ALLOWED&&tree.cursor_at(12,25)!!==cw::CursorStyle.POINTING_HAND,"Clip masks constrain regions; disabled cosmetic cursor remains authored");
    (void)tree.dispatch_event({.kind=input::Kind.MOVE,.x=5,.y=5})!!;check(tree.current_cursor()!!.hovered&&tree.current_cursor()!!.style==cw::CursorStyle.IBEAM,"Current cursor follows validated logical pointer");
    float nan=bitcast(0x7fc00000U,float);check(@fault_is(tree.dispatch_event({.kind=input::Kind.MOVE,.x=nan}),input::INVALID_EVENT)&&tree.current_cursor()!!.style==cw::CursorStyle.IBEAM,"Invalid numeric event rejects before cursor pointer mutation");
    (void)tree.dispatch_event({.kind=input::Kind.LEAVE})!!;check(!tree.current_cursor()!!.hovered,"Leave clears retained hover without synthesizing an actual OS cursor query");
    tree.set_scale(1.5)!!;ordinary(&tree)!!;input::Event logical=tree.logical_event({.kind=input::Kind.MOVE,.x=7.5,.y=7.5})!!;(void)tree.dispatch_event(logical)!!;check(tree.current_cursor()!!.style==cw::CursorStyle.IBEAM,"144dpi input normalized exactly once while cursor geometry stays logical");tree.set_scale(2)!!;ordinary(&tree)!!;logical=tree.logical_event({.kind=input::Kind.MOVE,.x=40,.y=10})!!;(void)tree.dispatch_event(logical)!!;check(tree.current_cursor()!!.style==cw::CursorStyle.CROSSHAIR,"192dpi geometry selects the same logical overlay");
    ordinary(&tree,true)!!;check(tree.cursor_at(5,5)!!==cw::CursorStyle.ARROW,"Authored Arrow overrides parent");ordinary(&tree,false,true)!!;check(tree.cursor_at(5,5)!!==cw::CursorStyle.POINTING_HAND,"Cleared child cursor falls back to parent request");
    uint painted=0;imperative(&tree,&painted)!!;check(tree.cursor_at(99,99)!!==cw::CursorStyle.POINTING_HAND,"Latest frame-wide override wins regardless hitbox requests");ulong epoch=tree.state.committed_epoch;check(@fault_is(imperative(&tree,&painted,true),EXPECTED_PAINT_FAILURE)&&tree.state.committed_epoch==epoch&&tree.cursor_at(5,5)!!==cw::CursorStyle.POINTING_HAND,"Late paint failure preserves previous committed cursor bank/global override");
    check(@fault_is(tree.cursor_at(nan,0),el::INVALID_ELEMENT),"Nonfinite explicit query rejected");tree.close()!!;app.close()!!;cache_cases();legacy_fallback_cases();element_cursor_host_checks::run();
    io::printn("Element cursor checks passed: copied style59roundtrip, clipped/paintordered/disabled regions, logical DPI/pointer admission, frame atomicity/global override and genuine cache replay versus explicit imperative fallback; no native cursor/input");
}

module element_cursor_host_checks;
import gpui @public,gpui::desktop @public,gpui::entity,ui,ui::elements,ui::windows @public,ui::view,ui::views,input,input::listeners @public,input::listeners::capture;
import platform::desktop @public,platform::windowing,desktop_checks @public,element_cursor_checks;
alias host=module gpui::desktop;alias windows=module ui::windows;alias fake=module desktop_checks;alias checks=module element_cursor_checks;alias cw=module platform::windowing;alias ls=module input::listeners;alias lc=module input::listeners::capture;alias entity=module gpui::entity;alias el=module ui::elements;
struct Model {uint moves;}
struct Fixture {gpui::App app;entity::Store{Model} models;entity::Entity{Model} model;ui::views::Registry views;ls::Registry listeners;ls::Listener move;host::Host desktop;fake::Trace trace;windows::AnyWindowHandle window;cw::CursorStyle style;uint sets,queries;bool fail_set;}
Fixture* current;
excuse {EXPECTED_CURSOR_FAILURE}
fn void? moved(lc::View{Model,uint} capture,entity::Context{Model} context,ls::Control control,ls::Event event)
{Model value=context.read()!;value.moves++;context.set(value)!;control.prevent_default()!;}
fn void? render(entity::Context{Model} context,el::ComposeContext builder)
{(void)context.read()!;(void)builder.add(el::box((el::Key)2,30).width(el::px(80)).bg(ui::rgb(0x224466)).cursor(cw::CursorStyle.IBEAM).listen(current.move)!)!;}
fn void? set_cursor(void* user,void* target,cw::CursorStyle style)
{
    checks::check(checks::@fault_is(current.desktop.close(),host::HOST_BUSY)&&checks::@fault_is(current.window.remove(),windows::WINDOW_BUSY),"Automatic cursor setter preserves strict Host/window lifetime guards");
    if(current.fail_set)return EXPECTED_CURSOR_FAILURE~;current.style=style;current.sets++;
}
fn cw::CursorStyle? query_cursor(void* user,void* target){current.queries++;return current.style;}
fn void run() @noinline
{
    Fixture* f=mem::new(Fixture);current=f;defer{current=null;mem::free(f);}f.app.init()!!;f.models.init(&f.app)!!;f.model=f.models.new({})!!;f.views.init(&f.app)!!;f.listeners.init(&f.app)!!;
    f.move=lc::bind{Model,uint}(&f.listeners,ls::mouse_move(),f.model.downgrade()!!,1,&moved)!!;
    ui::view::View{Model} typed=ui::view::clone_entity{Model}(&f.app,f.model,&render)!!;ui::views::AnyView erased=ui::view::erase{Model}(&f.views,&typed)!!;
    f.trace.host=&f.desktop;host::init_driver(&f.desktop,&f.app,fake::ops(&f.trace),{.cursor=&set_cursor,.cursor_query=&query_cursor})!!;f.window=f.desktop.open(&erased,"Cursor fake",100,80)!!;f.trace.current=f.window;(void)f.desktop.draw()!!;
    checks::check(!f.sets,"A nonhovered retained window does not publish a native cursor");
    el::EventResult delivered=f.window.dispatch_event({.kind=input::Kind.MOVE,.x=5,.y=5})!!;checks::check(delivered.default_prevented&&f.model.read(&f.app)!!.moves==1,"Logical pointer tracks before listener default prevention while callback runs once");
    uint draws=f.trace.terminals[0].draws;f.fail_set=true;checks::check(checks::@fault_is(f.desktop.draw(),EXPECTED_CURSOR_FAILURE)&&f.trace.terminals[0].draws==draws&&f.app.dirty,"Cursor setter failure preserves native draw retry without replaying input");f.fail_set=false;
    (void)f.desktop.draw()!!;checks::check(f.style==cw::CursorStyle.IBEAM&&f.sets==1&&f.model.read(&f.app)!!.moves==1,"Successful draw retry applies committed cursor and leaves delivered callback/result intact");
    (void)f.app.flush()!!;(void)f.desktop.draw()!!;uint sets=f.sets;checks::check(!f.desktop.draw()!!&&f.sets==sets&&f.app.wait_ms()!!==uint::max,"Identical requested style and idle draws create no repeated setters or frame demand");
    (void)f.window.dispatch_event({.kind=input::Kind.LEAVE})!!;(void)f.desktop.draw()!!;checks::check(f.sets==sets,"Leave retains source no-extra-native-cursor publication behavior");
    f.desktop.close()!!;f.move.release()!!;f.listeners.close()!!;f.views.close()!!;f.model.release()!!;f.models.close()!!;f.app.close()!!;checks::check(f.trace.opened==f.trace.closed,"Cursor publication retains no window/Host/typed target through cleanup");
}
