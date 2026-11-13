module container_query_checks;
import gpui,ui,ui::elements,ui::container_query,ui::dynamic,ownership,std::io,std::math,libc;
import ui::views,ui::view,gpui::entity;
alias el=module ui::elements;
alias query=module ui::container_query;
excuse { QUERY_FAILED }
struct Trace {uint calls,drops;el::ContainerQueryContext saved;el::Frame frame;el::Node outside;bool checked;}
struct Capture {Trace* trace;bool fail,nested,live;}
fn void Capture.dispose(&self){if(self.live)self.trace.drops++;*self={};}
fn void check(bool yes,String message){if(!yes){io::eprintfn("CONTAINER QUERY CHECK FAILED: %s",message);libc::exit(1);}}
fn void near(float a,float b,String message){check(math::abs(a-b)<0.01f,message);}
macro bool @fault_is(#expression,fault expected){if(catch err=#expression)return err==expected;return false;}
fn void? render(Capture* value,el::ContainerQueryContext context)
{
    Trace* t=value.trace;t.calls++;t.saved=context;ui::Rect bounds=context.bounds()!;
    check(@fault_is(t.frame.layout(),el::WRONG_PHASE),"callback rejects layout reentry");
    context.@children(;el::ComposeContext builder)
    {
        check(@fault_is(t.frame.add(t.outside,el::box((el::Key)40,1)),el::WRONG_PHASE),"builder rejects mutation outside assigned subtree");
        check(@fault_is(context.bounds(),el::STALE_CUSTOM_SCOPE),"callback scope unavailable while child builder active");
        if(value.nested)
        {
            Capture child={t,false,false,true};
            (void)query::adopt{Capture}(builder.frame,builder.root()!,el::container_query((el::Key)3).width(el::percent(0.5f)),&child,&render)!;
        }
        else
        {
            (void)builder.add(el::box((el::Key)(bounds.width<100 ? 4 : 5),12).width(el::percent(1)).column(0,0).bg(ui::rgb(0x224466)).label("query content exceeds narrow allocation",1,ui::rgb(0xffffff)))!;
        }
        if(value.fail)return QUERY_FAILED~;
    }!;
    t.checked=true;
}
fn void responsive(gpui::App* app)
{
    el::Tree tree;tree.init(app)!!;defer tree.close()!!;Trace trace;
    el::ElementId old;
    for(uint pass=0;pass<3;pass++)
    {
        float width=pass==1 ? 160 : 80;
        tree.@frame({10,20,width,50},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            trace.frame=frame;trace.outside=frame.root()!!;Capture value={&trace,false,false,true};
            el::Node node=query::adopt{Capture}(frame,frame.root()!!,el::container_query((el::Key)2).height(el::px(30)),&value,&render)!!;
            check(!value.live && @fault_is(frame.add(node,el::box((el::Key)9,1)),el::WRONG_PHASE),"adopt clears capture and query content cannot be attached early");
            el::Node sibling=frame.add(frame.root()!!,el::box((el::Key)8,10))!!;
            check(trace.calls==pass,"query callback deferred until allocation");
            frame.layout()!!;
            near(frame.bounds(node)!!.width,width,"query gets parent allocation");near(frame.bounds(node)!!.height,30,"child cannot change query height");
            near(frame.bounds(sibling)!!.y,50,"query child does not change sibling allocation");
            check(trace.calls==pass,"provisional layout does not consume one-shot query callback");
            frame.prepaint()!!;
            el::Node child={frame,tree.state.nodes[node.index].first_child-1};
            near(frame.bounds(child)!!.x,10,"independent root uses assigned origin");near(frame.bounds(child)!!.width,width,"child root receives assigned definite width");near(frame.bounds(child)!!.height,12,"authored child root height retained");
            check(trace.calls==pass+1 && trace.checked,"one post allocation build per frame");
            check(@fault_is(trace.saved.bounds(),el::STALE_CUSTOM_SCOPE),"copied callback scope expires immediately");
            frame.paint()!!;frame.commit()!!;
        }!!;
        el::Key[3] path={(el::Key)1,(el::Key)2,(el::Key)(width<100 ? 4 : 5)};
        el::ElementId current=tree.find(path[..])!!;
        if(pass==2)check(!current.equals(old),"unmounted narrow child receives new generation on return");
        if(!pass)old=current;
    }
    check(trace.drops==3,"one owned capture drop per committed query");
    uint quads=(uint)tree.quads()!!.len;
    tree.@frame({0,0,90,50},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        trace.frame=frame;trace.outside=frame.root()!!;Capture value={&trace,true,false,true};
        (void)query::adopt{Capture}(frame,frame.root()!!,el::container_query((el::Key)2),&value,&render)!!;
        frame.layout()!!;check(@fault_is(frame.prepaint(),QUERY_FAILED),"query builder failure propagates");
        check(@fault_is(frame.finish(),el::CUSTOM_FAILED),"failed callback poisons later frame publication");
    }!!;
    check(tree.quads()!!.len==quads && trace.drops==4,"failure keeps prior scene and drops capture once");
}
fn void prepared_and_nested(gpui::App* app)
{
    el::Tree tree;tree.init(app)!!;defer tree.close()!!;ui::dynamic::Registry registry;registry.init(app)!!;defer registry.close()!!;
    Trace trace;Capture source={&trace,false,true,true};
    el::Element description=el::container_query((el::Key)2).width(el::px(140)).height(el::px(40));
    ui::dynamic::AnyElement prepared=query::prepare{Capture}(&registry,description,&source,&render)!!;
    check(!source.live,"prepared query explicitly adopts capture");description.width_size=el::px(999);
    ui::dynamic::AnyElement copied=prepared;
    tree.@frame({0,0,200,80},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        trace.frame=frame;trace.outside=frame.root()!!;
        el::Node node=prepared.attach(frame,frame.root()!!)!!;frame.layout()!!;frame.prepaint()!!;
        near(frame.bounds(node)!!.width,140,"erased query descriptor is copied at prepare");
        el::Node inner={frame,tree.state.nodes[node.index].first_child-1};
        near(frame.bounds(inner)!!.width,70,"nested query uses independently assigned size");
        check(trace.calls==2,"nested post-layout builders run in order");frame.paint()!!;frame.commit()!!;
    }!!;
    check(@fault_is(copied.info(),ownership::STALE_HANDLE) && trace.drops==2,"erased attach consumes lease and nested owned payloads release");
}
Trace* cache_trace;
struct Model {uint value;}
fn void? render_cached(gpui::entity::Context{Model} model,el::ComposeContext builder)
{
    (void)model.read()!;Capture value={cache_trace,false,false,true};
    (void)query::adopt{Capture}(builder.frame,builder.root()!,el::container_query((el::Key)3),&value,&render)!;
}
// This test's lexical frame scope keeps the pointed-to checked cache owner live.
struct CacheMount {ui::views::CachedView* value;Trace* trace;}
fn void? mount_cached(CacheMount* value,el::ContainerQueryContext context)
{
    value.trace.calls++;
    context.@children(;el::ComposeContext builder)
    {(void)value.value.mount(builder.frame,builder.root()!,el::box((el::Key)9,30).width(el::px(140)).column(0,0))!;}!;
}
fn void cache_bypass(gpui::App* app)
{
    gpui::entity::Store{Model} store;store.init(app)!!;defer store.close()!!;
    gpui::entity::Entity{Model} model=store.new((Model){})!!;defer model.release()!!;
    ui::view::View{Model} typed=ui::view::clone_entity{Model}(app,model,&render_cached)!!;
    ui::views::Registry registry;registry.init(app)!!;defer registry.close()!!;
    ui::views::AnyView erased=ui::view::erase{Model}(&registry,&typed)!!;defer erased.release()!!;
    ui::views::CacheRegistry cache;cache.init(app)!!;defer cache.close()!!;
    ui::views::CachedView cached=cache.cache_clone(erased)!!;defer cached.release()!!;
    el::Tree tree;tree.init(app)!!;defer tree.close()!!;Trace trace;cache_trace=&trace;
    for(uint pass=0;pass<2;pass++)
    {
        tree.@frame({0,0,180,70},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            trace.frame=frame;trace.outside=frame.root()!!;
            (void)cached.mount(frame,frame.root()!!,el::box((el::Key)2,50).width(el::px(160)).column(0,0))!!;
            frame.finish()!!;
        }!!;
    }
    check(trace.calls==2 && trace.drops==2 && cached.info()!!.hits==0 && cached.info()!!.skip==ui::views::CacheSkip.UNSUPPORTED,"query cache bypass reruns scoped callback and never retains opaque capture");
    ui::views::CachedView mounted=cache.cache_clone(erased)!!;defer mounted.release()!!;
    tree.@frame({0,0,180,70},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        trace.frame=frame;trace.outside=frame.root()!!;
        (void)query::add{CacheMount}(frame,frame.root()!!,el::container_query((el::Key)2),(CacheMount){&mounted,&trace},&mount_cached)!!;
        frame.finish()!!;
    }!!;
    check(trace.calls==4 && mounted.info()!!.renders==1,"finite final-prepaint loop resolves query-mounted cache and its nested query");
    cache_trace=null;
}
fn void? invalid_roots(uint* count,el::ContainerQueryContext context)
{
    context.@children(;el::ComposeContext builder)
    {for(uint i=0;i < *count;i++)(void)builder.add(el::box((el::Key)(i+3),10))!;}!;
}
fn void invalid_builder(gpui::App* app)
{
    el::Tree tree;tree.init(app)!!;defer tree.close()!!;
    for(uint count=0;count<=2;count+=2)
    {
        tree.@frame({0,0,120,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            (void)query::add{uint}(frame,frame.root()!!,el::container_query((el::Key)2),count,&invalid_roots)!!;
            frame.layout()!!;check(@fault_is(frame.prepaint(),el::CUSTOM_INVALID),"query requires exactly one independently laid out content root");
            check(@fault_is(frame.finish(),el::CUSTOM_FAILED),"invalid content root count blocks publication");
        }!!;
    }
}
fn void virtual_final_allocation(gpui::App* app)
{
    el::ScrollRegistry registry;registry.init(app)!!;defer registry.close()!!;
    el::ScrollHandle scroll=registry.create()!!;defer scroll.release()!!;Trace trace;
    el::Tree tree;tree.init(app)!!;defer tree.close()!!;
    tree.@frame({0,0,80,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        trace.frame=frame;trace.outside=frame.root()!!;
        el::Node list=frame.measured_uniform_list(frame.root()!!,el::box((el::Key)2,40),{2,0,0,false},scroll)!!;
        frame.layout()!!;
        // A legitimate owner sizing pass can change the allocation before row
        // reconciliation; the FnOnce must observe only the final 160px width.
        tree.state.nodes[0].bounds.width=160;tree.state.phase=el::Phase.BUILD;frame.layout()!!;
        frame.@measured_uniform_rows(list;el::Frame target,uint index,el::Node row)
        {
            Capture value={&trace,false,false,true};
            (void)query::adopt{Capture}(target,row,el::container_query((el::Key)3).height(el::px(20)),&value,&render)!!;
        }!!;
        check(trace.calls==0,"natural/sample/list reconciliation passes never invoke query callbacks");
        frame.prepaint()!!;
        check(trace.calls==2,"each visible row invokes its query once at final prepaint");
        el::Key[5] path={(el::Key)1,(el::Key)2,(el::Key)1,(el::Key)3,(el::Key)5};
        bool wide=false;foreach(node:tree.state.nodes[:tree.state.node_count])if(node.path.depth==5 && node.path.keys[4]==path[4]){near(node.bounds.width,160,"row query receives final reconciled width");wide=true;}
        check(wide,"final width chooses wide query branch after provisional narrow layout");
        frame.paint()!!;frame.commit()!!;
    }!!;
}
fn void run()
{
    gpui::App app;app.init()!!;defer app.close()!!;
    responsive(&app);prepared_and_nested(&app);cache_bypass(&app);invalid_builder(&app);virtual_final_allocation(&app);
    io::printfn("Container query checks passed: post-layout resize/root allocation, subtree/reentry guards, explicit capture lifetime, rollback, prepared nested queries and cache bypass");
}
