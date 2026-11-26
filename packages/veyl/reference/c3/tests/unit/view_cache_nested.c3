module view_cache_nested_checks;
import gpui @public,gpui::entity @public,gpui::globals,ui,ui::views @public,ui::view,ui::elements @public,ui::custom,ui::layout,gpu,input,input::listeners @public,input::listeners::capture;
import ui::accessibility @public,accessibility @public,text,image,platform,ownership,std::io,libc;
alias el=module ui::elements;alias entity=module gpui::entity;alias views=module ui::views;alias view=module ui::view;alias custom=module ui::custom;alias ls=module input::listeners;alias capture=module input::listeners::capture;alias ax=module accessibility;
excuse { NESTED_FAILURE }
struct Model {uint level,revision;}
struct Theme {uint color;}
struct PaintSource {uint value;}
struct Target {uint calls;}
struct Canvas {uint serial;}
struct Layout {uint value;}
struct Paint {uint value;}
struct Fixture
{
 gpui::App app;entity::Store{Model} models;entity::Entity{Model}[3] model;entity::Store{PaintSource} paint_models;entity::Entity{PaintSource} paint_source;
 entity::Store{Target} targets;entity::Entity{Target} target;ls::Registry listeners;ls::Listener listener;
 views::Registry erased;views::AnyView[3] source;views::CacheRegistry[2] registries;views::CachedView[3] cached;
 el::Tree tree;gpui::FocusHandle focus;image::Registry images;image::Owner picture;text::Font font;
 uint[3] renders;uint requests,measures,prepaints,paints,drops,events;bool fail_paint,fill_capacity,clock,cycle,defer_leaf,invalidate_paint;
 views::CacheOwner[256] pins;uint pin_count;
}
Fixture* active;
fn void check(bool value,String message){if(!value){io::eprintfn("NESTED CACHE V238 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Canvas.dispose(&self){active.drops++;*self={};}
fn custom::Layout{Canvas,Layout,Paint}? request(Canvas* value,el::CustomContext context){active.requests++;return {.intrinsic={12,9},.state={1}};}
fn ui::layout::Size? measure(Canvas* value,Layout* layout,el::CustomContext context,ui::layout::Measurement input){active.measures++;return {12,9};}
fn Paint? prepaint(Canvas* value,Layout* layout,el::CustomContext context){active.prepaints++;return {1};}
fn void? paint(Canvas* value,Layout* layout,Paint* state,el::CustomContext context)
{
 Fixture* f=active;PaintSource source=f.paint_source.read(context.frame.tree.app)!;Theme theme=globals::get{Theme}(context.frame.tree.app)!;f.paints++;
 context.quad({1,1,7,5},ui::rgb(theme.color))!;
 if(f.clock)(void)context.frame.tree.app.now()!;
 if(f.fill_capacity)
 {
  f.fill_capacity=false;
  while(f.pin_count<f.pins.len){views::CacheOwner pin=f.cached[2].token.clone() ?? {};if(!pin.registry)break;f.pins[f.pin_count++]=pin;}
  check(f.pin_count>1,"Late capacity injection acquired independent leases");f.pins[--f.pin_count].release()!;
 }
 if(f.invalidate_paint){f.invalidate_paint=false;f.app.invalidate()!;}
 if(f.fail_paint)return NESTED_FAILURE~;
}
fn custom::Callbacks{Canvas,Layout,Paint} callbacks(){return {.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};}
fn void? event(capture::View{Target,uint} capture,entity::Context{Target} target,ls::Control control,ls::Event event)
{active.events++;Target value=target.read()!;value.calls++;target.set(value)!;}
fn el::Element wrapper(uint key,float height){return el::box((el::Key)key,height).width(el::px(80)).column(0,0).clip();}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
 Fixture* f=active;Model value=model.read()!;f.renders[value.level]++;
 if(value.level<2)
 {
  (void)f.cached[value.level+1].mount(builder.frame,builder.root()!,wrapper(10+value.level,60.0f-(float)value.level*10.0f))!;
  return;
 }
 el::Element button=el::box((el::Key)30,20).width(el::px(70)).bg(value.revision?ui::rgb(0xff3300):ui::rgb(0x224466)).track_focus(f.focus).listen(f.listener)!.accessible_button("Nested").accessibility_id("nested");
 (void)builder.add(button)!;
 (void)builder.add(el::box((el::Key)31,18).width(el::px(70)).shaped_label("A",13.5f,ui::rgb(0xffffff)).font(f.font))!;
 (void)builder.add(el::box((el::Key)32,7).width(el::px(12)).picture(f.picture))!;
 Canvas canvas={1};el::Node node=custom::adopt{Canvas,Layout,Paint}(builder.frame,builder.root()!,el::box((el::Key)33,9).width(el::px(20)),&canvas,callbacks())!;
 if(f.defer_leaf)builder.defer_draw(node)!;
 if(f.cycle)(void)f.cached[0].mount(builder.frame,builder.root()!,wrapper(99,10))!;
}
fn void Fixture.init(&self)
{
 self.app.init()!!;globals::set{Theme}(&self.app,{0x00dd33})!!;self.models.init(&self.app)!!;self.paint_models.init(&self.app)!!;self.paint_source=self.paint_models.new({1})!!;
 self.targets.init(&self.app)!!;self.target=self.targets.new({})!!;self.listeners.init(&self.app)!!;self.listener=capture::bind{Target,uint}(&self.listeners,ls::mouse_down(),self.target.downgrade()!!,0,&event)!!;
 self.erased.init(&self.app)!!;self.registries[0].init(&self.app)!!;self.registries[1].init(&self.app)!!;self.tree.init(&self.app)!!;self.tree.enable_accessibility("Nested")!!;(void)self.tree.request_accessibility(true)!!;
 self.focus=self.app.focus_handle()!!;self.focus.set_tab_stop(true)!!;self.images.init()!!;char[8] pixels={255,0,0,255,0,250,0,255};self.picture=image::rgba(&self.images,2,1,pixels[..])!!;
 self.font=text::font(platform::capabilities().shaped_text?"Segoe UI":"GPUI-C3-MetricsProbe")!!;
 for(uint i=0;i<3;i++){self.model[i]=self.models.new({i,0})!!;view::View{Model} typed=view::clone_entity{Model}(&self.app,self.model[i],&render)!!;self.source[i]=view::erase{Model}(&self.erased,&typed)!!;self.cached[i]=self.registries[i?1:0].cache_clone(self.source[i])!!;}
 active=self;
}
fn void Fixture.close(&self)
{
 foreach(&pin:self.pins[:self.pin_count])pin.release()!!;self.pin_count=0;self.tree.close()!!;
 self.cached[0].dispose();self.cached[1].dispose();self.cached[2].dispose();self.registries[0].close()!!;self.registries[1].close()!!;
 foreach(&owner:self.source)owner.dispose();self.erased.close()!!;foreach(&model:self.model)model.release()!!;self.models.close()!!;
 self.listener.dispose();self.listeners.close()!!;self.target.release()!!;self.targets.close()!!;self.picture.release()!!;self.images.close()!!;self.focus.dispose();self.paint_source.release()!!;self.paint_models.close()!!;self.app.close()!!;active=null;
}
fn void? draw(Fixture* f,float scale=1,float opacity=1,bool prefix=false)
{
 active=f;f.tree.state.device_scale=scale;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0).opacity(opacity);el::Frame frame)
 {
  if(prefix)(void)frame.add(frame.root()!,el::box((el::Key)77,0).width(el::px(0)))!;
  (void)f.cached[0].mount(frame,frame.root()!,wrapper(2,80))!;frame.finish()!;
 }!;
}
fn void update(Fixture* f,uint index)
{f.model[index].@update(&f.app;entity::Context{Model} model){Model value=model.read()!!;value.revision++;model.set(value)!!;}!!;}
fn void basic_and_dependencies()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f,1.5f)!!;
 check(f.cached[0].info()!!.valid&&f.cached[1].info()!!.valid&&f.cached[2].info()!!.valid,"Cold three-level nested caches stage deepest-first and retain real flattened output");
 views::CacheData* parent=views::cache_access(f.cached[0])!!;check(parent.snapshot.children.len==2&&parent.snapshot.reads.entity_count>=4&&parent.snapshot.reads.global_count==1,"Parent owns all descendant cache pins and transitive render plus late-paint dependencies");
 char[] old_text=mem::new_array(char,text::WIDTH*text::HEIGHT);defer mem::free(old_text);char[] old_image=mem::new_array(char,image::WIDTH*image::HEIGHT*4);defer mem::free(old_image);
 foreach(i,value:f.tree.text_pixels()!!)old_text[i]=value;foreach(i,value:f.tree.image_pixels()!!)old_image[i]=value;
 gpu::Quad[64] original;sz count=f.tree.quads()!!.len;foreach(i,quad:f.tree.quads()!!)original[i]=quad;el::ElementId button=f.tree.hit(5,5)!!.id;
 uint requests=f.requests;uint measures=f.measures;f.app.capture={.active=true,.recording=true};draw(f,1.5f,1,true)!!;
 check(f.app.capture.reads.entity_count>=4&&f.app.capture.reads.global_count==1,"Outer hit restores transitive subscriptions into the enclosing Window read range");f.app.capture={};
 check(f.renders[0]==1&&f.renders[1]==1&&f.renders[2]==1&&f.requests==requests&&f.measures==measures&&f.prepaints==1&&f.paints==1&&f.drops==1&&f.cached[0].info()!!.hits==1,"Clean outer hit skips actual nested render/layout/request/prepaint/paint callbacks");
 check(f.tree.hit(5,5)!!.id.equals(button)&&f.tree.quads()!!.len==count,"Shifted node slots retain keyed descendant identity and committed hit output");
 foreach(i,quad:f.tree.quads()!!)check(quad.x==original[i].x&&quad.y==original[i].y&&quad.width==original[i].width&&quad.height==original[i].height&&quad.r==original[i].r&&quad.g==original[i].g&&quad.b==original[i].b,"Flattened replay preserves actual physical geometry/color without double density or ancestor opacity");
 bool text_seen=false;bool image_seen=false;
 foreach(i,q:f.tree.quads()!!)
 {
  if(q.image_mode!=0&&q.image_mode!=1)continue;
  if(!q.image_mode&&q.uw<=1)continue;
  gpu::Quad before=original[i];uint channels=q.image_mode==1?4:1;uint width=q.image_mode==1?image::WIDTH:text::WIDTH;
  char[] previous=q.image_mode==1?old_image:old_text;char[] current=q.image_mode==1?f.tree.image_pixels()!!:f.tree.text_pixels()!!;
  for(uint y=0;y<=(uint)q.vh;y++)for(uint x=0;x<=(uint)q.uw;x++)for(uint c=0;c<channels;c++)
  {
   uint old_at=(((uint)before.v+y)*width+(uint)before.u+x)*channels+c;uint new_at=(((uint)q.v+y)*width+(uint)q.u+x)*channels+c;
   check(previous[old_at]==current[new_at],"Nested flattened text-mask/RGBA imports preserve every actual sampled texel after UV rebasing");
  }
  if(q.image_mode==1){image_seen=true;}else{text_seen=true;}
 }
 check(text_seen&&image_seen,"Nested acceptance contains genuine text-mask and RGBA packets");
 update(f,0);draw(f,1.5f)!!;check(f.renders[0]==2&&f.renders[1]==2&&f.renders[2]==2,"Pinned missed-ancestor refreshing policy forces every nested child to refresh");
 f.paint_source.@update(&f.app;entity::Context{PaintSource} model){model.set({2})!!;}!!;draw(f,1.5f)!!;check(f.renders[0]==3,"Grandchild paint-only entity invalidates outer dependency range");
 globals::set{Theme}(&f.app,{0x8844ff})!!;draw(f,1.5f)!!;check(f.renders[0]==4,"Grandchild paint-only global invalidates outer range");
 f.cached[2].clear()!!;draw(f,1.5f)!!;check(f.renders[0]==5,"Manual child clear epoch forces outer miss without an App notification");
 draw(f,2)!!;check(f.renders[0]==6,"Density changes refresh nested masks and layouts");draw(f,2,0.5f)!!;check(f.renders[0]==7,"Ancestor opacity remains an exact nested cache key");
 draw(f,2,0.5f)!!;check(f.renders[0]==7,"Same fractional/physical key genuinely reuses nested output");
 (void)f.tree.dispatch({.kind=input::Kind.PRESS,.x=5,.y=5,.button=input::MouseButton.LEFT})!!;check(f.events==1,"Outer hit rebuilds current generic listener owner/dispatch metadata");
 f.tree.focus_next()!!;check(f.focus.is_focused(&f.tree)!!,"Outer hit rebuilds current committed tab/focus metadata");
 f.close();mem::free(f);
}
fn void failures_and_owners()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;views::CacheSnapshot* old=views::cache_access(f.cached[0])!!.snapshot;ulong epoch=f.tree.state.committed_epoch;sz quads=f.tree.quads()!!.len;
 update(f,0);f.fail_paint=true;check(@fault_is(draw(f),NESTED_FAILURE)&&views::cache_access(f.cached[0])!!.snapshot==old&&f.tree.state.committed_epoch==epoch&&f.tree.quads()!!.len==quads,"Late descendant callback fault preserves parent/child snapshots and committed scene");f.fail_paint=false;
 foreach(value:f.cached)check(!value.info()!!.busy,"Fault releases every active nested frame pin/busy state");
 f.fill_capacity=true;check(@fault_is(draw(f),ownership::CAPACITY)&&views::cache_access(f.cached[0])!!.snapshot==old&&f.tree.state.committed_epoch==epoch,"Late partial child pin admission failure reverses staged owners without replacing prior banks");
 foreach(&pin:f.pins[:f.pin_count])pin.release()!!;f.pin_count=0;draw(f)!!;
 f.invalidate_paint=true;update(f,0);draw(f)!!;check(f.cached[0].info()!!.skip==views::CacheSkip.CHANGED_DURING_CAPTURE,"Late descendant invalidation cannot retain a stale ancestor capture");draw(f)!!;
 f.cycle=true;update(f,0);check(@fault_is(draw(f),views::CACHE_BUSY),"Recursive parent mount rejects before a retained cache cycle is created");f.cycle=false;draw(f)!!;
 f.clock=true;update(f,0);draw(f)!!;check(f.cached[0].info()!!.skip==views::CacheSkip.VOLATILE&&f.cached[1].info()!!.skip==views::CacheSkip.VOLATILE,"Grandchild clock volatility propagates to all cached ancestors");f.clock=false;
 f.defer_leaf=true;update(f,0);draw(f)!!;check(f.cached[0].info()!!.valid&&f.cached[0].info()!!.skip==views::CacheSkip.NONE,"Nested deferred descendant stages aggregate parent/child paint pieces");uint paints=f.paints;ulong hits=f.cached[0].info()!!.hits;draw(f)!!;check(f.paints==paints&&f.cached[0].info()!!.hits==hits+1,"Nested deferred hit replays actual pixels/current metadata without phase callbacks");f.defer_leaf=false;update(f,0);draw(f)!!;
 // Parent snapshots independently pin descendant cache resources across registries.
 f.cached[1].dispose();f.cached[2].dispose();check(@fault_is(f.registries[1].close(),ownership::OWNERS_REMAIN),"Parent snapshot pins prevent child registry closure after caller child owners release");
 draw(f)!!;check(f.cached[0].info()!!.valid,"Clean outer replay remains valid through explicit child pins after caller owner release");
 f.cached[0].clear()!!;f.registries[1].close()!!;
 // close() already closed this child registry, so finish remaining owners directly.
 f.tree.close()!!;f.cached[0].dispose();f.registries[0].close()!!;foreach(&owner:f.source)owner.dispose();f.erased.close()!!;foreach(&model:f.model)model.release()!!;f.models.close()!!;
 f.listener.dispose();f.listeners.close()!!;f.target.release()!!;f.targets.close()!!;f.picture.release()!!;f.images.close()!!;f.focus.dispose();f.paint_source.release()!!;f.paint_models.close()!!;f.app.close()!!;active=null;mem::free(f);
}
fn void staged_clear_and_epoch()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;
 // A true missed ancestor mounts every nested record until final publication.
 update(f,0);
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  (void)f.cached[0].mount(frame,frame.root()!!,wrapper(2,80))!!;frame.layout()!!;frame.prepaint()!!;frame.paint()!!;
  check(@fault_is(f.cached[1].clear(),views::CACHE_BUSY)&&@fault_is(f.cached[2].clear(),views::CACHE_BUSY),"Child and grandchild public clear remain blocked after snapshot staging through commit");frame.commit()!!;
 }!!;
 views::CacheSnapshot* old=views::cache_access(f.cached[0])!!.snapshot;ulong epoch=f.tree.state.committed_epoch;
 // A flattened hit has no active descendant record: clear is permitted and the
 // final no-fail check schedules a fresh frame without rolling back this one.
 f.app.dirty=false;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  (void)f.cached[0].mount(frame,frame.root()!!,wrapper(2,80))!!;frame.layout()!!;frame.prepaint()!!;frame.paint()!!;
  check(!f.cached[2].info()!!.busy,"Flattened hit borrows checked snapshot pin without an active child mount");f.cached[2].clear()!!;frame.commit()!!;
 }!!;
 check(f.tree.state.committed_epoch>epoch&&views::cache_access(f.cached[0])!!.snapshot==old&&f.cached[0].info()!!.dirty&&f.app.dirty,"Late public grandchild clear keeps committed visual/snapshot and requests next frame");draw(f)!!;
 old=views::cache_access(f.cached[0])!!.snapshot;update(f,0);epoch=f.tree.state.committed_epoch;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  (void)f.cached[0].mount(frame,frame.root()!!,wrapper(2,80))!!;frame.layout()!!;frame.prepaint()!!;frame.paint()!!;
  // Private fault injection simulates an independent child invalidation after
  // all candidate admissions, without an ALL notification already dirtying root.
  views::cache_access(f.cached[2])!!.epoch++;
  frame.commit()!!;
 }!!;
 check(f.tree.state.committed_epoch>epoch&&views::cache_access(f.cached[0])!!.snapshot==old&&f.cached[0].info()!!.dirty,"Final child epoch mismatch discards only staged cache candidate, preserving old snapshot and successful frame");draw(f)!!;
 f.close();mem::free(f);
}
fn void historical_cycle_guard()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;
 views::CacheData* parent=views::cache_access(f.cached[0])!!;views::CacheData* grandchild=views::cache_access(f.cached[2])!!;views::CacheSnapshot* old=parent.snapshot;
 check(views::cache_reaches(parent,grandchild)!!&&!views::cache_reaches(grandchild,parent)!!,"Checked historical graph contains parent-to-grandchild pins across registries");
 // Clearing/rebinding the child keeps the old parent snapshot and its resource
 // pin alive. Reverse nesting in another Tree cannot close that historical cycle.
 f.cached[2].clear()!!;el::Tree other;other.init(&f.app)!!;f.cycle=true;
 fault rejected;
 other.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {
  (void)f.cached[2].mount(frame,frame.root()!!,wrapper(2,80))!!;
  if(catch error=frame.finish())rejected=error;
 }!!;
 check(rejected==views::CACHE_ALREADY_BOUND&&parent.snapshot==old&&!f.cached[0].info()!!.busy&&!f.cached[2].info()!!.busy,"Previously retained cross-registry reverse cycle rejects via checked binding before acquiring cyclic snapshot pins");
 f.cycle=false;other.close()!!;draw(f)!!;f.close();mem::free(f);
}
fn void run(){basic_and_dependencies();failures_and_owners();staged_clear_and_epoch();historical_cycle_guard();io::printn("Nested cache V238 passed: checked child pins/epochs, source refresh policy, real work replay and transitive dependencies/failure rollback");}
