module view_cache_list_checks;
import gpu,gpui @public,gpui::entity @public,ui,ui::views @public,ui::view,ui::elements @public,ui::custom,ui::layout,input,input::listeners @public,input::listeners::capture,platform::windowing,ownership,std::io,libc;
alias entity=module gpui::entity;alias el=module ui::elements;alias views=module ui::views;alias view=module ui::view;alias custom=module ui::custom;alias ls=module input::listeners;alias capture=module input::listeners::capture;alias cw=module platform::windowing;
excuse { LIST_BUILD_FAILED }
struct Model {uint revision,count;bool measured,flipped,horizontal;}
struct Target {uint calls;}
struct Layout {uint value;}
struct Paint {uint value;}
struct Canvas {uint* requests;uint* measures;uint* drops;}
struct Fixture
{
 gpui::App app;entity::Store{Model} models;entity::Entity{Model} model;views::Registry erased;views::AnyView source;views::CacheRegistry caches;views::CachedView cached;
 el::Tree tree;el::ScrollRegistry scrolls;el::ScrollHandle scroll;gpui::FocusHandle focus;ls::Registry listeners;ls::Listener listener;entity::Store{Target} targets;entity::Entity{Target} target;
 uint renders,rows,samples,requests,measures,drops,events;bool fail,incomplete;uint sibling;ui::Rect sibling_bounds;
}
Fixture* active;
fn void check(bool value,String message){if(!value){io::eprintfn("CACHE LIST V244 FAILED: %s",message);libc::exit(1);}}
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
 if(f.fail && !sample)return LIST_BUILD_FAILED~;
}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
 Fixture* f=active;Model value=model.read()!;f.renders++;
 el::UniformListOptions options=value.horizontal?(el::UniformListOptions){.horizontal=el::UniformWidth.UNCONSTRAINED,.content_width=120}:(el::UniformListOptions){};
 el::Node list=value.measured?builder.frame.measured_uniform_list(builder.root()!,el::box((el::Key)3,40).width(el::px(60)),{value.count,5,1,value.flipped},f.scroll,options)!:
     builder.frame.uniform_list(builder.root()!,el::box((el::Key)3,40).width(el::px(60)),{value.count,20,1,value.flipped},f.scroll,options)!;
 builder.frame.layout()!;
 check(rect(f.tree.state.nodes[f.sibling].bounds,f.sibling_bounds),"Scoped list layout does not finalize/move sibling or ancestor geometry");
 if(f.incomplete)return;
 if(value.measured)
 {builder.frame.@measured_uniform_rows(list;el::Frame frame,uint index,el::Node row){build_row(f,frame,index,row,frame.tree!=&f.tree)!;}!;}
 else
 {builder.frame.@uniform_rows(list;uint index,el::Node item){build_row(f,builder.frame,index,item,false)!;}!;}
 check(rect(f.tree.state.nodes[f.sibling].bounds,f.sibling_bounds),"Materialization relayout remains inside the cached fixed root");
}
fn void Fixture.init(&self,Model model={.count=20})
{
 self.app.init()!!;self.models.init(&self.app)!!;self.model=self.models.new(model)!!;self.erased.init(&self.app)!!;self.caches.init(&self.app)!!;self.scrolls.init(&self.app)!!;self.scroll=self.scrolls.create()!!;self.focus=self.app.focus_handle()!!;
 self.listeners.init(&self.app)!!;self.targets.init(&self.app)!!;self.target=self.targets.new({})!!;self.listener=capture::bind{Target,uint}(&self.listeners,ls::mouse_move(),self.target.downgrade()!!,0,&event)!!;
 view::View{Model} typed=view::clone_entity{Model}(&self.app,self.model,&render)!!;self.source=view::erase{Model}(&self.erased,&typed)!!;self.cached=self.caches.cache_clone(self.source)!!;self.tree.init(&self.app,el::LEGACY_TREE_LIMITS)!!;active=self;
}
fn void Fixture.close(&self)
{self.tree.close()!!;self.cached.dispose();self.caches.close()!!;self.source.dispose();self.erased.close()!!;self.model.release()!!;self.models.close()!!;self.listener.dispose();self.listeners.close()!!;self.target.release()!!;self.targets.close()!!;self.focus.dispose();if(self.scroll.registry)self.scroll.dispose();self.scrolls.close()!!;self.app.close()!!;active=null;}
fn void? draw(Fixture* f,uint prefix=0,float scale=1.5f,bool ordinary=false)
{
 active=f;f.tree.state.device_scale=scale;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  el::Node sibling=frame.add(frame.root()!,el::box((el::Key)90,10).width(el::px(30)).absolute().left(el::px(65)).top(el::px(70)).bg(ui::rgb(0xaa3300)))!;f.sibling=sibling.index;
  for(uint i=0;i<prefix;i++)(void)frame.add(frame.root()!,el::box((el::Key)(100+i),0).width(el::px(0)))!;
  if(ordinary){(void)f.source.mount(frame,frame.root()!,el::box((el::Key)2,60).width(el::px(60)).column(0,0))!;}
  else{(void)f.cached.mount(frame,frame.root()!,el::box((el::Key)2,60).width(el::px(60)).column(0,0))!;}
  frame.layout()!;f.sibling_bounds=frame.bounds(sibling)!;frame.prepaint()!;frame.paint()!;frame.commit()!;
 }!;
}
fn void basics()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;check(f.cached.info()!!.valid&&f.rows==3&&f.scroll.children_count()!!==20,"Uniform miss builds real visible/overscan rows through scoped subtree layout");
 uint rows=f.rows;uint requests=f.requests;uint measures=f.measures;gpu::Quad[64] quads;sz count=f.tree.quads()!!.len;foreach(i,q:f.tree.quads()!!)quads[i]=q;
 el::ElementId hit=f.tree.hit(5,5)!!.id;draw(f,2)!!;
 check(f.renders==1&&f.rows==rows&&f.requests==requests&&f.measures==measures&&f.cached.info()!!.hits==1,"Unchanged uniform list skips real render/row/measurement callbacks");
 check(f.scroll.info()!!.bound&&!f.scroll.info()!!.pending&&f.scroll.children_count()!!==20&&f.tree.hit(5,5)!!.id.equals(hit)&&f.tree.cursor_at(5,5)!!==cw::CursorStyle.IBEAM,"Fresh tracker/input/cursor bindings survive shifted physical indexes");
 foreach(i,q:f.tree.quads()!!)check(q.x==quads[i].x&&q.y==quads[i].y&&q.width==quads[i].width&&q.height==quads[i].height&&q.a==quads[i].a,"Cached list pixels preserve current physical geometry and clipping");
 f.scroll.set_offset({0,10})!!;draw(f)!!;check(f.renders==2&&f.scroll.offset()!!.y==10&&!f.scroll.info()!!.pending,"New request forces source rows and settles only at successful publication");
 draw(f)!!;check(f.renders==2&&f.scroll.offset()!!.y==10,"Settled request becomes genuinely reusable");
 // Descendant reveal has a final3px adjustment beyond coarse row planning.
 el::ElementId child=f.tree.hit(5,15)!!.id;f.scroll.reveal(child,{.y=el::RevealAlign.START})!!;draw(f)!!;float settled=f.scroll.offset()!!.y;
 check(settled==23,"Source descendant reveal applies precise final child alignment");rows=f.rows;draw(f)!!;check(f.scroll.offset()!!.y==23&&f.rows==rows,"Replay normalizes saved plan offset to exact committed request settlement");
 (void)f.tree.scroll(5,5,25)!!;draw(f)!!;check(f.scroll.offset()!!.y==48&&f.rows>rows,"Actual wheel offset invalidates cached materialization and selects current rows");
 f.model.@update(&f.app;entity::Context{Model} model){Model value=model.read()!!;value.count=30;model.set(value)!!;}!!;draw(f)!!;check(f.scroll.children_count()!!==30,"Recorded model change recomposes actual logical count");
 f.close();mem::free(f);
}
fn void measured_and_guards()
{
 Fixture* f=mem::new(Fixture);f.init({.count=20,.measured=true,.flipped=true,.horizontal=true});draw(f)!!;
 check(f.samples>0&&f.cached.info()!!.valid&&f.scroll.uniform_info()!!.measurement.enabled&&f.scroll.uniform_info()!!.measurement.height==12,"Representative measured/flipped/horizontal list is fully ready before retention");
 uint samples=f.samples;uint rows=f.rows;draw(f,3)!!;check(f.samples==samples&&f.rows==rows&&f.cached.info()!!.hits==1,"Hit skips isolated representative sample and actual visible builder");
 f.scroll.set_offset({15,0})!!;draw(f)!!;check(f.scroll.offset()!!.x==15,"Horizontal request invalidates and publishes current logical offset");draw(f)!!;check(f.scroll.offset()!!.x==15,"Current guard preserves stable horizontal replay");
 draw(f,0,2)!!;check(f.samples>samples,"Density key reruns representative layout and visible rendering");
 f.close();mem::free(f);
}
fn void failures_and_lifetime()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;views::CacheSnapshot* old=views::cache_access(f.cached)!!.snapshot;ulong epoch=f.tree.state.committed_epoch;
 check(@fault_is(draw(f,60),el::CAPACITY)&&views::cache_access(f.cached)!!.snapshot==old&&f.tree.state.committed_epoch==epoch&&!el::scroll_data(f.scroll)!!.staging_tree,"Partial replay admission reverses tracker staging and keeps old geometry/cache");
 el::ScrollHandle[256] pins;uint pin_count;
 while(pin_count<pins.len){el::ScrollHandle pin=f.scroll.clone() ?? {};if(!pin.registry)break;pins[pin_count++]=pin;}
 check(@fault_is(draw(f),ownership::CAPACITY)&&f.tree.state.committed_epoch==epoch&&!el::scroll_data(f.scroll)!!.staging_tree,"Tracker clone admission exhausts before mutating current binding/offset");foreach(&pin:pins[:pin_count])pin.release()!!;
 f.scroll.scroll_to_top_of_item(5)!!;f.fail=true;check(@fault_is(draw(f),LIST_BUILD_FAILED)&&f.scroll.info()!!.pending&&f.scroll.offset()!!.y==0&&!f.cached.info()!!.busy,"Failed row callback preserves pending request and prior committed offset");f.fail=false;draw(f)!!;
 f.incomplete=true;f.app.invalidate()!!;check(@fault_is(draw(f),el::WRONG_PHASE),"Incomplete materialization cannot enter candidate publication");f.incomplete=false;draw(f)!!;
 check(@fault_is(draw(f,0,1.5f,true),el::WRONG_PHASE)&&!f.tree.state.compose_depth,"Ordinary nested view layout stays rejected and scope/phase guards unwind");draw(f)!!;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  el::Node sibling=frame.add(frame.root()!!,el::box((el::Key)90,10).width(el::px(30)).absolute().left(el::px(65)).top(el::px(70)))!!;f.sibling=sibling.index;
  (void)f.cached.mount(frame,frame.root()!!,el::box((el::Key)2,60).width(el::px(60)).column(0,0))!!;frame.layout()!!;f.sibling_bounds=frame.bounds(sibling)!!;frame.prepaint()!!;frame.paint()!!;
  ulong revision=el::scroll_data(f.scroll)!!.revision;check(@fault_is(f.scroll.set_offset({0,10}),el::FRAME_BUSY)&&el::scroll_data(f.scroll)!!.revision==revision,"After-paint public request is blocked until current tracker publication finishes");frame.commit()!!;
 }!!;
 f.scroll.release()!!;draw(f,2)!!;check(f.cached.info()!!.valid,"Snapshot descriptor and current binding independently pin caller-released tracker for unchanged hit");
 f.tree.close()!!;f.cached.clear()!!;f.scrolls.close()!!;check(f.scrolls.closed,"Drained snapshot/binding pins allow scroll registry closure");
 // Registry already closed; finish other explicit resources without repeating it.
 f.cached.dispose();f.caches.close()!!;f.source.dispose();f.erased.close()!!;f.model.release()!!;f.models.close()!!;f.listener.dispose();f.listeners.close()!!;f.target.release()!!;f.targets.close()!!;f.focus.dispose();f.app.close()!!;active=null;mem::free(f);
}
fn void empty_measured()
{
 Fixture* f=mem::new(Fixture);f.init({.count=0,.measured=true});draw(f)!!;check(f.cached.info()!!.valid&&!f.samples&&!f.rows&&f.scroll.children_count()!!==0,"Empty measured list reaches explicit ready state without a representative borrow");draw(f)!!;check(f.cached.info()!!.hits==1&&!f.samples&&!f.rows,"Empty ready list reuses stable tracker/viewport metadata");f.close();mem::free(f);
}
fn void current_metadata()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;
 (void)f.tree.dispatch_event({.kind=input::Kind.MOVE,.x=5,.y=5})!!;check(f.events==1,"Materialized row listener receives actual current pointer event");
 f.focus.focus(&f.tree)!!;draw(f)!!;uint rows=f.rows;uint renders=f.renders;
 draw(f,3)!!;check(f.rows==rows&&f.renders==renders&&f.focus.is_focused(&f.tree)!!,"Unchanged hit rebuilds current focused-row association without invoking builder");
 (void)f.tree.dispatch_event({.kind=input::Kind.MOVE,.x=5,.y=5})!!;check(f.events==2&&f.tree.cursor_at(5,5)!!==cw::CursorStyle.IBEAM,"Reindexed retained row gets exactly one current listener/cursor contribution");
 views::CacheSnapshot* old=views::cache_access(f.cached)!!.snapshot;ulong epoch=f.tree.state.committed_epoch;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  el::Node sibling=frame.add(frame.root()!!,el::box((el::Key)90,10).width(el::px(30)).absolute().left(el::px(65)).top(el::px(70)))!!;f.sibling=sibling.index;
  (void)f.cached.mount(frame,frame.root()!!,el::box((el::Key)2,60).width(el::px(60)).column(0,0))!!;frame.layout()!!;f.sibling_bounds=frame.bounds(sibling)!!;frame.prepaint()!!;frame.paint()!!;
  // Checked public requests are FRAME_BUSY above. Controlled private fault
  // injection verifies the no-fail final guard for independent late revisions.
  el::scroll_data(f.scroll)!!.revision++;frame.commit()!!;
 }!!;
 check(f.tree.state.committed_epoch==epoch+1&&views::cache_access(f.cached)!!.snapshot==old&&f.cached.info()!!.dirty&&f.cached.info()!!.skip==views::CacheSkip.CHANGED_DURING_CAPTURE,"Late scroll revision keeps committed frame/old snapshot and dirties next reuse");
 draw(f)!!;check(f.renders==renders+1&&!f.cached.info()!!.dirty,"Following frame refreshes source rows after final revision mismatch");
 f.close();mem::free(f);
}
fn void run(){current_metadata();basics();measured_and_guards();failures_and_lifetime();empty_measured();io::printn("Uniform cache V244 passed: isolated cached layout, current tracker/row readiness and genuine unchanged-list render/measure reuse");}
