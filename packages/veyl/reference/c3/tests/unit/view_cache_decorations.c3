module view_cache_decoration_checks;
import accessibility @public,gpu,gpui @public,gpui::entity @public,ui,ui::views @public,ui::view,ui::elements @public,ui::custom,ui::layout,input,input::listeners @public,input::listeners::capture,platform::windowing,ownership,std::io,libc;
alias entity=module gpui::entity;alias el=module ui::elements;alias views=module ui::views;alias view=module ui::view;alias custom=module ui::custom;alias ls=module input::listeners;alias capture=module input::listeners::capture;alias cw=module platform::windowing;
excuse { DECORATION_BUILD_FAILED }
struct Model {uint revision,count;bool measured,flipped,horizontal;}
struct Target {uint calls;}
struct Layout {uint value;}
struct Paint {uint value;}
struct Canvas {uint* requests;uint* measures;uint* drops;}
struct Fixture
{
 gpui::App app;entity::Store{Model} models;entity::Entity{Model} model,inner_model;views::Registry erased;views::AnyView source;views::CacheRegistry caches;views::CachedView cached,late_cached,inner_cached;views::AnyView inner_source;bool nested;uint inner_renders;views::AnyView late_source;gpui::FocusHandle late_focus;bool later;uint late_renders;
 el::Tree tree;el::ScrollRegistry scrolls;el::ScrollHandle scroll;gpui::FocusHandle focus;ls::Registry listeners;ls::Listener listener;entity::Store{Target} targets;entity::Entity{Target} target;
 uint renders,rows,samples,requests,measures,drops,events,decorations;el::UniformDecoration[2] contexts;bool fail,incomplete,fail_decoration,overlay;uint sibling;ui::Rect sibling_bounds;
}
Fixture* active;
fn void check(bool value,String message){if(!value){io::eprintfn("CACHE DECORATION FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn bool rect(ui::Rect a,ui::Rect b){return a.x==b.x&&a.y==b.y&&a.width==b.width&&a.height==b.height;}
fn void Canvas.dispose(&self){(*self.drops)++;*self={};}
fn custom::Layout{Canvas,Layout,Paint}? request(Canvas* source,el::CustomContext context){(*source.requests)++;return {.intrinsic={8,8},.state={1}};}
fn ui::layout::Size? measure(Canvas* source,Layout* state,el::CustomContext context,ui::layout::Measurement input){(*source.measures)++;return {8,8};}
fn Paint? prepaint(Canvas* source,Layout* state,el::CustomContext context){return {1};}
fn void? paint(Canvas* source,Layout* layout,Paint* state,el::CustomContext context){context.quad({1,1,4,4},ui::rgb(0xddaa00))!;}
fn custom::Callbacks{Canvas,Layout,Paint} callbacks(){return {.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};}
fn void? event(capture::View{Target,uint} capture,entity::Context{Target} target,ls::Control control,ls::Event event){active.events++;}
fn void? build_row(Fixture* f,el::Frame frame,uint index,el::Node row,bool sample)
{
 if(sample){f.samples++;}else{f.rows++;}
 el::Element button=el::box((el::Key)7,sample?12:8).width(el::px(100)).relative().top(el::px(3)).bg(ui::rgb(0x225588)).on_click((ui::Action)(index+1)).cursor(cw::CursorStyle.IBEAM).listen(f.listener)!;
 if(!index)button=button.track_focus(f.focus);
 (void)frame.add(row,button)!;
 Canvas source={&f.requests,&f.measures,&f.drops};(void)custom::adopt{Canvas,Layout,Paint}(frame,row,el::box((el::Key)8,sample?12:8).width(el::px(100)).absolute().left(el::px(0)).top(el::px(0)),&source,callbacks())!;
 if(f.fail && !sample)return DECORATION_BUILD_FAILED~;
}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
 Fixture* f=active;Model value=model.read()!;f.renders++;
 el::UniformListOptions options=value.horizontal?(el::UniformListOptions){.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=120}:(el::UniformListOptions){};
 el::Node list=value.measured?builder.frame.measured_uniform_list(builder.root()!,el::box((el::Key)3,40).width(el::px(60)),{value.count,5,1,value.flipped},f.scroll,options)!:
     builder.frame.uniform_list(builder.root()!,el::box((el::Key)3,40).width(el::px(60)),{value.count,20,1,value.flipped},f.scroll,options)!;
 el::Node[2] roots;roots[0]=builder.frame.uniform_decoration(list,(el::Key)20)!;roots[1]=builder.frame.uniform_decoration(list,(el::Key)21)!;
 if(f.nested)(void)f.inner_cached.mount(builder.frame,builder.root()!,el::box((el::Key)40,5).width(el::px(10)).column(0,0).absolute().left(el::px(35)).top(el::px(30)))!;
 builder.frame.layout()!;
 check(rect(f.tree.state.nodes[f.sibling].bounds,f.sibling_bounds),"Scoped list layout does not finalize/move sibling or ancestor geometry");
 if(f.incomplete)return;
 if(value.measured)
 {builder.frame.@measured_uniform_rows(list;el::Frame frame,uint index,el::Node row){build_row(f,frame,index,row,frame.tree!=&f.tree)!;}!;}
 else
 {builder.frame.@uniform_rows(list;uint index,el::Node item){build_row(f,builder.frame,index,item,false)!;}!;}
 el::Node invalid={builder.frame,f.tree.state.compose_stack[f.tree.state.compose_depth-1].root};bool candidates=f.tree.state.candidate_started;check(@fault_is(el::begin_uniform_decoration(builder.frame,invalid),el::WRONG_PHASE)&&f.tree.state.phase==el::Phase.LAYOUT&&f.tree.state.candidate_started==candidates,"Invalid decoration root rejects before scoped candidate preparation");
 for(uint pass=0;pass<2;pass++)
 {
  uint which=1-pass;
  builder.frame.@decorate_uniform(roots[which];el::UniformDecoration context,el::Node overlay)
  {
   f.decorations++;f.contexts[which]=context;
   el::Node mark=builder.frame.add(overlay,el::box((el::Key)7,5).width(el::px(20)).absolute().top(el::px(5)).bg(which?ui::rgb(0x00ff00):ui::rgb(0xff0000)).on_click((ui::Action)(900+which)).cursor(cw::CursorStyle.IBEAM).accessible_button("Guide").accessibility_id(which?"second":"first").listen(f.listener)!)!;
   if(f.overlay)builder.frame.defer_draw(mark,{.priority=which})!;
   if(f.fail_decoration)return DECORATION_BUILD_FAILED~;
  }!;
 }
 check(rect(f.tree.state.nodes[f.sibling].bounds,f.sibling_bounds),"Materialization relayout remains inside the cached fixed root");
}
fn void? render_inner(entity::Context{Model} model,el::ComposeContext builder)
{active.inner_renders++;(void)builder.child(builder.root()!,el::box((el::Key)7,5).width(el::px(10)).bg(ui::rgb(0x8844aa)))!;}
fn void? render_late(entity::Context{Model} model,el::ComposeContext builder)
{active.late_renders++;(void)builder.child(builder.root()!,el::box((el::Key)7,8).width(el::px(20)).on_click((ui::Action)999).track_focus(active.late_focus))!;}
fn void Fixture.init(&self,Model model={.count=20})
{
 self.app.init()!!;self.models.init(&self.app)!!;self.model=self.models.new(model)!!;self.erased.init(&self.app)!!;self.caches.init(&self.app)!!;self.scrolls.init(&self.app)!!;self.scroll=self.scrolls.create()!!;self.focus=self.app.focus_handle()!!;
 self.listeners.init(&self.app)!!;self.targets.init(&self.app)!!;self.target=self.targets.new({})!!;self.listener=capture::bind{Target,uint}(&self.listeners,ls::mouse_move(),self.target.downgrade()!!,0,&event)!!;
 view::View{Model} typed=view::clone_entity{Model}(&self.app,self.model,&render)!!;self.source=view::erase{Model}(&self.erased,&typed)!!;self.cached=self.caches.cache_clone(self.source)!!;self.late_focus=self.app.focus_handle()!!;self.later=true;view::View{Model} late=view::clone_entity{Model}(&self.app,self.model,&render_late)!!;self.late_source=view::erase{Model}(&self.erased,&late)!!;self.late_cached=self.caches.cache_clone(self.late_source)!!;self.inner_model=self.models.new(model)!!;view::View{Model} inner=view::clone_entity{Model}(&self.app,self.inner_model,&render_inner)!!;self.inner_source=view::erase{Model}(&self.erased,&inner)!!;self.inner_cached=self.caches.cache_clone(self.inner_source)!!;self.tree.init(&self.app,el::LEGACY_TREE_LIMITS)!!;self.tree.enable_accessibility("Decoration cache")!!;self.tree.request_accessibility(true)!!;active=self;
}
fn void Fixture.close(&self)
{self.tree.close()!!;self.cached.dispose();self.late_cached.dispose();self.inner_cached.dispose();self.caches.close()!!;self.source.dispose();self.late_source.dispose();self.inner_source.dispose();self.late_focus.dispose();self.erased.close()!!;self.model.release()!!;self.inner_model.release()!!;self.models.close()!!;self.listener.dispose();self.listeners.close()!!;self.target.release()!!;self.targets.close()!!;self.focus.dispose();if(self.scroll.registry)self.scroll.dispose();self.scrolls.close()!!;self.app.close()!!;active=null;}
fn void? draw(Fixture* f,uint prefix=0,float scale=1.5f,bool ordinary=false)
{
 active=f;f.tree.state.device_scale=scale;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  el::Node sibling=frame.add(frame.root()!,el::box((el::Key)90,10).width(el::px(30)).absolute().left(el::px(65)).top(el::px(70)).bg(ui::rgb(0xaa3300)))!;f.sibling=sibling.index;
  for(uint i=0;i<prefix;i++)(void)frame.add(frame.root()!,el::box((el::Key)(100+i),0).width(el::px(0)))!;
  if(ordinary){(void)f.source.mount(frame,frame.root()!,el::box((el::Key)2,60).width(el::px(60)).column(0,0))!;}
  else{(void)f.cached.mount(frame,frame.root()!,el::box((el::Key)2,60).width(el::px(60)).column(0,0))!;}
  if(f.later)(void)f.late_cached.mount(frame,frame.root()!,el::box((el::Key)4,10).width(el::px(60)).column(0,0))!;
  frame.layout()!;f.sibling_bounds=frame.bounds(sibling)!;frame.prepaint()!;frame.paint()!;frame.commit()!;
 }!;
}
fn void basic()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;
 check(f.cached.info()!!.valid&&f.decorations==2&&f.contexts[0].first==0&&f.contexts[0].end==2,"Miss computes multiple decoration roots from final current source range");
 check(f.tree.hit(5,7)!!.action==(ui::Action)901,"Declaration order controls decoration paint/hit despite reverse builder order");
 accessibility::Snapshot* semantic=mem::new(accessibility::Snapshot);defer mem::free(semantic);f.tree.copy_accessibility_snapshot(semantic)!!;ulong revision=semantic.revision;
 uint rows=f.rows;uint decorations=f.decorations;uint requests=f.requests;el::ElementId marker=f.tree.hit(5,7)!!.id;
 draw(f,3)!!;check(f.cached.info()!!.hits==1&&f.rows==rows&&f.decorations==decorations&&f.requests==requests&&f.tree.hit(5,7)!!.id.equals(marker),"Shifted hit reuses true row/decoration work and rebuilds current keyed metadata");
 f.tree.copy_accessibility_snapshot(semantic)!!;check(semantic.revision==revision+1&&semantic.count()!!==3&&f.tree.cursor_at(5,7)!!==cw::CursorStyle.IBEAM,"Decoration hit rebuilds fresh semantic and declarative cursor metadata");
 (void)f.tree.dispatch_event({.kind=input::Kind.MOVE,.x=5,.y=7})!!;check(f.events==3,"Current row and both overlapping decoration listeners each run once in paint routing");
 views::CacheSnapshot* retained=views::cache_access(f.cached)!!.snapshot;ulong committed=f.tree.state.committed_epoch;f.tree.copy_accessibility_snapshot(semantic)!!;revision=semantic.revision;
 check(@fault_is(draw(f,48),el::CAPACITY)&&views::cache_access(f.cached)!!.snapshot==retained&&f.tree.state.committed_epoch==committed&&!el::scroll_data(f.scroll)!!.staging_tree,"Partial decoration replay admission keeps old owner banks/scene/cache and drains tracker staging");
 f.tree.copy_accessibility_snapshot(semantic)!!;check(semantic.revision==revision&&f.tree.hit(5,7)!!.id.equals(marker),"Failed shifted replacement keeps old semantic and keyed top-decoration output");
 f.scroll.set_offset({0,25})!!;draw(f)!!;check(f.contexts[0].first==1&&f.contexts[0].end==4&&f.contexts[0].offset.y==25,"New offset computes current strict decoration range before source paint");
 el::ElementId row=f.tree.hit(30,0)!!.id;f.scroll.reveal(row,{.y=el::RevealAlign.START})!!;draw(f)!!;check(f.contexts[0].offset.y==23&&f.scroll.offset()!!.y==23,"Decoration context observes exact descendant reveal after coarse row selection");f.scroll.set_offset({0,25})!!;draw(f)!!;
 views::CacheSnapshot* old=views::cache_access(f.cached)!!.snapshot;ulong epoch=f.tree.state.committed_epoch;f.scroll.set_offset({0,40})!!;f.fail_decoration=true;
 check(@fault_is(draw(f),DECORATION_BUILD_FAILED)&&views::cache_access(f.cached)!!.snapshot==old&&f.tree.state.committed_epoch==epoch&&f.scroll.info()!!.pending&&f.scroll.offset()!!.y==25,"Decoration callback failure preserves previous scene/cache and pending request");
 f.fail_decoration=false;draw(f)!!;check(f.scroll.offset()!!.y==40&&!f.scroll.info()!!.pending,"Successful retry atomically publishes source decoration and request");
 f.close();mem::free(f);io::printn("Uniform decoration cache checks passed");
}

fn void identity_and_capacity()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;f.late_focus.focus(&f.tree)!!;el::ElementId original=f.tree.focused()!!;
 f.scroll.set_offset({0,25})!!;draw(f)!!;
 check(f.tree.focused()!!.equals(original)&&f.late_focus.is_focused(&f.tree)!!,"Early decoration allocation preserves later unresolved sibling focus identity");
 f.later=false;draw(f)!!;check(@fault_is(el::resolve(&f.tree,original),el::STALE_ELEMENT),"Final global preparation retires absent later sibling instead of holding reservations forever");
 f.later=true;draw(f)!!;f.late_focus.focus(&f.tree)!!;check(!f.tree.focused()!!.equals(original),"Returning sibling cannot revive its retired original identity");
 f.close();mem::free(f);
 f=mem::new(Fixture);f.init();
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  for(uint i=0;i<63;i++)(void)frame.add(frame.root()!!,el::box((el::Key)(1000+i),0))!!;
  frame.layout()!!;frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
 }!!;
 draw(f)!!;check(f.cached.info()!!.valid,"Replacing a full64-node old root can reuse dead ordinary slots during scoped decoration preparation");f.close();mem::free(f);
}
fn void variants()
{
 Fixture* f=mem::new(Fixture);f.init({.count=20,.measured=true,.flipped=true,.horizontal=true});f.nested=true;f.overlay=true;draw(f)!!;
 check(f.cached.info()!!.valid&&f.inner_cached.info()!!.valid&&f.contexts[0].flipped&&f.contexts[0].item_height==12,"Scoped decoration preparation resolves nested cached descendants and measured flipped context");
 uint rendered=f.renders;uint rows=f.rows;uint samples=f.samples;uint decorations=f.decorations;uint inner=f.inner_renders;gpu::Quad[64] quads;sz count=f.tree.quads()!!.len;foreach(i,q:f.tree.quads()!!)quads[i]=q;
 draw(f,3)!!;check(f.renders==rendered&&f.rows==rows&&f.samples==samples&&f.decorations==decorations&&f.inner_renders==inner&&f.tree.quads()!!.len==count,"Flattened nested/deferred decoration hit skips all actual row/sample/compute work");
 foreach(i,q:f.tree.quads()!!)check(q.x==quads[i].x&&q.y==quads[i].y&&q.width==quads[i].width&&q.height==quads[i].height&&q.r==quads[i].r&&q.g==quads[i].g&&q.a==quads[i].a,"Deferred decoration replay preserves exact geometry/color/clip/density output");
 draw(f,0,2)!!;check(f.decorations>decorations&&f.inner_renders>inner,"Density change refreshes actual decorations and nested source callbacks");f.close();mem::free(f);
 f=mem::new(Fixture);f.init({.count=0,.measured=true});draw(f)!!;check(f.cached.info()!!.valid&&!f.decorations&&!f.rows,"Empty measured list completes declared decoration roots without invoking builder");draw(f)!!;check(f.cached.info()!!.hits==1&&!f.decorations,"Empty declared decoration roots replay complete readiness state");f.close();mem::free(f);
}
fn void run(){basic();identity_and_capacity();variants();}
