module opacity_checks;
import ui @public,ui::elements @public,ui::style,ui::views @public,ui::view,gpui @public,gpui::entity @public,gpu,std::io,libc;
alias el=module ui::elements;
alias style=module ui::style;
excuse { EXPECTED_FAULT }
fn void check(bool valid,String message)
{if(!valid){io::eprintfn("OPACITY V226 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected)
{if(catch err=#expression)return err==expected;return false;}
fn void? leave_scope(ui::Scene* scene,bool fail)
{
    scene.@opacity(0.5)
    {
        scene.quad({0,0,1,1},{1,0,0,1})!;
        if(fail)return EXPECTED_FAULT~;
        return;
    }!;
}
fn void scene_scopes()
{
    ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);scene.reset();
    scene.@opacity(0.5)
    {
        scene.quad({0,0,2,2},{1,0,0,0.8})!!;
        scene.@opacity(0.25){scene.quad({2,0,2,2},{0,1,0,1})!!;}!!;
        ui::LinearGradient gradient=ui::linear_gradient(45,{ui::rgb(0xff0000),0},{ui::rgb(0x0000ff),1})!!;
        scene.gradient({4,0,4,4},gradient)!!;
        scene.shadow({0,4,8,8},ui::box_shadow(1,1,{0,0,0,0.6},2,0,true)!!)!!;
    }!!;
    check(scene.quads[0].a==0.4f && scene.quads[1].a==0.125,"Nested scoped alpha multiplies exactly once");
    check(scene.quads[2].a==0.5 && scene.quads[2].color1_a==0.5,"Both gradient endpoint alphas scale");
    check(scene.quads[3].a==0.3f && scene.quads[3].color1_a==8,"Inset shadow overloaded height is not an alpha");
    leave_scope(scene,false)!!;
    check(scene.quads[4].a==0.5,"Nonlocal normal return closes opacity scope");
    check(@fault_is(leave_scope(scene,true),EXPECTED_FAULT) && scene.quads[5].a==0.5,"Fault applies opacity to admitted prefix and closes scope");
    scene.quad({0,0,1,1},{0,0,1,1})!!;
    check(scene.quads[6].a==1,"Later output is independent of ended scopes");
    sz before=scene.count;
    check(@fault_is(scene.@opacity(-1){scene.quad({0,0,1,1},{1,1,1,1})!!;},ui::INVALID_OPACITY) && scene.count==before,"Invalid scope rejects before body or output");
}
fn float alpha_for(el::Tree* tree,uint channel)
{
    foreach(quad:tree.quads()!!)
        if((channel==0 && quad.r==1 && !quad.g && !quad.b) || (channel==1 && quad.g==1 && !quad.r && !quad.b) || (channel==2 && quad.b==1 && !quad.r && !quad.g))return quad.a;
    return -1;
}
fn void tree_values()
{
    gpui::App app;app.init()!!;el::Tree tree;tree.init(&app)!!;
    tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0).opacity(0.5);el::Frame frame)
    {
        (void)frame.add(frame.root()!!,el::box((el::Key)2,15).width(el::px(30)).bg({1,0,0,1}).opacity(0.5))!!;
        (void)frame.add(frame.root()!!,el::box((el::Key)3,15).width(el::px(30)).bg({0,0,1,1}).opacity(0).on_click((ui::Action)9))!!;
        el::Node group=frame.add(frame.root()!!,el::box((el::Key)4,20).width(el::px(30)).column(0,0).opacity(0.5))!!;
        el::Node child=frame.add(group,el::box((el::Key)5,10).width(el::px(20)).bg({0,1,0,1}).opacity(0.5))!!;
        frame.defer_draw(child)!!;
        frame.finish()!!;
    }!!;
    check(alpha_for(&tree,0)==0.25 && alpha_for(&tree,1)==0.125 && alpha_for(&tree,2)==0,"Nested and deferred primitives use full path opacity");
    check(tree.hit(2,20)!!.action==(ui::Action)9,"Zero paint opacity retains logical interaction");
    el::Element styled=el::box((el::Key)6,1).refine(style::refinement().with_opacity(0))!!;
    check(styled.has_opacity && styled.paint_opacity==0 && styled.style_values()!!.opacity==0,"Explicit zero refinement differs from absent opacity");
    check(styled.refine(style::refinement().with_opacity(1))!!.paint_opacity==1 && !styled.clear_opacity().has_opacity,"Later one override and explicit clear preserve intended defaults");
    check(@fault_is(styled.refine(style::refinement().with_opacity(2)),style::INVALID_REFINEMENT),"Out-of-range refinement rejects before publication");
    tree.close()!!;app.close()!!;
}
struct Model {uint value;}
fn void? render_cached(gpui::entity::Context{Model} model,el::ComposeContext builder)
{
    (void)model.read()!;
    (void)builder.add(el::box((el::Key)3,10).width(el::px(20)).bg({1,0,0,1}))!;
}
fn void? draw_cached(el::Tree* tree,ui::views::CachedView cached,float parent,float local)
{
    tree.@frame({0,0,80,60},el::box((el::Key)1,0).column(0,0).opacity(parent);el::Frame frame)
    {
        (void)cached.mount(frame,frame.root()!,el::box((el::Key)2,25).width(el::px(30)).column(0,0).opacity(local))!;
        frame.finish()!;
    }!;
}
fn void retained_cache()
{
    gpui::App app;app.init()!!;gpui::entity::Store{Model} store;store.init(&app)!!;
    gpui::entity::Entity{Model} model=store.new((Model){})!!;
    ui::view::View{Model} typed=ui::view::clone_entity{Model}(&app,model,&render_cached)!!;
    ui::views::Registry erased;erased.init(&app)!!;
    ui::views::AnyView source=ui::view::erase{Model}(&erased,&typed)!!;
    ui::views::CacheRegistry registry;registry.init(&app)!!;
    ui::views::CachedView cached=registry.cache_clone(source)!!;
    el::Tree tree;tree.init(&app)!!;
    draw_cached(&tree,cached,0.5,0.5)!!;
    check(cached.info()!!.valid && alpha_for(&tree,0)==0.25,"Cached miss captures inherited and own alpha");
    draw_cached(&tree,cached,0.5,0.5)!!;
    check(cached.info()!!.hits==1 && alpha_for(&tree,0)==0.25,"Cached replay does not multiply ancestor opacity again");
    draw_cached(&tree,cached,1,0.5)!!;
    check(cached.info()!!.renders==2 && alpha_for(&tree,0)==0.5,"Changed ancestor opacity misses copied cache key");
    draw_cached(&tree,cached,1,0.5)!!;
    check(cached.info()!!.hits==2 && alpha_for(&tree,0)==0.5,"New ancestor alpha then replays exactly once");
    draw_cached(&tree,cached,1,0.25)!!;
    check(cached.info()!!.renders==3 && alpha_for(&tree,0)==0.25,"Changed local opacity invalidates retained description");
    tree.close()!!;cached.release()!!;registry.close()!!;source.release()!!;erased.close()!!;
    model.release()!!;store.close()!!;app.close()!!;
}
fn void run()
{
    scene_scopes();tree_values();retained_cache();
    io::printn("Opacity V226 passed: scoped/nested/early-return/fault alpha, gradient/shadow packets, zero-opacity hit, deferred path inheritance and exact cache replay");
}
