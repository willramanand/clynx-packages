module element_state_checks;
import gpui @public,gpui::entity,gpui::desktop @public,ui,ui::elements @public,ui::animation,ui::view,ui::views @public,ui::windows @public;
import platform::desktop @public,platform::wake @public,input,gpu,std::io,libc;
alias host=module gpui::desktop;alias driver=module platform::desktop;alias windows=module ui::windows;
alias el=module ui::elements;
alias entity=module gpui::entity;alias view=module ui::view;alias views=module ui::views;
alias anim=module ui::animation;
fn void check(bool yes,String message){if(!yes){io::eprintfn("ELEMENT STATE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
uint disposed;
struct Counter { uint value; }
fn void Counter.dispose(&self){disposed++;}
struct Other { ulong value; }
ulong fake_now=1000;
fn ulong fake_clock()=>fake_now;
fn el::Element root()=>el::box((el::Key)1,100).column(0,0);
fn el::Element child(el::Key key)=>el::box(key,10).column(0,0);
// Runs one committed frame whose body touches `counter` state under `key` at
// the node `which` (0 root, 1 child 2) when `touch` is set.
fn bool? touch_frame(el::Tree* tree,bool touch,el::StateKey key,uint which=0)
{
    bool was_fresh;
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!;
        el::Node other=frame.add(node,child((el::Key)2))!;
        if(which==1)node=other;
        if(touch)
        {
            frame.@with_element_state(node,key,Counter,(Counter){7};Counter* state,bool fresh)
            {was_fresh=fresh;state.value++;}!;
        }
        frame.finish()!;
    }!;
    return was_fresh;
}
fn uint? counter_value(el::Tree* tree,el::StateKey key,uint which=0)
{
    uint value;
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!;
        el::Node other=frame.add(node,child((el::Key)2))!;
        if(which==1)node=other;
        frame.@with_element_state(node,key,Counter,(Counter){0};Counter* state,bool fresh){value=state.value;}!;
        frame.finish()!;
    }!;
    return value;
}
fn void persistence()
{
    gpui::App app;app.init(&fake_clock)!!;el::Tree tree;tree.init(&app)!!;
    disposed=0;
    el::StateKey key=el::state_id(9);
    check(touch_frame(&tree,true,key)!!,"First access sees no prior state");
    check(!touch_frame(&tree,true,key)!!,"Second frame carries state");
    check(!touch_frame(&tree,true,key)!!,"Third frame still carries state");
    check(counter_value(&tree,key)!!==10,"Lazy init ran once and mutations persisted across frames");
    check(disposed==0,"Accessed state is never dropped");
    // A committed frame that does not access the state drops it (pinned finish).
    (void)touch_frame(&tree,false,key)!!;
    check(disposed==1,"Unrendered state drops at the committing frame");
    check(touch_frame(&tree,true,key)!!,"Dropped state re-initializes fresh");
    check(counter_value(&tree,key)!!==8,"Re-initialized state starts from init");
    // An aborted frame neither drops nor commits a retention decision.
    tree.@frame({0,0,100,100},root();el::Frame frame){(void)frame.root()!!;}!!;
    check(disposed==1,"Aborted frame drops nothing");
    check(counter_value(&tree,key)!!==8,"State survives an aborted frame");
    tree.close()!!;
    check(disposed==2,"Tree close releases remaining state");
    app.close()!!;
}
fn void identities()
{
    gpui::App app;app.init(&fake_clock)!!;el::Tree tree;tree.init(&app)!!;
    el::StateKey integer=el::state_id(5);
    el::StateKey location={.kind=el::StateKeyKind.CODE_LOCATION,.value=5,.file="x.c3"};
    el::StateKey name=el::state_name("five")!!;
    check(!integer.equals(location) && !location.equals(name) && name.equals(el::state_name("five")!!),"Key kinds never collide (pinned ElementId variants)");
    check(@fault_is(el::state_name(""),el::INVALID_STATE_KEY) && @fault_is(el::state_name("0123456789012345678901234567890123"),el::INVALID_STATE_KEY),"Name bounds are checked");
    uint fresh_count;
    for(uint pass=0;pass<2;pass++)
    {
        tree.@frame({0,0,100,100},root();el::Frame frame)
        {
            el::Node node=frame.root()!!;el::Node other=frame.add(node,child((el::Key)2))!!;
            el::StateKey[3] keys={integer,location,name};
            foreach(key:keys)
            {
                frame.@with_element_state(node,key,Counter,(Counter){0};Counter* state,bool fresh){if(fresh)fresh_count++;state.value++;}!!;
            }
            frame.@with_element_state(other,integer,Counter,(Counter){0};Counter* state,bool fresh){if(fresh)fresh_count++;state.value+=10;}!!;
            frame.@with_state_id(el::state_id(77))
            {
                frame.@with_element_state(node,integer,Counter,(Counter){0};Counter* state,bool fresh){if(fresh)fresh_count++;state.value+=100;}!!;
            }!!;
            // Same global id, different type: pinned keys by (GlobalElementId, TypeId).
            frame.@with_element_state(node,integer,Other,(Other){40};Other* state,bool fresh){if(fresh)fresh_count++;state.value++;}!!;
            if(pass==1)
            {
                frame.@with_element_state(node,integer,Counter,(Counter){0};Counter* state,bool fresh){check(!fresh && state.value==2,"Integer key kept its own state");}!!;
                frame.@with_element_state(node,location,Counter,(Counter){0};Counter* state,bool fresh){check(!fresh && state.value==2,"Code location key kept its own state");}!!;
                frame.@with_element_state(other,integer,Counter,(Counter){0};Counter* state,bool fresh){check(!fresh && state.value==20,"Node path separates equal keys");}!!;
                frame.@with_element_state(node,integer,Other,(Other){0};Other* state,bool fresh){check(!fresh && state.value==42,"Other type coexists at the same id");}!!;
            }
            frame.finish()!!;
        }!!;
    }
    check(fresh_count==6,"Six distinct (id,type) states were created once");
    // Optional state: NONE id stores nothing.
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!!;
        bool ran;
        frame.@with_optional_element_state(node,(el::StateKey){},Counter,(Counter){3};Counter* state,bool fresh){ran=true;check(state==null && !fresh,"No id yields no state");}!!;
        frame.@with_optional_element_state(node,integer,Counter,(Counter){3};Counter* state,bool fresh){check(state!=null && !fresh && state.value==2,"Some id reaches stored state");}!!;
        check(ran,"Optional body ran");
        frame.finish()!!;
    }!!;
    tree.close()!!;app.close()!!;
}
fn void handles()
{
    gpui::App app;app.init(&fake_clock)!!;el::Tree tree;tree.init(&app)!!;
    el::ElementState first,second,third;
    for(uint pass=0;pass<2;pass++)
    {
        tree.@frame({0,0,100,100},root();el::Frame frame)
        {
            el::Node node=frame.root()!!;
            el::ElementState keyed=frame.@use_keyed_state(node,el::state_id(1),Counter,(Counter){5})!!;
            el::ElementState a=frame.@use_state(node,Counter,(Counter){50})!!;
            el::ElementState b=frame.@use_state(node,Counter,(Counter){60})!!;
            if(pass==0){first=keyed;second=a;third=b;}
            else {check(keyed.generation==first.generation && a.generation==second.generation && b.generation==third.generation,"Handles stay stable across frames");}
            keyed.get(Counter)!!.value++;
            // Reentrant access to the same (id,type) is rejected (pinned panics).
            frame.@with_element_state(node,el::state_id(1),Counter,(Counter){0};Counter* state,bool fresh)
            {
                check(@fault_is(keyed.get(Counter),el::ELEMENT_STATE_BUSY),"Handle access inside scope is busy");
                bool nested_ran;
                fault nested=@catch(frame.@with_element_state(node,el::state_id(1),Counter,(Counter){0};Counter* inner,bool again){nested_ran=true;});
                check(nested==el::ELEMENT_STATE_BUSY && !nested_ran,"Reentrant with_element_state fails");
            }!!;
            frame.finish()!!;
        }!!;
    }
    check(first.get(Counter)!!.value==7 && second.get(Counter)!!.value==50 && third.get(Counter)!!.value==60,"use_state call sites are distinct and init lazily once");
    check(@fault_is(first.get(Other),el::ELEMENT_STATE_TYPE),"Wrong handle type is detected at runtime");
    // Render without the states: they drop and the handle goes stale.
    tree.@frame({0,0,100,100},root();el::Frame frame){(void)frame.root()!!;frame.finish()!!;}!!;
    check(!first.alive() && @fault_is(first.get(Counter),el::STALE_ELEMENT_STATE),"Dropped state invalidates handles");
    tree.close()!!;
    check(@fault_is(second.get(Counter),el::STALE_ELEMENT_STATE) || @fault_is(second.get(Counter),el::TREE_CLOSED),"Closed tree invalidates handles");
    app.close()!!;
}
float last_value;uint last_stage;
fn el::Element? width_animator(el::Element element,float value,void* context){last_value=value;return element;}
fn el::Element? staged_animator(el::Element element,uint stage,float value,void* context){last_stage=stage;last_value=value;return element;}
fn anim::Sample? animate_frame(el::Tree* tree,ulong now,anim::Animation[] stages,bool render=true,ulong id=3)
{
    fake_now=now;anim::Sample sample;
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!;
        if(render)
        {
            if(stages.len==1){(void)frame.with_animation(node,el::state_id(id),child((el::Key)4),stages[0],&width_animator)!;}
            else {(void)frame.with_animations(node,el::state_id(id),child((el::Key)4),stages,&staged_animator)!;}
        }
        frame.finish()!;
    }!;
    return sample;
}
fn bool near(float a,float b)=>a-b<0.0001f && b-a<0.0001f;
fn void animations()
{
    fake_now=1000;
    gpui::App app;app.init(&fake_clock)!!;el::Tree tree;tree.init(&app)!!;
    anim::Animation[1] once={anim::animation(100)};
    (void)animate_frame(&tree,1000,once[..])!!;
    check(near(last_value,0) && tree.animation_frame_request()!!.requested,"Fresh animation starts at zero and requests a frame");
    (void)animate_frame(&tree,1050,once[..])!!;
    check(near(last_value,0.5f),"State keeps the start across frames");
    (void)animate_frame(&tree,1150,once[..])!!;
    check(near(last_value,1) && !tree.animation_frame_request()!!.requested,"Completed oneshot holds its end value and stops requesting frames");
    (void)animate_frame(&tree,1200,once[..])!!;
    check(near(last_value,1),"Completed animation stays complete");
    // Unrendered frame drops the animation state; the next render restarts.
    (void)animate_frame(&tree,1300,once[..],false)!!;
    check(!tree.animation_frame_request()!!.requested,"No animation, no frame request");
    (void)animate_frame(&tree,1400,once[..])!!;
    check(near(last_value,0),"Dropped animation restarts from zero");
    anim::Animation[1] looping={anim::animation(100).repeat()};
    
    (void)animate_frame(&tree,2000,looping[..],true,10)!!;
    (void)animate_frame(&tree,2150,looping[..],true,10)!!;
    check(near(last_value,0.5f) && tree.animation_frame_request()!!.requested,"Repeating animation wraps and keeps requesting frames");
    (void)animate_frame(&tree,2425,looping[..],true,10)!!;
    check(near(last_value,0.25f),"Repeat continues past several periods");
    anim::Animation[2] chain={anim::animation(100),anim::animation(200).with_easing(anim::quadratic())!!};
    
    (void)animate_frame(&tree,3000,chain[..],true,11)!!;
    check(last_stage==0 && near(last_value,0),"Chain starts at stage zero");
    (void)animate_frame(&tree,3150,chain[..],true,11)!!;
    check(last_stage==0 && near(last_value,1),"Overrun completes stage zero then advances");
    (void)animate_frame(&tree,3250,chain[..],true,11)!!;
    check(last_stage==1 && near(last_value,0.25f),"Second stage restarts its clock with its easing");
    (void)animate_frame(&tree,3500,chain[..],true,11)!!;
    check(last_stage==1 && near(last_value,1) && !tree.animation_frame_request()!!.requested,"Chain completes on its final stage");
    anim::Animation[1] throttled={anim::animation(1000).with_max_fps(10)};
    
    (void)animate_frame(&tree,4000,throttled[..],true,12)!!;
    check(tree.animation_frame_request()!!.wait_ms==100,"max_fps becomes the requested frame delay");
    app.frame_scheduler()!!.set_reduce_motion(true)!!;
    (void)animate_frame(&tree,4010,throttled[..],true,12)!!;
    check(near(last_value,1) && !tree.animation_frame_request()!!.requested,"Reduced motion renders the final value statically");
    tree.close()!!;app.close()!!;
}
struct Model { uint value; }
uint renders;
fn void? render_cached(entity::Context{Model} model,el::ComposeContext context)
{
    renders++;
    el::Node root=context.root()!;
    context.frame.@with_element_state(root,el::state_id(21),Counter,(Counter){0};Counter* state,bool fresh){state.value++;}!;
    (void)context.add(el::box((el::Key)3,20).width(el::px(40)).bg(ui::rgb(0xff0000)))!;
}
// Pinned reuse_prepaint/reuse_paint carry accessed states of cached views.
fn void cache_reuse()
{
    disposed=0;
    gpui::App app;app.init(&fake_clock)!!;entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render_cached)!!;views::Registry erased;erased.init(&app)!!;views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;views::CachedView cached=cache.cache_clone(erased_view)!!;el::Tree tree;tree.init(&app)!!;renders=0;
    for(uint turn=0;turn<4;turn++)
    {
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {(void)cached.mount(frame,frame.root()!!,el::box((el::Key)2,30).width(el::px(50)).column(0,0))!!;frame.finish()!!;}!!;
    }
    check(cached.info()!!.hits>=2 && renders<4,"Cache hits skip the view render");
    check(disposed==0,"Cached subtree keeps element state its skipped render did not touch");
    tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame){frame.finish()!!;}!!;
    check(disposed==1,"Unmounted cached view drops its element state");
    tree.close()!!;cached.release()!!;cache.close()!!;erased_view.release()!!;erased.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
// Window host: a running animation keeps exactly one refresh pending and stops
// once the animation completes (pinned request_animation_frame per frame).
struct Terminal {uint draws;}
fn void*? open_target(void* user,String title,uint width,uint height)=>user;
fn void close_target(void* user,void* pointer){}
fn bool? poll_target(void* user,void* pointer,input::Batch* output,bool wait,uint timeout,wake::Signal signal){*output={.size={100,80}};return true;}
fn bool? draw_target(void* user,void* pointer,gpu::Quad[] quads,char[] text,char[] images){Terminal* target=pointer;target.draws++;return true;}
fn void? key_target(void* user,void* pointer,input::KeyTicket ticket,bool consumed){}
fn bool? text_target(void* user,void* pointer,input::TextInput settings)=>false;
uint window_renders;
fn void? render_animated(entity::Context{Model} model,el::ComposeContext context)
{
    window_renders++;
    anim::Animation[1] stages={anim::animation(48)};
    (void)context.frame.with_animation(context.root()!,el::state_id(31),el::box((el::Key)3,20).width(el::px(40)).bg(ui::rgb(0xff0000)),stages[0],&width_animator)!;
}
fn void window_animation()
{
    fake_now=5000;window_renders=0;
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init(&fake_clock)!!;
    entity::Store{Model} models;models.init(app)!!;entity::Entity{Model} model=models.new({})!!;
    views::Registry erased;erased.init(app)!!;host::Host desktop;Terminal terminal;
    host::init_driver(&desktop,app,{&terminal,&open_target,&close_target,&poll_target,&draw_target,&key_target,&text_target,null,null})!!;
    view::View{Model} typed=view::clone_entity{Model}(app,model,&render_animated)!!;
    views::AnyView root=view::erase_clone{Model}(&erased,typed)!!;
    windows::AnyWindowHandle window=desktop.open(&root,"animation",100,80)!!;
    root.dispose();typed.release()!!;
    check(desktop.draw()!!==1 && window_renders==1 && near(last_value,0),"First window frame starts the animation");
    check(app.wait_ms()!!<=16,"Running animation schedules a refresh");
    uint frames=1;
    for(uint step=0;step<10 && app.wait_ms()!!!=uint::max;step++)
    {
        fake_now+=16;(void)app.flush()!!;(void)desktop.draw()!!;frames++;
    }
    check(near(last_value,1) && window_renders>=4,"Scheduled refreshes advance the animation to completion");
    check(app.wait_ms()!!==uint::max && !app.needs_work()!!,"Completed animation leaves no pending frame");
    uint settled=window_renders;fake_now+=100;(void)app.flush()!!;(void)desktop.draw()!!;
    check(window_renders==settled,"No render after completion without invalidation");
    window.remove()!!;desktop.close()!!;erased.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
fn void run()
{
    persistence();identities();handles();animations();cache_reuse();window_animation();
    io::printn("element state checks passed");
}
