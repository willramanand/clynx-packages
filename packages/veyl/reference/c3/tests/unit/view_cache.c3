module view_cache_checks;
import text::backend @public,gpui::deferred_app,gpui::deferred_values,ui::windows @public,image,text,gpui::globals,gpui @public,gpui::entity @public,ui,ui::views @public,ui::view,ui::elements @public,ui::custom,ui::layout,gpu,input,ownership,std::io,libc;
alias el=module ui::elements;
alias entity=module gpui::entity;
alias views=module ui::views;
alias view=module ui::view;
alias custom=module ui::custom;
excuse { EXPECTED_FAILURE }
struct Model { uint revision;bool fail,clock,changed; }
struct Trace {uint renders,requests,measures,prepaints,paints,drops;bool fail_paint;}
struct Canvas {Trace* trace;}
struct Layout {uint value;}
struct Paint {uint value;}
Trace* trace;
image::Owner picture;
text::Font asset_font;
struct Theme { uint color; }
entity::Entity{Theme} paint_dependency;
entity::WeakEntity{Theme} transient_dependency;
bool use_paint_dependency,use_transient_dependency;
uint repeated;
bool deferred_child,queue_effect;

fn void check(bool value,String message)
{if(!value){io::eprintfn("VIEW CACHE V214 CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch err=#expression)return err==expected;return false;}
fn void Canvas.dispose(&self){self.trace.drops++;*self={};}
fn custom::Layout{Canvas,Layout,Paint}? request(Canvas* value,el::CustomContext context)
{value.trace.requests++;return {.intrinsic={12,9},.state={1}};}
fn ui::layout::Size? measure(Canvas* value,Layout* layout,el::CustomContext context,ui::layout::Measurement input)
{value.trace.measures++;return {12,9};}
fn Paint? prepaint(Canvas* value,Layout* layout,el::CustomContext context)
{value.trace.prepaints++;return {1};}
fn void? paint(Canvas* value,Layout* layout,Paint* state,el::CustomContext context)
{
    if(use_paint_dependency)(void)paint_dependency.read(context.frame.tree.app)!;
    if(use_transient_dependency)(void)transient_dependency.read(context.frame.tree.app)!;
    value.trace.paints++;context.quad({1,1,7,5},ui::rgb(0x00ff00))!;if(value.trace.fail_paint)return EXPECTED_FAILURE~;
    for(uint i=0;i<repeated;i++)context.quad({1,1,1,1},ui::rgb(0xffffff))!;
}
fn custom::Callbacks{Canvas,Layout,Paint} callbacks() => {.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};
fn void? queued(gpui::deferred_values::View{uint} capture,gpui::App* app) { }
fn void? render(entity::Context{Model} model,el::ComposeContext context)
{
    trace.renders++;Model value=model.read()!;
    (void)context.add(el::box((el::Key)3,14).label("AB",1,ui::rgb(0xffffff)).on_click((ui::Action)4).width(el::px(32)).bg(value.revision ? ui::rgb(0xff0000) : ui::rgb(0x224466)))!;
    Canvas canvas={trace};
    el::Node child=custom::adopt{Canvas,Layout,Paint}(context.frame,context.root()!,el::box((el::Key)4,10).width(el::px(20)),&canvas,callbacks())!;
    if(deferred_child)context.defer_draw(child)!;
    if(value.clock)(void)(context.app()!).now()!;
    if(queue_effect)(void)gpui::deferred_app::schedule{uint}(context.app()!,1,&queued)!;
    if(value.changed)(context.app()!).invalidate()!;
    if(value.fail)return EXPECTED_FAILURE~;
}
fn el::Element wrapper(uint key=2,float width=50) => el::box((el::Key)key,35).width(el::px(width)).column(0,0).clip();
fn void? draw(el::Tree* tree,views::CachedView cached,float scale=1,float x=0,float width=50)
{
    tree.state.device_scale=scale;
    tree.@frame({x,0,90,70},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)cached.mount(frame,frame.root()!,wrapper(2,width))!;frame.finish()!;
    }!;
}
fn void basic()
{
    gpui::App app;app.init()!!;
    entity::Store{Model} store;store.init(&app)!!;
    entity::Entity{Model} model=store.new((Model){})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render)!!;
    views::Registry erased;erased.init(&app)!!;
    views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;
    views::CachedView value=cache.cache_clone(erased_view)!!;
    el::Tree tree;tree.init(&app)!!;
    Trace counters;trace=&counters;
    draw(&tree,value)!!;
    views::CacheInfo first=value.info()!!;
    check(first.valid && first.renders==1 && first.layouts==1 && first.nodes==3 && counters.paints==1,"First miss renders, measures and captures actual subtree output");
    uint measures=counters.measures;sz quads=tree.quads()!!.len;
    gpu::Quad[64] original;foreach(i,q : tree.quads()!!)original[i]=q;
    el::Hit hit=tree.hit(1,1)!!;check(hit.action==(ui::Action)4,"Miss publishes actual interactive descendants");
    draw(&tree,value)!!;
    views::CacheInfo second=value.info()!!;
    check(second.hits==1 && counters.renders==1 && counters.requests==1 && counters.measures==measures && counters.prepaints==1 && counters.paints==1 && counters.drops==1,"Reuse skips real render/request/measurement/prepaint/paint and retains no opaque payload");
    check(tree.quads()!!.len==quads && tree.hit(1,1)!!.id.equals(hit.id),"Reuse rebuilds stable hit IDs and preserves range length");
    foreach(i,q : tree.quads()!!)check(q.x==original[i].x && q.y==original[i].y && q.width==original[i].width && q.height==original[i].height && q.r==original[i].r && q.g==original[i].g,"Reused actual physical quad geometry and colors match");
    model.@update(&app;entity::Context{Model} context){context.set((Model){1,false,false,false})!!;}!!;
    draw(&tree,value)!!;check(counters.renders==2 && value.info()!!.valid,"Entity notification invalidates committed reads and rerenders");
    draw(&tree,value,2)!!;check(counters.renders==3,"Scale change misses and computes fresh physical output");
    draw(&tree,value,2)!!;check(counters.renders==3 && value.info()!!.hits==2,"Same scale reuses once without doubled density");
    draw(&tree,value,2,3)!!;check(counters.renders==4,"Absolute origin key preserves clipping/placement");
    model.@update(&app;entity::Context{Model} context){context.set((Model){1,true,false,false})!!;}!!;
    check(@fault_is(draw(&tree,value,2,3),EXPECTED_FAILURE) && value.info()!!.valid && !value.info()!!.busy && tree.quads()!!.len==quads,"Render failure preserves old committed scene/cache and releases frame pin");
    model.@update(&app;entity::Context{Model} context){context.set((Model){1,false,true,false})!!;}!!;
    draw(&tree,value,2,3)!!;uint rendered=counters.renders;draw(&tree,value,2,3)!!;
    check(counters.renders==rendered+1 && value.info()!!.skip==views::CacheSkip.VOLATILE,"App clock reads are explicitly uncacheable");
    model.@update(&app;entity::Context{Model} context){context.set((Model){1,false,false,true})!!;}!!;
    draw(&tree,value,2,3)!!;check(value.info()!!.skip==views::CacheSkip.CHANGED_DURING_CAPTURE,"Invalidation during capture cannot publish stale snapshot");
    model.@update(&app;entity::Context{Model} context){context.set((Model){1,false,false,false})!!;}!!;
    counters.fail_paint=true;
    check(@fault_is(draw(&tree,value,2,3),EXPECTED_FAILURE) && value.info()!!.valid && !value.info()!!.busy,"Late custom paint failure keeps prior cache and scene");counters.fail_paint=false;
    draw(&tree,value,2,3)!!;
    tree.@frame({0,0,90,70},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        uint count=tree.state.node_count;
        check(@fault_is(value.mount(frame,frame.root()!!,wrapper(9)),views::CACHE_ALREADY_BOUND) && tree.state.node_count==count,"Wrong path rejects atomically before adding placeholder");
        (void)value.mount(frame,frame.root()!!,wrapper())!!;
        check(@fault_is(value.clear(),views::CACHE_BUSY) && @fault_is(value.release(),views::CACHE_BUSY),"Frame lease prevents mutation/release during staging");
    }!!;
    check(!value.info()!!.busy,"Aborted frame releases cache binding pin");
    uint main_thread=app.thread;app.thread++;
    check(@fault_is(value.info(),gpui::WRONG_THREAD) && @fault_is(value.release(),gpui::WRONG_THREAD),"Optimized handle paths enforce main-thread authority before mutation");app.thread=main_thread;
    erased_view.release()!!;model.release()!!;
    check(@fault_is(store.close(),ownership::OWNERS_REMAIN),"Cache explicitly retains its source view/entity after caller sources release");
    draw(&tree,value,2,3)!!;
    views::CachedView aliased=value;value.release()!!;check(@fault_is(aliased.info(),ownership::STALE_HANDLE),"Assignment aliases exclusive cache owner");
    tree.close()!!;cache.close()!!;erased.close()!!;store.close()!!;app.close()!!;
    io::printfn("V214 retained view cache checked");
}

fn void? render_assets(entity::Context{Model} model,el::ComposeContext context)
{
    trace.renders++;(void)model.read()!;
    Theme theme=globals::get{Theme}(context.app()!)!;
    (void)context.add(el::box((el::Key)3,18).width(el::px(48)).shaped_label("A",13.5f,ui::rgb(theme.color)).font(asset_font))!;
    (void)context.add(el::box((el::Key)4,8).width(el::px(16)).picture(picture,el::ImageFit.STRETCH))!;
    (void)context.add(el::box((el::Key)5,7).width(el::px(20)).bg(ui::rgb(0xff0000)).rounded(2))!;
}
fn void masks_and_controls()
{
    gpui::App app;app.init()!!;globals::set{Theme}(&app,{0xffffff})!!;
    entity::Store{Model} store;store.init(&app)!!;entity::Entity{Model} model=store.new((Model){})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render_assets)!!;
    views::Registry erased;erased.init(&app)!!;views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;views::CachedView value=cache.cache_clone(erased_view)!!;
    image::Registry images;images.init()!!;char[8] source={255,0,0,255,0,255,23,128};picture=image::rgba(&images,2,1,source[..])!!;
    text::backend::Layout probe;bool native_font=probe.open_font("A",13.5f,{});probe.close();
    asset_font=native_font ? (text::Font){} : text::font("GPUI-C3-MetricsProbe")!!;
    Trace counters;trace=&counters;el::Tree tree;tree.init(&app)!!;
    draw(&tree,value,1.5f)!!;
    gpu::Quad[64] original;sz count=tree.quads()!!.len;foreach(i,q : tree.quads()!!)original[i]=q;
    char[] old_text=mem::new_array(char,text::WIDTH*text::HEIGHT);defer mem::free(old_text);
    char[] old_image=mem::new_array(char,image::WIDTH*image::HEIGHT*4);defer mem::free(old_image);
    foreach(i,b : tree.text_pixels()!!)old_text[i]=b;foreach(i,b : tree.image_pixels()!!)old_image[i]=b;
    picture.release()!!;
    draw(&tree,value,1.5f)!!;
    check(counters.renders==1 && value.info()!!.hits==1 && value.info()!!.patch_bytes>0 && tree.quads()!!.len==count,"Fresh Atlas imports copied native masks and RGBA pixels after source image release");
    bool mask_seen=false;bool image_seen=false;
    foreach(i,q : tree.quads()!!)
    {
        gpu::Quad before=original[i];
        check(q.x==before.x && q.y==before.y && q.width==before.width && q.height==before.height && q.shape_x==before.shape_x && q.shape_y==before.shape_y && q.shape_width==before.shape_width && q.radius==before.radius && q.r==before.r && q.g==before.g,"Mixed replay preserves physical dimensions, rounded-shape payload and foreground at fractional scale");
        if(q.image_mode!=0 && q.image_mode!=1)continue;
        uint channels=q.image_mode==1 ? 4 : 1;uint width=q.image_mode==1 ? image::WIDTH : text::WIDTH;
        char[] previous=q.image_mode==1 ? old_image : old_text;char[] current=q.image_mode==1 ? tree.image_pixels()!! : tree.text_pixels()!!;
        uint height=(uint)q.vh;uint span=(uint)q.uw;
        for(uint y=0;y<=height;y++)for(uint x=0;x<=span;x++)for(uint c=0;c<channels;c++)
        {
            uint px=(uint)before.u+x;uint py=(uint)before.v+y;uint nx=(uint)q.u+x;uint ny=(uint)q.v+y;
            check(previous[(py*width+px)*channels+c]==current[(ny*width+nx)*channels+c],"Every sampled original/copied mask and RGBA texel remains exact after UV rebasing");
        }
        if(q.image_mode==1)image_seen=true;
        if(!q.image_mode && q.uw>1)mask_seen=true;
    }
    check(mask_seen && image_seen,"Acceptance contains actual text density masks and RGBA packets");
    // Keep an independent image lease before invalidating a view that borrows it.
    ui::views::CacheData* data=views::cache_access(value)!!;
    picture=data.snapshot.nodes[2].description.value.image_source.clone()!!;
    globals::set{Theme}(&app,{0x55ff88})!!;draw(&tree,value,1.5f)!!;
    check(counters.renders==2,"Global dependency invalidates nested cached rendering");
    value.release()!!;picture.release()!!;tree.close()!!;cache.close()!!;images.close()!!;erased_view.release()!!;erased.close()!!;model.release()!!;store.close()!!;app.close()!!;
}
fn void observers()
{
    gpui::App app;app.init()!!;gpui::DependencyReadObserver outer,inner;
    gpui::begin_dependency_reads(&app,&outer)!!;gpui::begin_dependency_reads(&app,&inner)!!;
    check(@fault_is(gpui::end_dependency_reads(&app,&outer),gpui::STALE_DEPENDENCY_SCOPE) && @fault_is(app.close(),gpui::BORROW_CONFLICT),"Observer stack checks pop order and App close without mutation");
    gpui::record_dependency(&app,{1,Theme,2,3,1})!!;
    check(outer.reads.entity_count==1 && inner.reads.entity_count==1,"Nested ranges mirror reads independently of Window capture");
    gpui::end_dependency_reads(&app,&inner)!!;gpui::end_dependency_reads(&app,&outer)!!;
    check(@fault_is(gpui::end_dependency_reads(&app,&outer),gpui::STALE_DEPENDENCY_SCOPE),"Copied observer scopes expire");app.close()!!;
}
fn void dependencies_and_interaction()
{
    gpui::App app;app.init()!!;
    entity::Store{Model} store;store.init(&app)!!;entity::Entity{Model} model=store.new((Model){})!!;
    entity::Store{Theme} themes;themes.init(&app)!!;paint_dependency=themes.new((Theme){3})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render)!!;
    views::Registry erased;erased.init(&app)!!;views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;views::CachedView value=cache.cache_clone(erased_view)!!;
    Trace counters;trace=&counters;el::Tree tree;tree.init(&app)!!;use_paint_dependency=true;
    draw(&tree,value)!!;draw(&tree,value)!!;
    check(counters.renders==1 && views::cache_access(value)!!.snapshot.reads.entity_count==2,"Custom paint-only entity reads join the actual cached dependency range");
    paint_dependency.@update(&app;entity::Context{Theme} context){context.set({9})!!;}!!;
    draw(&tree,value)!!;check(counters.renders==2,"Paint-only dependency notification invalidates reuse");
    el::ElementId button=tree.hit(1,1)!!.id;tree.focus(button)!!;draw(&tree,value)!!;
    check(counters.renders==3 && tree.focused()!!.equals(button),"Focus invalidation refreshes paint while preserving committed element identity");
    (void)tree.pointer({1,1,true,false,true,false})!!;draw(&tree,value)!!;
    check(counters.renders==4 && tree.hit(1,1)!!.id.equals(button),"Pointer arming cannot replay stale hover/pressed output");
    check(tree.pointer({1,1,false,true,false,false})!!==(ui::Action)4,"Rebuilt cached hit tree preserves actual activation dispatch");
    draw(&tree,value)!!;
    use_paint_dependency=false;use_transient_dependency=true;transient_dependency=paint_dependency.downgrade()!!;app.invalidate()!!;draw(&tree,value)!!;
    paint_dependency.release()!!;themes.close()!!;
    fault retirement_error;if(catch err=draw(&tree,value))retirement_error=err;
    check(value.info()!!.dirty && retirement_error==gpui::APP_CLOSED && value.info()!!.valid,"Retired dependency identity dirties cache; no freed dependency header is dereferenced on reuse");
    use_transient_dependency=false;app.invalidate()!!;draw(&tree,value)!!;
    repeated=600;app.invalidate()!!;draw(&tree,value)!!;
    check(value.info()!!.skip==views::CacheSkip.QUAD_BUDGET && tree.quads()!!.len>600,"Over-budget drawing stays functional and explicitly bypasses retention");
    repeated=0;deferred_child=true;app.invalidate()!!;draw(&tree,value)!!;
    check(value.info()!!.valid && value.info()!!.skip==views::CacheSkip.NONE,"Deferred descendants retain real source phase order and aggregate independent cached paint pieces");
    uint deferred_renders=counters.renders;uint deferred_paints=counters.paints;ulong deferred_hits=value.info()!!.hits;
    draw(&tree,value)!!;
    check(counters.renders==deferred_renders && counters.paints==deferred_paints && value.info()!!.hits==deferred_hits+1,"Deferred pixel/metadata reuse skips real render/paint callbacks while preserving committed hit output");
    deferred_child=false;queue_effect=true;app.invalidate()!!;draw(&tree,value)!!;
    check(value.info()!!.skip==views::CacheSkip.VOLATILE && app.pending_deferred_count==1,"Queued application effects cannot turn an impure render into a reusable snapshot");
    app.discard_deferred()!!;queue_effect=false;app.invalidate()!!;draw(&tree,value)!!;
    tree.@frame({0,0,90,70},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node root=value.mount(frame,frame.root()!!,wrapper())!!;frame.defer_draw(root,{.priority=1})!!;frame.finish()!!;
    }!!;
    check(value.info()!!.skip==views::CacheSkip.UNSUPPORTED,"New root phase metadata cannot be overwritten by an older cache snapshot");
    views::CachedView volatile_view=cache.cache_clone(erased_view,{true})!!;
    tree.@frame({0,0,90,70},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {(void)volatile_view.mount(frame,frame.root()!!,wrapper())!!;frame.finish()!!;}!!;
    check(!volatile_view.info()!!.valid && volatile_view.info()!!.skip==views::CacheSkip.VOLATILE,"Explicit side-effect opt-out never publishes a reusable snapshot");
    volatile_view.release()!!;value.release()!!;tree.close()!!;cache.close()!!;erased_view.release()!!;erased.close()!!;model.release()!!;store.close()!!;app.close()!!;
}
struct Parent {uint revision;}
views::CachedView* nested_cache;
uint parent_renders;
fn void? render_parent(entity::Context{Parent} model,el::ComposeContext context)
{
    parent_renders++;(void)model.read()!;
    (void)nested_cache.mount(context.frame,context.root()!,wrapper())!;
}
fn void retained_window()
{
    gpui::App app;app.init()!!;
    entity::Store{Model} children;children.init(&app)!!;entity::Entity{Model} child=children.new((Model){})!!;
    entity::Store{Parent} parents;parents.init(&app)!!;entity::Entity{Parent} parent=parents.new((Parent){})!!;
    views::Registry erased;erased.init(&app)!!;
    view::View{Model} child_view=view::clone_entity{Model}(&app,child,&render)!!;
    views::AnyView child_any=view::erase{Model}(&erased,&child_view)!!;
    views::CacheRegistry caches;caches.init(&app)!!;views::CachedView cached=caches.cache_clone(child_any)!!;nested_cache=&cached;
    view::View{Parent} parent_view=view::clone_entity{Parent}(&app,parent,&render_parent)!!;
    views::AnyView parent_any=view::erase{Parent}(&erased,&parent_view)!!;
    ui::windows::Registry windows;windows.init(&app)!!;ui::windows::AnyWindowHandle window=windows.create(&parent_any,{0,0,90,70})!!;
    Trace counters;trace=&counters;parent_renders=0;
    check(window.render()!! && window.info()!!.entity_dependencies==2 && counters.renders==1,"Actual retained Window captures parent and late-rendered child dependencies");
    parent.@update(&app;entity::Context{Parent} context){context.set({1})!!;}!!;
    check(window.render()!! && parent_renders==2 && counters.renders==1 && cached.info()!!.hits==1 && window.info()!!.entity_dependencies==2,"Unrelated parent redraw reuses real nested subtree and restores its reads into original Window capture");
    child.@update(&app;entity::Context{Model} context){context.set({1,false,false,false})!!;}!!;
    check(window.info()!!.dirty && window.render()!! && counters.renders==2,"Restored child read still invalidates the owning retained Window after reuse");
    window.remove()!!;windows.close()!!;cached.release()!!;caches.close()!!;child_any.release()!!;erased.close()!!;
    parent.release()!!;child.release()!!;parents.close()!!;children.close()!!;app.close()!!;
}
fn void run()
{basic();masks_and_controls();dependencies_and_interaction();retained_window();observers();io::printn("V214 copied pixels, global dependencies and observer scopes checked");}
