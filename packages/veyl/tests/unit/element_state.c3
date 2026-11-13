module element_state_checks;
import gpui @public,gpui::entity,gpui::desktop @public,ui,ui::elements @public,ui::animation,ui::view,ui::views @public,ui::windows @public,ui::window_frame;
import platform::desktop @public,platform::wake @public,input,gpu,std::io,libc;
alias host=module gpui::desktop;alias driver=module platform::desktop;alias windows=module ui::windows;
alias el=module ui::elements;
alias entity=module gpui::entity;alias view=module ui::view;alias views=module ui::views;
alias anim=module ui::animation;alias frames=module ui::window_frame;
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
    el::StateKey location=el::@state_here();
    el::StateKey name=el::state_name("five")!!;
    check(!integer.equals(location) && !location.equals(name) && name.equals(el::state_name("five")!!),"Key kinds never collide (pinned ElementId variants)");
    el::StateKey elsewhere=location;elsewhere.location^=1;
    el::StateKey next_line=el::@state_here();
    check(location.valid() && !location.equals(elsewhere) && !location.equals(next_line) && location.equals(location),"Code locations key by path hash and line");
    check(!(el::StateKey){}.equals((el::StateKey){}) && !(el::StateKey){.kind=el::StateKeyKind.CODE_LOCATION}.equals((el::StateKey){.kind=el::StateKeyKind.CODE_LOCATION}),"Invalid keys never compare equal");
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
    el::ElementState{Counter} first,second,third;
    for(uint pass=0;pass<2;pass++)
    {
        tree.@frame({0,0,100,100},root();el::Frame frame)
        {
            el::Node node=frame.root()!!;
            el::ElementState{Counter} keyed=frame.@use_keyed_state(node,el::state_id(1),Counter,(Counter){5})!!;
            el::ElementState{Counter} a=frame.@use_state(node,Counter,(Counter){50})!!;
            el::ElementState{Counter} b=frame.@use_state(node,Counter,(Counter){60})!!;
            if(pass==0){first=keyed;second=a;third=b;}
            else {check(keyed.ref.generation==first.ref.generation && a.ref.generation==second.ref.generation && b.ref.generation==third.ref.generation,"Handles stay stable across frames");}
            keyed.get()!!.value++;
            // Reentrant access to the same (id,type) is rejected (pinned panics).
            frame.@with_element_state(node,el::state_id(1),Counter,(Counter){0};Counter* state,bool fresh)
            {
                check(@fault_is(keyed.get(),el::ELEMENT_STATE_BUSY),"Handle access inside scope is busy");
                bool nested_ran;
                fault nested=@catch(frame.@with_element_state(node,el::state_id(1),Counter,(Counter){0};Counter* inner,bool again){nested_ran=true;});
                check(nested==el::ELEMENT_STATE_BUSY && !nested_ran,"Reentrant with_element_state fails");
            }!!;
            frame.finish()!!;
        }!!;
    }
    check(first.get()!!.value==7 && second.get()!!.value==50 && third.get()!!.value==60,"use_state call sites are distinct and init lazily once");
    check(@fault_is(first.erase().get(Other),el::ELEMENT_STATE_TYPE),"Wrong erased handle type is detected at runtime");
    // Render without the states: they drop and the handle goes stale.
    tree.@frame({0,0,100,100},root();el::Frame frame){(void)frame.root()!!;frame.finish()!!;}!!;
    check(!first.alive() && @fault_is(first.get(),el::STALE_ELEMENT_STATE),"Dropped state invalidates handles");
    tree.close()!!;
    check(@fault_is(second.get(),el::STALE_ELEMENT_STATE) || @fault_is(second.get(),el::TREE_CLOSED),"Closed tree invalidates handles");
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
    // Shrinking a running chain clamps its stage index (pinned re-reads stages).
    anim::Animation[3] long_chain={anim::animation(100),anim::animation(100),anim::animation(100)};
    for(ulong at=5000;at<5600 && (at==5000 || last_stage<2);at+=60)(void)animate_frame(&tree,at,long_chain[..],true,13)!!;
    check(last_stage==2,"Chain reached its third stage");
    anim::Animation[2] short_chain={anim::animation(100),anim::animation(100)};
    (void)animate_frame(&tree,5610,short_chain[..],true,13)!!;
    check(last_stage==1 && last_value>=0 && last_value<=1,"Shrunk chain clamps to its last stage");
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
// Closing the tree must not free a value that is still borrowed or whose
// dispose() is running (reviewer item 1).
el::Tree* closing_tree;fault close_fault,nested_fault;uint closer_drops;bool nested_ran;
fn void? nested_frame(el::Tree* tree){tree.@frame({0,0,100,100},root();el::Frame inner){(void)inner.root()!;nested_ran=true;inner.finish()!;}!;}
// dispose() first tries to run a frame, then to close the tree.
struct Closer { uint value; }
fn void Closer.dispose(&self){closer_drops++;nested_fault=@catch(nested_frame(closing_tree));close_fault=@catch(closing_tree.close());}
fn Counter? failing_init(bool fail){if(fail)return el::INVALID_ELEMENT~;return {3};}
fn void? init_frame(el::Tree* tree,bool fail,bool* fresh_out,uint* value_out)
{
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        frame.@with_element_state(frame.root()!,el::state_id(4),Counter,failing_init(fail)!;Counter* state,bool fresh){*fresh_out=fresh;*value_out=state.value;}!;
        frame.finish()!;
    }!;
}
fn void close_guards()
{
    gpui::App app;app.init(&fake_clock)!!;el::Tree tree;tree.init(&app)!!;closing_tree=&tree;
    fault inside;
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!!;
        frame.@with_element_state(node,el::state_id(1),Counter,(Counter){0};Counter* state,bool fresh)
        {
            frame.finish()!!;
            inside=@catch(tree.close());
            state.value++;
        }!!;
    }!!;
    check(inside==el::FRAME_BUSY,"Tree close inside a state borrow is busy");
    // A frame begun inside a borrow would drop the borrowed value at commit.
    nested_ran=false;disposed=0;
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!!;
        frame.@with_element_state(node,el::state_id(1),Counter,(Counter){0};Counter* state,bool fresh)
        {
            frame.finish()!!;
            inside=@catch(nested_frame(&tree));
            state.value++;
        }!!;
    }!!;
    check(inside==el::FRAME_BUSY && !nested_ran && disposed==0,"Frame begin inside a state borrow is busy");
    // A state-id scope holds the store too.
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!!;
        frame.@with_element_state(node,el::state_id(1),Counter,(Counter){0};Counter* state,bool fresh){}!!;
        frame.@with_state_id(el::state_id(5)){frame.finish()!!;inside=@catch(tree.close());}!!;
    }!!;
    check(inside==el::FRAME_BUSY,"Tree close inside a state-id scope is busy");
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!!;
        el::ElementState{Counter} handle=frame.@use_keyed_state(node,el::state_id(1),Counter,(Counter){0})!!;
        check(handle.get()!!.value==2,"Borrows survived the refused close and frame");
        frame.@with_element_state(node,el::state_id(2),Closer,(Closer){0};Closer* state,bool fresh){}!!;
        frame.finish()!!;
    }!!;
    // The next frame drops Closer; its dispose() tries to close the tree.
    close_fault={};nested_fault={};closer_drops=0;nested_ran=false;
    tree.@frame({0,0,100,100},root();el::Frame frame){(void)frame.root()!!;frame.finish()!!;}!!;
    check(closer_drops==1 && nested_fault==el::FRAME_BUSY && !nested_ran,"Frame begin from a dispose during commit is busy");
    check(close_fault==el::FRAME_BUSY,"Tree close from a dispose during commit is busy");
    // Init that faults leaves no zeroed state behind and runs no dispose().
    disposed=0;bool fresh;uint value;
    check(@catch(init_frame(&tree,true,&fresh,&value))==el::INVALID_ELEMENT,"Init fault propagates");
    init_frame(&tree,false,&fresh,&value)!!;
    check(fresh && value==3 && disposed==0,"Failed init is retried fresh without disposing zeros");
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!!;
        check(@catch(frame.@use_keyed_state(node,el::state_id(6),Counter,failing_init(true)))==el::INVALID_ELEMENT,"Keyed init fault propagates");
        el::ElementState{Counter} handle=frame.@use_keyed_state(node,el::state_id(6),Counter,(Counter){9})!!;
        check(handle.get()!!.value==9 && disposed==0,"Keyed failed init is retried fresh");
        frame.@with_element_state(node,el::state_id(3),Closer,(Closer){0};Closer* state,bool fresh2){}!!;
        frame.finish()!!;
    }!!;
    close_fault={};nested_fault={};closer_drops=0;nested_ran=false;
    tree.close()!!;
    check(closer_drops==1 && nested_fault==el::FRAME_BUSY && !nested_ran,"Frame begin from a dispose during close is busy");
    check(close_fault==el::FRAME_BUSY,"Tree close from a dispose during close is busy");
    app.close()!!;
}
struct Wide @align(32) { int value; }
fn void? nest_state_ids(el::Frame frame,el::Node node,uint depth,uint* reached)
{
    if(!depth)return;
    frame.@with_state_id(el::state_id(depth)){*reached+=1;nest_state_ids(frame,node,depth-1,reached)!;}!;
}
fn void limits()
{
    gpui::App app;app.init(&fake_clock)!!;el::Tree tree;tree.init(&app)!!;
    tree.@frame({0,0,100,100},root();el::Frame frame)
    {
        el::Node node=frame.root()!!;
        for(uint i=0;i<el::ELEMENT_STATE_LIMIT;i++)
        {frame.@with_element_state(node,el::state_id(i),Other,(Other){i};Other* state,bool fresh){}!!;}
        check(@catch(frame.@with_element_state(node,el::state_id(9999),Other,(Other){0};Other* state,bool fresh){})==el::CAPACITY,"State 257 is refused with CAPACITY");
        uint reached;
        check(!@catch(nest_state_ids(frame,node,el::STATE_ID_DEPTH,&reached)) && reached==el::STATE_ID_DEPTH,"Eight nested state ids fit");
        reached=0;
        check(@catch(nest_state_ids(frame,node,el::STATE_ID_DEPTH+1,&reached))==el::CAPACITY && reached==el::STATE_ID_DEPTH,"Ninth nested state id is refused with CAPACITY");
        check(@catch(frame.@with_element_state(node,el::state_id(1),Wide,(Wide){0};Wide* state,bool fresh){})==el::INVALID_STATE_KEY,"Over-aligned state type is refused");
        frame.finish()!!;
    }!!;
    tree.close()!!;app.close()!!;
}
// A running animation inside a cached view must keep re-rendering it (pinned
// request_animation_frame notifies the current view; reviewer item 2).
uint cached_animation_renders;
fn void? render_cached_animation(entity::Context{Model} model,el::ComposeContext context)
{
    cached_animation_renders++;
    anim::Animation[1] stages={anim::animation(100)};
    (void)context.frame.with_animation(context.root()!,el::state_id(41),el::box((el::Key)3,20).width(el::px(40)),stages[0],&width_animator)!;
}
fn void cached_animation()
{
    fake_now=7000;cached_animation_renders=0;
    gpui::App app;app.init(&fake_clock)!!;entity::Store{Model} models;models.init(&app)!!;entity::Entity{Model} model=models.new({})!!;
    view::View{Model} typed=view::clone_entity{Model}(&app,model,&render_cached_animation)!!;views::Registry erased;erased.init(&app)!!;views::AnyView erased_view=view::erase{Model}(&erased,&typed)!!;
    views::CacheRegistry cache;cache.init(&app)!!;views::CachedView cached=cache.cache_clone(erased_view)!!;el::Tree tree;tree.init(&app)!!;
    float[4] values;
    for(uint turn=0;turn<4;turn++)
    {
        fake_now=7000+(ulong)turn*40;
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {(void)cached.mount(frame,frame.root()!!,el::box((el::Key)2,30).width(el::px(50)).column(0,0))!!;frame.finish()!!;}!!;
        values[turn]=last_value;
    }
    check(cached_animation_renders==4 && near(values[1],0.4f) && near(values[2],0.8f) && near(values[3],1),"Running animation re-renders its cached view each frame");
    ulong hits=cached.info()!!.hits;
    for(uint turn=0;turn<3;turn++)
    {
        fake_now=7400+(ulong)turn*100;
        tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {(void)cached.mount(frame,frame.root()!!,el::box((el::Key)2,30).width(el::px(50)).column(0,0))!!;frame.finish()!!;}!!;
    }
    check(cached.info()!!.hits>hits && cached_animation_renders<7 && !tree.animation_frame_request()!!.requested,"Completed animation lets the cached view hit again");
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
// Refresh policy: scheduling failure retries, sooner requests replace a later
// pending refresh, extra renders keep one pending, removal while WAITING.
struct Dummy { uint id; }
fn void? noop_frame(frames::View{Dummy} capture,windows::Context window,gpui::FrameTick tick){}
uint policy_fps;
fn void? render_policy(entity::Context{Model} model,el::ComposeContext context)
{
    window_renders++;
    anim::Animation stage=anim::animation(5000);
    if(policy_fps)stage=stage.with_max_fps(policy_fps);
    (void)context.frame.with_animation(context.root()!,el::state_id(32),el::box((el::Key)3,20).width(el::px(40)),stage,&width_animator)!;
}
fn void window_refresh_policy()
{
    fake_now=9000;window_renders=0;policy_fps=1;
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init(&fake_clock)!!;
    entity::Store{Model} models;models.init(app)!!;entity::Entity{Model} model=models.new({})!!;
    views::Registry erased;erased.init(app)!!;host::Host desktop;Terminal terminal;
    host::init_driver(&desktop,app,{&terminal,&open_target,&close_target,&poll_target,&draw_target,&key_target,&text_target,null,null})!!;
    view::View{Model} typed=view::clone_entity{Model}(app,model,&render_policy)!!;
    views::AnyView root=view::erase_clone{Model}(&erased,typed)!!;
    windows::AnyWindowHandle window=desktop.open(&root,"policy",100,80)!!;
    root.dispose();typed.release()!!;
    windows::NextFrameHandle[windows::NEXT_FRAME_LIMIT] fillers;
    foreach(&handle:fillers)*handle=frames::schedule{Dummy}(window.frame_scheduler()!!,{},&noop_frame,60000)!!;
    fault failed=@catch(desktop.draw());
    check(!failed && window_renders==1,"Full frame slots do not fail the draw");
    // Fillers also hold every App timer: no retry timer, and no immediate wake.
    (void)app.flush()!!;
    check(app.wait_ms()!!>16,"Failed refresh scheduling does not wake the App at once");
    (void)desktop.draw()!!;
    check(window_renders==1,"Retry does not spin a render every host turn");
    fillers[0].cancel()!!;
    check(app.wait_ms()!!==0,"A freed frame slot wakes the starved animation");
    for(uint i=1;i<windows::NEXT_FRAME_LIMIT;i++)fillers[i].cancel()!!;
    (void)app.flush()!!;(void)desktop.draw()!!;
    check(window_renders==2 && app.wait_ms()!!>500,"Retry schedules the throttled refresh");
    policy_fps=0;window.refresh()!!;(void)desktop.draw()!!;
    check(window_renders==3 && app.wait_ms()!!<=16,"Sooner request replaces a later pending refresh");
    for(uint i=0;i<2;i++){window.refresh()!!;(void)desktop.draw()!!;}
    check(window_renders==5,"Extra renders ran");
    for(uint i=0;i<windows::NEXT_FRAME_LIMIT-1;i++)fillers[i]=frames::schedule{Dummy}(window.frame_scheduler()!!,{},&noop_frame,60000)!!;
    check(@catch(frames::schedule{Dummy}(window.frame_scheduler()!!,{},&noop_frame,60000))==gpui::CAPACITY,"Extra renders keep exactly one pending refresh");
    for(uint i=0;i<windows::NEXT_FRAME_LIMIT-1;i++)fillers[i].cancel()!!;
    window.remove()!!;
    fake_now+=100;(void)app.flush()!!;(void)desktop.draw()!!;
    check(app.wait_ms()!!==uint::max && !app.needs_work()!!,"Removed window leaves no pending animation refresh");
    desktop.close()!!;erased.close()!!;model.release()!!;models.close()!!;app.close()!!;
}
fn void run()
{
    persistence();identities();handles();close_guards();limits();animations();cache_reuse();cached_animation();window_animation();window_refresh_policy();
    io::printn("element state checks passed");
}
