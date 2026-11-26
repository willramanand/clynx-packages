module view_cache_deferred_checks;
import accessibility @public,ui::accessibility @public,gpui @public,gpui::entity @public,ui,ui::views @public,ui::view,ui::elements @public,ui::custom,ui::layout,input,input::context,input::listeners @public,input::listeners::capture,platform::windowing,platform,text,image,gpu,ownership,std::math,std::io,libc;
alias ax=module accessibility;alias entity=module gpui::entity;alias el=module ui::elements;alias views=module ui::views;alias view=module ui::view;alias custom=module ui::custom;alias ls=module input::listeners;alias capture=module input::listeners::capture;alias cw=module platform::windowing;alias kc=module input::context;
excuse { DEFERRED_FAILURE }
struct Model {uint level,revision;}
struct Target {uint calls;}

struct Payload {Fixture* f;uint tag;bool live;}
struct Canvas {Fixture* f;uint tag;}
struct Layout {uint value;}
struct Paint {uint value;}
struct Fixture
{
 gpui::App app;entity::Store{Model} models;entity::Entity{Model}[3] model;entity::Store{Target} targets;entity::Entity{Target} target;
 views::Registry erased;views::CacheRegistry caches;views::AnyView[3] source;views::CachedView[3] cached;el::Tree tree;
 ls::Registry listeners;ls::Listener[4] listener;gpui::FocusHandle focus;image::Registry images;image::Owner picture;text::Font font;
 uint[3] renders;uint[4] requests,prepaints,paints,drops;uint[32] prepaint_order,paint_order,events;uint prepaint_count,paint_count,event_count,owners,clones,handler_drops;
 uint repeated;bool fail_paint,imperative,empty_main,fill_scene,zero_clip;uint filler_drops;
}
Fixture* active;
fn void check(bool value,String message){if(!value){io::eprintfn("DEFERRED CACHE V242 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void Payload.dispose(&self){if(self.live){self.f.owners--;self.f.handler_drops++;*self={};}}
fn Payload? Payload.clone(self){self.f.owners++;self.f.clones++;return self;}
fn void Canvas.dispose(&self){if(self.f){self.f.drops[self.tag]++;*self={};}}
fn custom::Layout{Canvas,Layout,Paint}? request(Canvas* source,el::CustomContext context){source.f.requests[source.tag]++;return {.intrinsic={8,8},.state={1}};}
fn ui::layout::Size? measure(Canvas* source,Layout* layout,el::CustomContext context,ui::layout::Measurement input){return {8,8};}
fn Paint? prepaint(Canvas* source,Layout* layout,el::CustomContext context){Fixture* f=source.f;f.prepaints[source.tag]++;f.prepaint_order[f.prepaint_count++]=source.tag;return {1};}
fn void? paint(Canvas* source,Layout* layout,Paint* paint,el::CustomContext context)
{
 Fixture* f=source.f;f.paints[source.tag]++;f.paint_order[f.paint_count++]=source.tag;
 context.quad({1,1,4,4},ui::rgb(0x00aabb))!;
 if(f.imperative&&source.tag==2)context.window_cursor(cw::CursorStyle.OPERATION_NOT_ALLOWED)!;
 if(f.fail_paint&&source.tag==2)return DEFERRED_FAILURE~;
 for(uint i=0;i<f.repeated;i++)context.quad({1,1,1,1},ui::rgb(0x00aabb))!;
}
struct Filler {Fixture* f;}
fn void Filler.dispose(&self){if(self.f){self.f.filler_drops++;*self={};}}
fn custom::Layout{Filler,Layout,Paint}? filler_request(Filler* source,el::CustomContext context){return {.intrinsic={1,1},.state={1}};}
fn Paint? filler_prepaint(Filler* source,Layout* layout,el::CustomContext context){return {1};}
fn void? filler_paint(Filler* source,Layout* layout,Paint* state,el::CustomContext context)
{for(uint i=0;i<8190;i++)context.quad({0,0,1,1},ui::rgb(0xffffff))!;}
fn custom::Callbacks{Filler,Layout,Paint} filler_callbacks(){return {.request=&filler_request,.prepaint=&filler_prepaint,.paint=&filler_paint};}
fn custom::Callbacks{Canvas,Layout,Paint} callbacks(){return {.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};}
fn void? listener(capture::View{Target,Payload} capture,entity::Context{Target} target,ls::Control control,ls::Event event)
{Payload value=capture.clone_owned()!;defer value.dispose();value.f.events[value.f.event_count++]=value.tag;}
fn el::Element wrapper(uint key){return el::box((el::Key)key,80).width(el::px(80)).column(0,0).clip();}
fn void? canvas(Fixture* f,el::ComposeContext builder,el::Node parent,uint tag,uint key)
{Canvas source={f,tag};(void)custom::adopt{Canvas,Layout,Paint}(builder.frame,parent,el::box((el::Key)key,8).width(el::px(8)).absolute().left(el::px(0)).top(el::px(8)),&source,callbacks())!;}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
 Fixture* f=active;Model value=model.read()!;f.renders[value.level]++;
 if(value.level<2){el::Element style=wrapper(10+value.level);if(value.level==1)style=style.opacity(0.75f);(void)f.cached[value.level+1].mount(builder.frame,builder.root()!,style)!;return;}
 if(!f.empty_main)
 {
  (void)builder.add(el::box((el::Key)20,40).width(el::px(70)).bg(ui::rgb(0x112244)))!;
  (void)builder.add(el::box((el::Key)21,18).width(el::px(70)).absolute().left(el::px(0)).top(el::px(0)).shaped_label("A",13.5f,ui::rgb(0xffffff)).font(f.font))!;
  canvas(f,builder,builder.root()!,0,22)!;
 }
 el::Node low=builder.add(el::box((el::Key)30,25).width(el::px(35)).column(0,0).absolute().left(el::px(10)).top(el::px(10)).clip().opacity(0.5f).bg(ui::rgb(0xdd2200)).on_click((ui::Action)12).cursor(cw::CursorStyle.IBEAM).accessible_button("Low").accessibility_id("low").listen(f.listener[0])!)!;
 builder.defer_draw(low,{.priority=2})!;canvas(f,builder,low,1,31)!;
 (void)builder.child(low,el::box((el::Key)32,7).width(el::px(12)).absolute().left(el::px(0)).top(el::px(0)).picture(f.picture))!;
 el::Node nested=builder.child(low,el::box((el::Key)33,8).width(el::px(8)).column(0,0).absolute().left(el::px(40)).top(el::px(0)).bg(ui::rgb(0xeecc00)).on_click((ui::Action)13).cursor(cw::CursorStyle.RESIZE_ROW).accessible_button("Nested").accessibility_id("nested").listen(f.listener[2])!)!;
 builder.defer_draw(nested,{.priority=1})!;canvas(f,builder,nested,3,34)!;
 el::Node high=builder.add(el::box((el::Key)40,25).width(el::px(35)).column(0,0).absolute().left(el::px(20)).top(el::px(20)).opacity(0.5f).bg(ui::rgb(0x22bb00)).on_click((ui::Action)14).track_focus(f.focus).cursor(cw::CursorStyle.CROSSHAIR).accessible_button("High").accessibility_id("high").listen(f.listener[1])!)!;
 builder.defer_draw(high,{.priority=8,.clip={22,22,f.zero_clip?0.0f:18.0f,12},.has_clip=true})!;canvas(f,builder,high,2,41)!;
 kc::KeyContext context=kc::parse_context("Editor mode=insert")!;builder.frame.named_context(high,&context)!;
}
fn void Fixture.init(&self)
{
 self.app.init()!!;self.models.init(&self.app)!!;self.targets.init(&self.app)!!;self.target=self.targets.new({})!!;self.erased.init(&self.app)!!;self.caches.init(&self.app)!!;self.listeners.init(&self.app)!!;self.tree.init(&self.app,el::LEGACY_TREE_LIMITS)!!;self.tree.enable_accessibility("Deferred cache")!!;(void)self.tree.request_accessibility(true)!!;
 self.focus=self.app.focus_handle()!!;self.focus.set_tab_stop(true)!!;self.images.init()!!;char[8] pixels={255,0,0,255,0,255,33,128};self.picture=image::rgba(&self.images,2,1,pixels[..])!!;self.font=text::font(platform::capabilities().shaped_text?"Segoe UI":"GPUI-C3-MetricsProbe")!!;
 for(uint i=0;i<4;i++){self.owners++;Payload value={self,i+1,true};self.listener[i]=capture::adopt{Target,Payload}(&self.listeners,ls::mouse_move(),self.target.downgrade()!!,&value,&listener)!!;}
 for(uint i=0;i<3;i++){self.model[i]=self.models.new({i,0})!!;view::View{Model} typed=view::clone_entity{Model}(&self.app,self.model[i],&render)!!;self.source[i]=view::erase{Model}(&self.erased,&typed)!!;self.cached[i]=self.caches.cache_clone(self.source[i])!!;}
 active=self;
}
fn void Fixture.close(&self)
{
 self.tree.close()!!;foreach(&cached:self.cached)cached.dispose();self.caches.close()!!;foreach(&source:self.source)source.dispose();self.erased.close()!!;foreach(&model:self.model)model.release()!!;self.models.close()!!;
 foreach(&listener:self.listener)listener.dispose();check(!self.owners&&self.handler_drops==4+self.clones,"Every stored handler resource/explicit callback clone disposes exactly once");self.listeners.close()!!;self.target.release()!!;self.targets.close()!!;self.focus.dispose();self.picture.release()!!;self.images.close()!!;self.app.close()!!;active=null;
}
fn void? draw(Fixture* f,float scale=1.5f,float opacity=0.8f,uint outside_priority=5,uint prefix=0)
{
 active=f;f.tree.state.device_scale=scale;f.prepaint_count=0;f.paint_count=0;
 f.tree.@frame({0,0,100,100},el::box((el::Key)1,0).column(0,0).opacity(opacity);el::Frame frame)
 {
  for(uint i=0;i<prefix;i++)(void)frame.add(frame.root()!,el::box((el::Key)(100+i),0).width(el::px(0)))!;
  (void)f.cached[0].mount(frame,frame.root()!,wrapper(2))!;
  (void)frame.add(frame.root()!,el::box((el::Key)80,5).width(el::px(90)).absolute().left(el::px(0)).top(el::px(50)).bg(ui::rgb(0x445566)))!;
  el::Node outside=frame.add(frame.root()!,el::box((el::Key)90,20).width(el::px(35)).column(0,0).absolute().left(el::px(15)).top(el::px(15)).bg(ui::rgb(0x660099)).on_click((ui::Action)99).cursor(cw::CursorStyle.OPEN_HAND).accessible_button("External").accessibility_id("external").listen(f.listener[3])!)!;
  frame.defer_draw(outside,{.priority=outside_priority})!;
  if(f.fill_scene){Filler source={f};(void)custom::adopt{Filler,Layout,Paint}(frame,frame.root()!,el::box((el::Key)95,1).width(el::px(1)).absolute().left(el::px(70)).top(el::px(70)),&source,filler_callbacks())!;}
  frame.finish()!;
 }!;
}
fn void phases(Fixture* f)
{
 check(f.prepaint_count==4&&f.prepaint_order[0]==0&&f.prepaint_order[1]==1&&f.prepaint_order[2]==2&&f.prepaint_order[3]==3,"Source prepaint rounds process nested deferred subtree in later round");
 check(f.paint_count==4&&f.paint_order[0]==0&&f.paint_order[1]==3&&f.paint_order[2]==1&&f.paint_order[3]==2,"Source global stable priority paints nested/low/high custom regions once");
}
fn ax::NodeId named(ax::Snapshot* snapshot,String name)
{ax::NodeId found=ax::ROOT;uint count;foreach(node:snapshot.data.nodes[:snapshot.data.count])if(snapshot.has_string(node.id,ax::StringProperty.AUTHOR_ID)!!&&snapshot.string(node.id,ax::StringProperty.AUTHOR_ID)!!==name){found=node.id;count++;}check(count==1,"Exactly one current semantic node exists for each deferred author identity");return found;}
fn void reuse_and_order()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;phases(f);check(f.cached[0].info()!!.valid&&f.cached[1].info()!!.valid&&f.cached[2].info()!!.valid,"Deep nested source refresh captures normal plus three disjoint overlay pieces");
 ax::Snapshot* semantic=mem::new(ax::Snapshot);defer mem::free(semantic);f.tree.copy_accessibility_snapshot(semantic)!!;ax::NodeId semantic_id=named(semantic,"high");ulong revision=semantic.revision;
 views::CacheSnapshot* snapshot=views::cache_access(f.cached[0])!!.snapshot;check(snapshot.pieces.len==4&&views::valid_cache_pieces(snapshot),"Snapshot-local piece offsets cover one aggregate pixel/quad allocation");
 gpu::Quad[128] original;sz count=f.tree.quads()!!.len;foreach(i,q:f.tree.quads()!!)original[i]=q;
 char[] old_text=mem::new_array(char,text::WIDTH*text::HEIGHT);defer mem::free(old_text);char[] old_image=mem::new_array(char,image::WIDTH*image::HEIGHT*4);defer mem::free(old_image);foreach(i,b:f.tree.text_pixels()!!)old_text[i]=b;foreach(i,b:f.tree.image_pixels()!!)old_image[i]=b;
 el::ElementId high=f.tree.hit(25,25)!!.id;el::ElementId low=f.tree.hit(12,25)!!.id;el::ElementId nested=f.tree.hit(52,12)!!.id;
 check(high.equals(el::focus_binding(f.tree.state,f.focus.downgrade()!!))&&f.tree.cursor_at(25,25)!!==cw::CursorStyle.CROSSHAIR&&f.tree.hit(21,21)!!.action==(ui::Action)99,"Current top overlay hit/cursor respects source explicit clip and global priority");
 draw(f,1.5f,0.8f,5,2)!!;
 check(f.renders[0]==1&&f.renders[1]==1&&f.renders[2]==1&&!f.prepaint_count&&!f.paint_count&&f.cached[0].info()!!.hits==1,"Clean outer hit skips every real nested callback while replaying separate pieces");
 check(f.tree.quads()!!.len==count&&f.tree.hit(25,25)!!.id.equals(high)&&f.tree.hit(52,12)!!.id.equals(nested)&&f.tree.state.cursors.count==4&&f.tree.state.tab_order.banks[f.tree.state.tab_order.current].count==4,"Shifted indexes rebuild exactly one cursor/tab/hit contribution per deferred root");
 f.tree.copy_accessibility_snapshot(semantic)!!;check(named(semantic,"high")==semantic_id&&semantic.revision==revision+1,"Deferred piece replay rebuilds fresh semantic bank/revision with stable keyed identity");
 bool mask=false;bool rgba=false;
 foreach(i,q:f.tree.quads()!!)
 {
  gpu::Quad before=original[i];check(q.x==before.x&&q.y==before.y&&q.width==before.width&&q.height==before.height&&q.r==before.r&&q.g==before.g&&q.b==before.b&&q.a==before.a,"Global normal/deferred order preserves original physical geometry/color/opacity without double scaling");
  if(q.image_mode!=0&&q.image_mode!=1)continue;if(!q.image_mode&&q.uw<=1)continue;
  uint channels=q.image_mode==1?4:1;uint width=q.image_mode==1?image::WIDTH:text::WIDTH;char[] old=q.image_mode==1?old_image:old_text;char[] current=q.image_mode==1?f.tree.image_pixels()!!:f.tree.text_pixels()!!;
  for(uint y=0;y<=(uint)q.vh;y++)for(uint x=0;x<=(uint)q.uw;x++)for(uint c=0;c<channels;c++)check(old[(((uint)before.v+y)*width+(uint)before.u+x)*channels+c]==current[(((uint)q.v+y)*width+(uint)q.u+x)*channels+c],"Every sampled disjoint text-mask/RGBA texel survives one aggregate import");
  if(q.image_mode==1){rgba=true;}else{mask=true;}
 }
 check(mask&&rgba,"Acceptance contains genuine normal text-mask and deferred RGBA pixels");
 draw(f,1.5f,0.8f,9,3)!!;check(f.renders[0]==1&&f.tree.hit(25,25)!!.action==(ui::Action)99&&f.tree.cursor_at(25,25)!!==cw::CursorStyle.OPEN_HAND,"External deferred priority changes reuse cache while fresh global ordering changes top hit/cursor");
 draw(f)!!;f.event_count=0;(void)f.tree.dispatch({.kind=input::Kind.MOVE,.x=25,.y=25})!!;
 check(f.event_count==3&&f.events[0]==2&&f.events[1]==4&&f.events[2]==1,"Current callback bank visits high/external/low exactly once in fresh reverse paint order");
 f.tree.focus_next()!!;check(f.tree.focused()!!.equals(nested),"Tab registration follows actual deferred paint order, not saved descriptor indexes");
 f.model[2].@update(&f.app;entity::Context{Model} model){model.set({2,1})!!;}!!;draw(f,2,0.5f)!!;check(f.renders[0]==2&&f.renders[1]==2&&f.renders[2]==2,"Dependency/density/opacity change forces source-correct refresh through all nested roots");
 f.close();mem::free(f);
}
fn void failures_and_budget()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;views::CacheSnapshot* old=views::cache_access(f.cached[0])!!.snapshot;ulong epoch=f.tree.state.committed_epoch;sz count=f.tree.quads()!!.len;
 check(@fault_is(draw(f,1.5f,0.8f,5,55),el::CAPACITY)&&views::cache_access(f.cached[0])!!.snapshot==old&&f.tree.state.committed_epoch==epoch&&f.tree.quads()!!.len==count,"Partial piece/description admission failure preserves old banks and drains borrowed slices once");draw(f)!!;epoch=f.tree.state.committed_epoch;
 f.fail_paint=true;f.app.invalidate()!!;check(@fault_is(draw(f),DEFERRED_FAILURE)&&views::cache_access(f.cached[0])!!.snapshot==old&&f.tree.state.committed_epoch==epoch,"Late overlay callback fault preserves prior snapshot/scene");f.fail_paint=false;draw(f)!!;
 epoch=f.tree.state.committed_epoch;old=views::cache_access(f.cached[0])!!.snapshot;f.fill_scene=true;
 check(@fault_is(draw(f),ui::SCENE_FULL)&&f.tree.state.committed_epoch==epoch&&views::cache_access(f.cached[0])!!.snapshot==old&&f.tree.state.cursors.count==4&&f.filler_drops==1,"Scene exhaustion after partial normal replay preserves old overlay/cursor banks and releases one imported owner allocation");f.fill_scene=false;draw(f)!!;
 f.repeated=200;f.app.invalidate()!!;draw(f)!!;check(f.cached[2].info()!!.skip==views::CacheSkip.QUAD_BUDGET&&f.cached[0].info()!!.skip==views::CacheSkip.UNSUPPORTED&&f.tree.quads()!!.len>512,"Aggregate normal/deferred budget prevents retention although each individual piece is below512");
 f.repeated=0;f.imperative=true;f.app.invalidate()!!;draw(f)!!;check(f.cached[0].info()!!.skip==views::CacheSkip.UNSUPPORTED&&f.tree.cursor_at(1,1)!!==cw::CursorStyle.OPERATION_NOT_ALLOWED,"Imperative deferred window cursor side effect keeps all cached ancestors on normal render fallback");f.imperative=false;
 f.zero_clip=true;f.app.invalidate()!!;draw(f)!!;check(f.cached[0].info()!!.valid&&f.tree.state.cursors.count==3,"Clipped deferred region retains an empty piece without cursor contribution");uint zero_renders=f.renders[0];draw(f)!!;check(f.renders[0]==zero_renders&&f.tree.cursor_at(25,25)!!==cw::CursorStyle.OPEN_HAND,"Zero-length deferred piece replays once with current clipped metadata");f.zero_clip=false;
 f.empty_main=true;f.app.invalidate()!!;draw(f)!!;check(f.cached[0].info()!!.valid&&views::cache_access(f.cached[0])!!.snapshot.pieces[0].count==0,"Deferred-only subtree admits an empty main paint piece");uint renders=f.renders[0];draw(f)!!;check(f.renders[0]==renders&&f.tree.hit(25,25)!!.action==(ui::Action)14,"Empty main range never replays the whole aggregate before actual overlays");
 f.close();mem::free(f);
}
fn void atomic_packet_import()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;views::CacheSnapshot* snapshot=views::cache_access(f.cached[0])!!.snapshot;
 ui::Scene* probe=mem::new(ui::Scene);defer mem::free(probe);probe.images.x=image::WIDTH-1;probe.images.y=image::HEIGHT-1;probe.atlas.pixels[0]=42;
 // Deliberately reserve every overflow slot: a full inline shelf now spills
 // successfully unless the lazy page capacity is exhausted as well.
 probe.images.extra_count=image::EXTRA_PAGE_LIMIT;
 views::CacheRange[2] overlap={{0,1},{0,1}};views::CachePackets invalid;probe.count=1;check(@fault_is(views::capture_cache_ranges(probe,overlap[..],&invalid),ui::INVALID_RECT)&&!invalid.quads.len,"Overlapping source pieces reject before packet/output allocation");probe.count=0;
 uint tx=probe.atlas.x;uint ty=probe.atlas.y;uint ix=probe.images.x;uint iy=probe.images.y;gpu::Quad[] output;
 check(!views::import_cache_packets(probe,&snapshot.packets,&output)!!&&probe.atlas.x==tx&&probe.atlas.y==ty&&probe.images.x==ix&&probe.images.y==iy&&probe.images.extra_count==image::EXTRA_PAGE_LIMIT&&probe.atlas.pixels[0]==42&&!output.len,"Later deferred RGBA/page-capacity failure changes neither earlier normal mask pixels/packing nor output");
 views::CachePiece original=snapshot.pieces[1];snapshot.pieces[1].start++;
 check(@fault_is(draw(f),el::INVALID_ELEMENT)&&views::cache_access(f.cached[0])!!.snapshot==snapshot,"Invalid copied piece admission rejects without replacing snapshot/banks");snapshot.pieces[1]=original;draw(f)!!;
 f.close();mem::free(f);
}
fn void run(){reuse_and_order();failures_and_budget();atomic_packet_import();io::printn("Deferred cache V242 passed: aggregate disjoint pixel pieces, fresh queue/priority/metadata order and transactional owner/budget failures");}
