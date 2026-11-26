module frame_text_cache_checks;
import gpui @public,gpui::entity @public,ui,ui::elements @public,ui::views @public,ui::view,text @public,platform,gpu,ownership,std::io,libc;
alias el=module ui::elements;
alias entity=module gpui::entity;
alias views=module ui::views;
alias view=module ui::view;
excuse { EXPECTED_FRAME_TEXT_FAILURE }
struct Model { uint level; }
struct Fixture
{
    gpui::App app; text::TextSystem system; el::Tree[2] trees;
    entity::Store{Model} models; entity::Entity{Model}[2] model;
    views::Registry erased; views::CacheRegistry registry;
    views::AnyView[2] source; views::CachedView[3] cached;
    text::Font font; uint[2] renders;
}
Fixture* active;
fn void check(bool value,String message)
{ if(!value){io::eprintfn("FRAME TEXT CACHE FAILED: %s",message);libc::exit(1);} }
macro bool @fault_is(#expression,fault expected)
{ if(catch error=#expression)return error==expected;return false; }
fn bool same_line(text::WeakTextLine a,text::WeakTextLine b)
{
    return a.system==b.system && a.token.registry==b.token.registry &&
        a.token.registry_identity==b.token.registry_identity && a.token.slot==b.token.slot && a.token.generation==b.token.generation;
}
fn el::Element wrapper(uint key) => el::box((el::Key)key,60).width(el::px(140)).column(0,0);
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
    Model value=model.read()!; active.renders[value.level]++;
    if(!value.level)
    { (void)active.cached[1].mount(builder.frame,builder.root()!,wrapper(3))!;return; }
    // Use the normal built-in consumer: layout and atlas paint must both pass
    // through the frame-owned service without a manual layout_line call.
    // The portable MetricsProbe supports both retained shaping and complete
    // single-font rasterization; WrapProbe only supports layered/row paint.
    (void)builder.add(el::box((el::Key)4,24).width(el::px(130)).shaped_label("m",20,ui::rgb(0xffffff)).font(active.font))!;
}
fn void Fixture.init(&self,bool bind=true)
{
    self.app.init()!!;self.system.init()!!;
    if(bind)self.app.bind_text_system(&self.system)!!;
    foreach(&tree:self.trees)tree.init(&self.app)!!;
    self.models.init(&self.app)!!;self.erased.init(&self.app)!!;self.registry.init(&self.app)!!;
    self.font=text::font(platform::capabilities().shaped_text?"Segoe UI":"GPUI-C3-MetricsProbe")!!;
    for(uint i=0;i<2;i++)
    {
        self.model[i]=self.models.new({i})!!;
        view::View{Model} typed=view::clone_entity{Model}(&self.app,self.model[i],&render)!!;
        self.source[i]=view::erase{Model}(&self.erased,&typed)!!;
        self.cached[i]=self.registry.cache_clone(self.source[i])!!;
    }
    self.cached[2]=self.registry.cache_clone(self.source[1])!!;active=self;
}
fn void Fixture.close(&self)
{
    foreach(&tree:self.trees)tree.close()!!;
    foreach(&cached:self.cached)cached.dispose();self.registry.close()!!;
    foreach(&source:self.source)source.dispose();self.erased.close()!!;
    foreach(&model:self.model)model.release()!!;self.models.close()!!;
    self.app.unbind_text_system()!!;self.app.close()!!;self.system.close()!!;active=null;
}
// mode 1 aborts after real replay/paint; mode 2 faults at the same point.
fn void? draw(Fixture* f,uint tree=0,uint mode=0)
{
    active=f;
    f.trees[tree].@frame({0,0,160,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        check(frame.text_system()! == &f.trees[tree].state.window_text,"Frame exposes its stable Tree-owned service");
        (void)f.cached[tree?2:0].mount(frame,frame.root()!,wrapper(2))!;
        frame.layout()!;frame.prepaint()!;frame.paint()!;
        if(mode==2)return EXPECTED_FRAME_TEXT_FAILURE~;
        if(!mode)frame.commit()!;
    }!;
}
fn void isolation_and_lazy_binding()
{
    Fixture* f=mem::new(Fixture);f.init(false);
    f.trees[0].@frame({0,0,160,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        check(@fault_is(frame.text_system(),gpui::TEXT_SERVICE_UNBOUND),"Unbound frame reports checked absence");frame.finish()!!;
    }!!;
    f.app.bind_text_system(&f.system)!!;
    f.trees[0].@frame({0,0,160,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        text::WindowTextSystem* empty=frame.text_system()!!;
        check(!empty.cache.state.current.count && !empty.cache.state.previous.count && @fault_is(f.system.close(),ownership::OWNERS_REMAIN) && @fault_is(f.app.unbind_text_system(),ownership::OWNERS_REMAIN),"Empty lazily attached Tree service blocks parent close and App unbind");
        frame.finish()!!;
    }!!;
    draw(f)!!;
    text::WindowTextSystem* first=&f.trees[0].state.window_text;
    check(first.cache.frame==3 && first.cache.state.previous.count==1 && first.cache.state.previous.used>0 && !first.cache.state.current.used,"Lazy binding routes built-in text and rotates exactly once at commit");
    check(@fault_is(f.system.close(),ownership::OWNERS_REMAIN) && @fault_is(f.app.unbind_text_system(),ownership::OWNERS_REMAIN),"Tree-owned service blocks parent close and App unbind");
    ulong frame=first.cache.frame;uint uses=first.cache.state.previous.used;
    text::WeakTextLine original=first.cache.state.previous.uses[0];
    draw(f,1)!!;text::WindowTextSystem* second=&f.trees[1].state.window_text;
    check(first!=second && first.cache.identity!=second.cache.identity && first.cache.frame==frame && first.cache.state.previous.used==uses,"Independent headless Trees have isolated cache identities and frame rotations");
    check(second.cache.state.previous.count==1 && !same_line(original,second.cache.state.previous.uses[0]),"Second Tree owns an independently shaped native line");
    f.close();mem::free(f);
}
fn void repeated_nested_replay_and_abort()
{
    Fixture* f=mem::new(Fixture);f.init();draw(f)!!;
    text::WindowTextSystem* service=&f.trees[0].state.window_text;
    text::WeakTextLine original=service.cache.state.previous.uses[0];
    uint uses=service.cache.state.previous.used;
    check(f.cached[0].info()!!.valid && f.cached[1].info()!!.valid,"Cold nested cache retains both snapshots");
    for(uint i=0;i<4;i++)
    {
        ulong frame=service.cache.frame;draw(f)!!;
        check(service.cache.frame==frame+1 && !service.cache.state.current.used && service.cache.state.previous.used==uses && service.cache.state.previous.count==1,"Repeated flattened hits rebase usage ranges and rotate exactly once");
        check(same_line(original,service.cache.state.previous.uses[0]) && f.renders[0]==1 && f.renders[1]==1,"Nested replay keeps the same native line owner and skips shaping/render callbacks");
    }
    gpu::Quad[64] geometry;sz count=f.trees[0].quads()!!.len;
    check(count>0 && count<=geometry.len,"Built-in shaped label emits real geometry");foreach(i,q:f.trees[0].quads()!!)geometry[i]=q;
    ulong committed=f.trees[0].state.committed_epoch;ulong frame=service.cache.frame;
    text::LineCacheState* saved=service.cache.state;text::LineOwner owner=service.cache.state.previous.lines[0].token;
    for(uint mode=1;mode<=2;mode++)
    {
        if(mode==1){draw(f,0,mode)!!;}
        else {check(@fault_is(draw(f,0,mode),EXPECTED_FRAME_TEXT_FAILURE),"Late frame fault propagates after cache reuse");}
        check(service.cache.state==saved && service.cache.frame==frame && service.cache.state.previous.used==uses && service.cache.state.previous.lines[0].token.lease==owner.lease && service.cache.state.previous.lines[0].token.generation==owner.generation,"Abort/failure after reuse restores exact committed line leases and use journal");
        check(f.trees[0].state.committed_epoch==committed && f.trees[0].quads()!!.len==count && !service.cache.transaction,"Abort/failure preserves committed scene and releases text transaction");
        foreach(i,q:f.trees[0].quads()!!)check(q.x==geometry[i].x && q.y==geometry[i].y && q.width==geometry[i].width && q.height==geometry[i].height && q.u==geometry[i].u && q.v==geometry[i].v,"Aborted replay preserves committed glyph geometry/UVs");
        text::TextLine alive=original.upgrade()!!;alive.dispose();
    }
    draw(f)!!;check(same_line(original,service.cache.state.previous.uses[0]),"Successful retry preserves reused native line after rollback");
    ulong hits=f.cached[0].info()!!.hits;uint renders=f.renders[0];ulong epoch=f.system.epoch;
    f.system.clear()!!;draw(f)!!;
    check(f.system.epoch>epoch && service.cache.font_epoch==f.system.epoch && f.renders[0]==renders+1 && f.cached[0].info()!!.hits==hits,"Font epoch invalidates nested snapshot before stale range replay");
    check(!same_line(original,service.cache.state.previous.uses[0]),"Font epoch refresh owns newly shaped line identity");
    draw(f)!!;check(f.cached[0].info()!!.hits==hits+1,"Refreshed epoch supports ordinary subsequent replay");
    f.close();mem::free(f);
}
fn void run()
{
    isolation_and_lazy_binding();repeated_nested_replay_and_abort();
    io::printn("Frame text cache passed: built-in shaping, isolated Tree services, nested replay, transactional abort and font epochs");
}
