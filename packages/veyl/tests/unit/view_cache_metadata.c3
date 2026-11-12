// Actual retained cache hits with newly admitted listener/semantic banks.
// CPU-only: no OS windows/accessibility clients or copied native ABI.
module view_cache_metadata_checks;
import gpui @public,gpui::entity @public,ui,ui::views @public,ui::view,ui::elements @public,ui::dynamic @public;
import input,input::listeners @public,input::listeners::capture,ui::accessibility @public,ui::accessibility::capture,accessibility @public;
import gpu,ownership,std::io,libc;
alias entity=module gpui::entity;alias el=module ui::elements;alias views=module ui::views;alias view=module ui::view;
alias ls=module input::listeners;alias lc=module input::listeners::capture;alias sem=module ui::accessibility;alias sc=module ui::accessibility::capture;alias ax=module accessibility;
excuse { CALLBACK_FAULT }
fn void check(bool value,String message){if(!value){io::eprintfn("VIEW CACHE METADATA V235 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
struct Model {uint revision;bool relation;}
struct Target {uint calls;uint slot;ulong generation;}
struct Trace {uint renders,events,semantics,owners,drops,clones,resources;uint[64] tags;uint count;bool fail;}
struct Payload {Trace* trace;uint tag;bool live;}
fn void Payload.dispose(&self){if(self.live){self.trace.owners--;self.trace.drops++;*self={};}}
fn Payload? Payload.clone(self){self.trace.owners++;self.trace.clones++;return self;}
struct Fixture
{
 gpui::App app;entity::Store{Model} models;entity::Store{Target} targets;entity::Entity{Model} model;entity::Entity{Target} target;
 views::Registry erased;views::AnyView source;views::CacheRegistry caches;views::CachedView cached;el::Tree tree;
 ls::Registry listeners;sem::Registry handlers;ls::Listener mouse,click,key,clipped;sem::Handler handler;sem::Handler[1] root_handlers;gpui::FocusHandle focus;Trace trace;
}
Fixture* rendering;lc::View{Target,Payload} escaped_listener;sc::View{Target,Payload} escaped_handler;
fn void? mouse(lc::View{Target,Payload} capture,entity::Context{Target} target,ls::Control control,ls::Event event)
{
 Payload value=capture.clone_owned()!;defer value.dispose();escaped_listener=capture;Trace* trace=value.trace;trace.events++;trace.tags[trace.count++]=value.tag;
 Target state=target.read()!;state.calls++;state.slot=event.current.slot;state.generation=event.current.generation;target.set(state)!;
 if(trace.fail)return CALLBACK_FAULT~;
}
fn void? semantic(sc::View{Target,Payload} capture,entity::Context{Target} target,sem::Control control,sem::Event event)
{
 Payload value=capture.clone_owned()!;defer value.dispose();escaped_handler=capture;value.trace.semantics++;el::ElementId current=control.element()!;
 check(current.equals(event.element),"Current semantic action resolves newly committed keyed element");Target state=target.read()!;state.calls++;state.slot=current.slot;state.generation=current.generation;target.set(state)!;
 if(value.trace.fail)return CALLBACK_FAULT~;
}
fn el::Path external_path(){el::Path result={.depth=2};result.keys[0]=(el::Key)1;result.keys[1]=(el::Key)99;return result;}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
 Fixture* f=rendering;f.trace.renders++;Model state=model.read()!;
 sem::Semantics properties;if(state.relation)properties.relate(ax::RelationKind.DESCRIBED_BY,external_path())!;
 sem::Handler[1] handlers={f.handler};
 el::Element child=el::box((el::Key)10,22).width(el::px(60)).bg(state.revision?ui::rgb(0xff0000):ui::rgb(0x224466)).on_click((ui::Action)7).track_focus(f.focus).semantics(&properties).accessible_button("Run").accessibility_id("button").a11y_handlers(handlers[..])!;
 child=child.listen(f.click)!.listen(f.key)!;(void)builder.add(child)!;
 el::Node clipped=builder.add(el::box((el::Key)20,12).width(el::px(20)).column(0,0).clip())!;
 (void)builder.child(clipped,el::box((el::Key)21,10).width(el::px(20)).absolute().left(el::px(200)).bg(ui::rgb(0x00ff00)).listen(f.clipped)!.accessible_button("Clipped").accessibility_id("clipped"))!;
}
fn ls::Listener listener(Fixture* f,ls::Spec spec,uint tag)
{f.trace.owners++;f.trace.resources++;Payload value={&f.trace,tag,true};return lc::adopt{Target,Payload}(&f.listeners,spec,f.target.downgrade()!!,&value,&mouse)!!;}
fn void Fixture.init(&self)
{
 self.app.init()!!;self.models.init(&self.app)!!;self.targets.init(&self.app)!!;self.model=self.models.new({})!!;self.target=self.targets.new({})!!;
 self.listeners.init(&self.app)!!;self.handlers.init(&self.app)!!;self.focus=self.app.focus_handle()!!;
 self.mouse=listener(self,ls::mouse_move(),1);self.click=listener(self,ls::click(),2);self.key=listener(self,ls::key_down(),3);self.clipped=listener(self,ls::mouse_down(),4);
 self.trace.owners++;self.trace.resources++;Payload value={&self.trace,5,true};self.handler=sc::adopt{Target,Payload}(&self.handlers,ax::Action.CLICK,self.target.downgrade()!!,&value,&semantic)!!;
 self.root_handlers[0]=self.handler;
 self.erased.init(&self.app)!!;view::View{Model} typed=view::clone_entity{Model}(&self.app,self.model,&render)!!;self.source=view::erase{Model}(&self.erased,&typed)!!;
 self.caches.init(&self.app)!!;self.cached=self.caches.cache_clone(self.source)!!;self.tree.init(&self.app)!!;self.tree.enable_accessibility("Cached metadata")!!;(void)self.tree.request_accessibility(true)!!;
 rendering=self;
}
fn void Fixture.close(&self)
{
 self.tree.close()!!;self.cached.release()!!;self.caches.close()!!;self.source.release()!!;self.erased.close()!!;
 self.mouse.dispose();self.click.dispose();self.key.dispose();self.clipped.dispose();self.handler.dispose();self.focus.dispose();
 check(!self.trace.owners&&self.trace.drops==self.trace.resources+self.trace.clones,"Committed banks/cache descriptors retain leases, never duplicate adopted callback payload ownership");
 self.listeners.close()!!;self.handlers.close()!!;self.model.release()!!;if(self.target.store)self.target.release()!!;self.models.close()!!;self.targets.close()!!;self.app.close()!!;rendering=null;
}
fn el::Element wrapper(Fixture* f,String name="Root")
{return el::box((el::Key)2,60).width(el::px(100)).column(0,0).clip().listen(f.mouse)!!.accessible_button(name).accessibility_id("root").a11y_handlers(f.root_handlers[..])!!;}
fn void? draw(Fixture* f,bool prefix=false,bool external=true,float scale=1,float opacity=1,String root_name="Root")
{
 rendering=f;f.tree.state.device_scale=scale;
 f.tree.@frame({0,0,140,100},el::box((el::Key)1,100).column(0,0).opacity(opacity);el::Frame frame)
 {
  if(prefix)(void)frame.add(frame.root()!,el::box((el::Key)98,0).width(el::px(0)))!;
  (void)f.cached.mount(frame,frame.root()!,wrapper(f,root_name))!;
  if(external)(void)frame.add(frame.root()!,el::box((el::Key)99,10).absolute().top(el::px(80)).width(el::px(10)).accessible_text().accessibility_id("external"))!;
  frame.finish()!;
 }!;
}
fn el::ElementId button(Fixture* f)=>f.tree.find({(el::Key)1,(el::Key)2,(el::Key)10})!!;
fn ax::NodeId named(ax::Snapshot* snapshot,String name)
{foreach(node:snapshot.data.nodes[:snapshot.data.count])if(snapshot.has_string(node.id,ax::StringProperty.AUTHOR_ID)!!&&snapshot.string(node.id,ax::StringProperty.AUTHOR_ID)!!==name)return node.id;return ax::ROOT;}
fn uint listener_index(Fixture* f,el::ElementId id)
{foreach(i,node:f.tree.state.listeners.current.nodes)if(node.id.equals(id))return (uint)i;return 999;}
fn void reuse_and_current_dispatch()
{
 Fixture* f=mem::new(Fixture);f.init();ax::Snapshot* snapshot=mem::new(ax::Snapshot);defer mem::free(snapshot);
 draw(f)!!;check(f.cached.info()!!.valid&&f.cached.info()!!.renders==1&&f.cached.info()!!.layouts==1,"Listener/semantic descendants publish a real reusable snapshot");
 el::ElementId id=button(f);uint old_index=listener_index(f,id);f.tree.copy_accessibility_snapshot(snapshot)!!;ax::NodeId semantic_id=named(snapshot,"button");ulong revision=snapshot.revision;
 gpu::Quad[64] quads;sz count=f.tree.quads()!!.len;foreach(i,value:f.tree.quads()!!)quads[i]=value;
 draw(f,true)!!;
 check(f.trace.renders==1&&f.cached.info()!!.hits==1&&f.cached.info()!!.layouts==1&&button(f).equals(id)&&listener_index(f,id)!=old_index,"Hit skips actual render/layout while rebuilding owners at shifted physical node indexes");
 check(f.tree.quads()!!.len==count,"Hit replays same actual output range");foreach(i,value:f.tree.quads()!!)check(value.x==quads[i].x&&value.y==quads[i].y&&value.width==quads[i].width&&value.height==quads[i].height&&value.r==quads[i].r&&value.g==quads[i].g&&value.a==quads[i].a,"Replayed pixels preserve real geometry/color/opacity");
 f.tree.copy_accessibility_snapshot(snapshot)!!;check(snapshot.revision==revision+1&&named(snapshot,"button")==semantic_id,"Semantic projection rebuilds a fresh revision with stable keyed identity despite new bank indexes");
 el::EventResult press=f.tree.dispatch_event({.kind=input::Kind.PRESS,.x=2,.y=2})!!;if(press.token.present())f.tree.cancel_default(press.token)!!;
 el::EventResult release=f.tree.dispatch_event({.kind=input::Kind.RELEASE,.x=2,.y=2})!!;if(release.token.present())f.tree.cancel_default(release.token)!!;
 check(f.trace.events==1&&f.trace.tags[0]==2&&f.target.read(&f.app)!!.slot==id.slot,"Fresh hit click metadata dispatches retained callback rather than stale node-bank index");
 check(@fault_is(escaped_listener.clone_owned(),ls::STALE_LISTENER_SCOPE),"Retained callback capture scope still expires after cache-hit dispatch");
 (void)f.tree.dispatch_accessibility({snapshot.stamp(semantic_id)!!,ax::Action.CLICK,{}})!!;check(f.trace.semantics==1&&f.target.read(&f.app)!!.slot==id.slot,"Current semantic action invokes retained handler against fresh projection");
 check(@fault_is(escaped_handler.clone_owned(),sem::STALE_SEMANTIC_SCOPE),"Retained semantic capture scope expires independently of descriptor/cache lifetime");
 f.tree.focus(id)!!;draw(f,true)!!;uint renders=f.trace.renders;uint layouts=(uint)f.cached.info()!!.layouts;
 el::EventResult first=f.tree.dispatch_event({.kind=input::Kind.KEY_DOWN,.key=input::Key.F5})!!;ls::DefaultToken old_token=first.token;
 draw(f,false)!!;check(f.trace.renders==renders&&f.cached.info()!!.layouts==layouts&&@fault_is(f.tree.cancel_default(old_token),ls::STALE_DEFAULT_TOKEN),"Reuse rebuilds committed focus/key route and expires old default token without recomposition");
 el::EventResult second=f.tree.dispatch_event({.kind=input::Kind.KEY_DOWN,.key=input::Key.F5})!!;check(second.token.epoch!=old_token.epoch&&f.trace.tags[f.trace.count-1]==3,"Current committed epoch produces a fresh default token and key callback");f.tree.cancel_default(second.token)!!;
 f.tree.copy_accessibility_snapshot(snapshot)!!;check(snapshot.real_focus()!!==semantic_id&&gpui::same_focus_weak(f.tree.state.committed_focus_snapshot.path.leaf,f.focus.downgrade()!!),"Fresh semantic and observer focus banks agree on retained keyed focus during hit");
 uint events=f.trace.events;(void)f.tree.dispatch_event({.kind=input::Kind.PRESS,.x=202,.y=25})!!;check(f.trace.events==events,"Replayed metadata preserves clipped subtree cutoff; hidden listener cannot receive input");
 draw(f,false,true,1.5f)!!;check(f.trace.renders==renders+1,"Density key change still misses and computes fresh real output");renders=f.trace.renders;draw(f,false,true,1.5f,0.5f)!!;check(f.trace.renders==renders+1,"Exact ancestor opacity key remains active");
 renders=f.trace.renders;draw(f,false,true,1.5f,0.5f,"Changed root")!!;check(f.trace.renders==renders+1,"Structural root semantic content changes cannot compare equal by backing address");
 renders=f.trace.renders;ls::Listener prior=f.mouse;f.mouse=listener(f,ls::mouse_move(),6);prior.dispose();draw(f,false,true,1.5f,0.5f,"Changed root")!!;
 check(f.trace.renders==renders+1,"Different live listener resource with equal spec replaces root identity and misses");
 sem::Handler old_handler=f.handler;f.trace.owners++;f.trace.resources++;Payload replacement={&f.trace,7,true};f.handler=sc::adopt{Target,Payload}(&f.handlers,ax::Action.CLICK,f.target.downgrade()!!,&replacement,&semantic)!!;f.root_handlers[0]=f.handler;old_handler.dispose();renders=f.trace.renders;draw(f,false,true,1.5f,0.5f,"Changed root")!!;
 check(f.trace.renders==renders+1,"Different live semantic handler resource with equal action replaces root identity and misses");
 f.target.release()!!;uint calls=f.trace.events;f.tree.copy_accessibility_snapshot(snapshot)!!;(void)f.tree.dispatch_accessibility({snapshot.stamp(named(snapshot,"button"))!!,ax::Action.CLICK,{}})!!;
 check(f.trace.events==calls&&f.trace.semantics==1,"Snapshot/listener/handler descriptors do not retain their callback target entity");
 f.close();mem::free(f);
}
fn void callback_fault_cleanup()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;draw(f)!!;ax::Snapshot* snapshot=mem::new(ax::Snapshot);defer mem::free(snapshot);f.tree.copy_accessibility_snapshot(snapshot)!!;
 f.trace.fail=true;check(@fault_is(f.tree.dispatch_event({.kind=input::Kind.MOVE,.x=2,.y=2}),CALLBACK_FAULT)&&!f.listeners.running&&!el::listener_tree_busy(&f.tree),"Cached listener fault unwinds fresh routing/capture/tree scopes");
 check(@fault_is(f.tree.dispatch_accessibility({snapshot.stamp(named(snapshot,"button"))!!,ax::Action.CLICK,{}}),CALLBACK_FAULT)&&!f.handlers.running&&!f.tree.state.semantics.delivering&&!el::listener_tree_busy(&f.tree),"Cached semantic handler fault unwinds current Store/registry/tree scopes");
 f.trace.fail=false;(void)f.tree.dispatch_event({.kind=input::Kind.MOVE,.x=2,.y=2})!!;(void)f.tree.dispatch_accessibility({snapshot.stamp(named(snapshot,"button"))!!,ax::Action.CLICK,{}})!!;
 check(f.trace.events==2&&f.trace.semantics==2&&f.cached.info()!!.valid,"Independent callbacks recover after fault without corrupting retained owners or snapshot");
 f.close();mem::free(f);
}
fn void admission_and_projection_rollback()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;el::ListenerBank* listeners=f.tree.state.listeners.current;el::SemanticBank* semantics=f.tree.state.semantics.current;
 views::CacheSnapshot* cache=views::cache_access(f.cached)!!.snapshot;ulong epoch=f.tree.state.committed_epoch;sz quads=f.tree.quads()!!.len;
 ls::Listener[256] pins;uint held;
 f.tree.@frame({0,0,140,100},el::box((el::Key)1,100).column(0,0);el::Frame frame)
 {
  (void)f.cached.mount(frame,frame.root()!!,wrapper(f))!!;frame.layout()!!;
  for(uint i=0;i<256;i++){ls::Listener? pin=f.click.clone();if(catch error=pin){check(error==ownership::CAPACITY,"Injected late clone shortage is precise capacity fault");break;}pins[held++]=pin;}
  check(@fault_is(frame.prepaint(),ownership::CAPACITY),"Cache hit owner rebuild fails at late listener clone admission");
  foreach(&pin:pins[:held])pin.dispose();
 }!!;
 check(f.tree.state.committed_epoch==epoch&&f.tree.quads()!!.len==quads&&f.tree.state.listeners.current==listeners&&f.tree.state.semantics.current==semantics&&views::cache_access(f.cached)!!.snapshot==cache&&!f.cached.info()!!.busy,"Late clone failure preserves old committed banks/Scene/cache and cleans all new owners");
 draw(f)!!;
 f.model.@update(&f.app;entity::Context{Model} model){model.set({.relation=true})!!;}!!;draw(f)!!;
 cache=views::cache_access(f.cached)!!.snapshot;epoch=f.tree.state.committed_epoch;quads=f.tree.quads()!!.len;listeners=f.tree.state.listeners.current;semantics=f.tree.state.semantics.current;uint renders=f.trace.renders;
 check(@fault_is(draw(f,false,false),sem::INVALID_SEMANTICS),"Cached copied relation resolves against current frame and fails when external target is absent");
 check(f.trace.renders==renders&&f.tree.state.committed_epoch==epoch&&f.tree.quads()!!.len==quads&&f.tree.state.listeners.current==listeners&&f.tree.state.semantics.current==semantics&&views::cache_access(f.cached)!!.snapshot==cache,"Late semantic projection failure cannot replace committed metadata/pixels or cached descriptors");
 draw(f)!!;check(f.trace.renders==renders&&f.cached.info()!!.valid,"Successful retry reuses unchanged snapshot after late projection rollback");
 f.close();mem::free(f);
}
fn void run(){reuse_and_current_dispatch();callback_fault_cleanup();admission_and_projection_rollback();io::printn("View cache metadata V235 passed: genuine replay, fresh callback/semantic/focus banks and transactional owner rollback; nested caches deferred");}
