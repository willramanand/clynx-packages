module view_cache_scope_checks;
import gpui @public,gpui::entity @public,ui,ui::views @public,ui::view,ui::elements @public,ui::anchored,input,input::context,input::bindings,gpu,ownership,std::io,libc;
alias entity=module gpui::entity;alias el=module ui::elements;alias views=module ui::views;alias view=module ui::view;alias anchor=module ui::anchored;alias kc=module input::context;alias keys=module input::bindings;
const A=(ui::Action)71;const B=(ui::Action)72;
struct Model {uint level,variant;}
struct Fixture
{
 gpui::App app;entity::Store{Model} models;entity::Entity{Model}[2] model;views::Registry erased;views::AnyView[2] source;views::CacheRegistry cache;
 views::CachedView[2] cached;el::Tree tree;gpui::FocusHandle focus;uint[2] renders;
}
Fixture* active;
fn void check(bool value,String message){if(!value){io::eprintfn("CACHE SCOPES V240 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn el::Element wrapper(uint key,float height){return el::box((el::Key)key,height).width(el::px(80)).column(0,0).clip();}
fn void? set_context(el::Frame frame,el::Node node,String source)
{
 kc::KeyContext* authored=mem::new(kc::KeyContext);defer mem::free(authored);*authored=kc::parse_context(source)!;frame.named_context(node,authored)!;
 // The source buffer dies before cache capture; admission must own the value.
 authored.count=kc::ENTRY_LIMIT+1;
}
fn void? render(entity::Context{Model} model,el::ComposeContext builder)
{
 Model value=model.read()!;Fixture* f=active;f.renders[value.level]++;
 if(!value.level){(void)f.cached[1].mount(builder.frame,builder.root()!,wrapper(10,70))!;return;}
 set_context(builder.frame,builder.root()!,"Pane")!;
 anchor::Options options=anchor::anchored().at({95,85});if(value.variant)options=options.snap_with_margin({2,3,4,5});
 el::Node menu=builder.anchored(el::box((el::Key)20,20).width(el::px(30)).column(0,0).bg(ui::rgb(0xcc3300)),options)!;
 set_context(builder.frame,menu,value.variant?"Editor mode=normal":"Editor mode=insert")!;
 el::Node button=builder.child(menu,el::box((el::Key)21,20).width(el::px(30)).track_focus(f.focus).capture_action(A).on_action(A).capture_action(B).on_action(B).bg(ui::rgb(0x224466)))!;
 set_context(builder.frame,button,"Buffer language=c3")!;
}
fn void Fixture.init(&self)
{
 self.app.init()!!;self.models.init(&self.app)!!;self.erased.init(&self.app)!!;self.cache.init(&self.app)!!;self.tree.init(&self.app,el::LEGACY_TREE_LIMITS)!!;self.focus=self.app.focus_handle()!!;self.focus.set_tab_stop(true)!!;
 for(uint i=0;i<2;i++){self.model[i]=self.models.new({i,0})!!;view::View{Model} typed=view::clone_entity{Model}(&self.app,self.model[i],&render)!!;self.source[i]=view::erase{Model}(&self.erased,&typed)!!;self.cached[i]=self.cache.cache_clone(self.source[i])!!;}
 active=self;
}
fn void Fixture.close(&self)
{self.tree.close()!!;foreach(&cached:self.cached)cached.dispose();self.cache.close()!!;foreach(&source:self.source)source.dispose();self.erased.close()!!;foreach(&model:self.model)model.release()!!;self.models.close()!!;self.focus.dispose();self.app.close()!!;active=null;}
fn void? draw(Fixture* f,float scale=1.5f,uint prefix=0,uint gate=0,float viewport_width=100)
{
 active=f;f.tree.state.device_scale=scale;
 f.tree.@frame({0,0,viewport_width,90},el::box((el::Key)1,0).column(0,0).capture_action(A).capture_action(B);el::Frame frame)
 {
  set_context(frame,frame.root()!,"Workspace os=windows")!;
  for(uint i=0;i<prefix;i++)(void)frame.add(frame.root()!,el::box((el::Key)(100+i),0).width(el::px(0)))!;
  el::Node parent=frame.root()!;
  if(gate==3)parent=frame.anchored(parent,el::box((el::Key)80,80).width(el::px(80)).column(0,0),anchor::anchored().at({0,0}).snap())!;
  el::Node root=f.cached[0].mount(frame,parent,wrapper(2,70))!;
  if(gate==1)set_context(frame,root,"ExternalRoot")!;
  if(gate==2)frame.set_anchor(root,anchor::anchored().at({0,0}).snap())!;
  frame.finish()!;
 }!;
}
fn el::ElementId button(Fixture* f){return el::focus_binding(f.tree.state,f.focus.downgrade()!!);}
fn bool mode(keys::ScopePath* path,String expected)
{if(path.count!=4)return false;kc::Value value=path.storage[2].named.get("mode")!!;return value.present&&value.word.value()!!==expected;}
fn void scopes(Fixture* f,keys::ScopePath* output)
{f.tree.key_scopes(button(f),output)!!;check(output.count==4&&output.storage[0].named.contains("Workspace")!!&&output.storage[1].named.contains("Pane")!!&&output.storage[3].named.contains("Buffer")!!,"Every current ancestor dispatch scope is reconstructed from copied context values");}
fn ui::Action resolve(Fixture* f,keys::NamedKeymap* map,el::ChordResult* output)
{f.tree.key_chords_when(map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.F5},1,output)!!;check(output.count==1&&output.storage[0].kind==el::ChordKind.COMMAND,"Conditional key resolves through current committed scopes");el::ActionRoute route=f.tree.binding_route_when(map,output.storage[0].command)!!;uint count;while(true){el::ActionStep step=f.tree.next_action(&route)!!;if(!step.present)break;count++;route.propagate();}check(count==3,"Conditional command traverses current root capture and leaf capture/bubble handlers");return output.storage[0].command.action;}
fn void reuse_and_geometry()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;check(f.cached[0].info()!!.valid&&f.cached[1].info()!!.valid,"Named and anchored descendants publish a nested real cache snapshot");
 keys::ScopePath* path=mem::new(keys::ScopePath);defer mem::free(path);scopes(f,path);check(mode(path,"insert"),"Authored UTF8 context source is copied before its storage is invalidated/freed");
 gpu::Quad[32] original;sz count=f.tree.quads()!!.len;foreach(i,quad:f.tree.quads()!!)original[i]=quad;
 el::Hit hit=f.tree.hit(70,67)!!;check(hit.id.equals(button(f))&&hit.bounds.x==65&&hit.bounds.y==65&&hit.bounds.width==15&&hit.bounds.height==5&&!f.tree.hit(85,67)!!.id.slot,"Independent anchored flip and cached root clip produce exact logical hit arithmetic");
 draw(f,1.5f,2)!!;check(f.renders[0]==1&&f.renders[1]==1&&f.cached[0].info()!!.hits==1,"Shifted physical node indexes reuse real nested render/layout output");
 scopes(f,path);check(mode(path,"insert"),"Hit rebuilds copied named scopes at newly admitted physical indexes");
 foreach(i,quad:f.tree.quads()!!)check(quad.x==original[i].x&&quad.y==original[i].y&&quad.width==original[i].width&&quad.height==original[i].height&&quad.r==original[i].r&&quad.g==original[i].g,"Anchored cache pixels preserve original physical geometry/color without another translation or density scale");
 bool found=false;foreach(quad:f.tree.quads()!!)if(quad.r==ui::rgb(0x224466).r){found=quad.x==97.5f&&quad.y==97.5f&&quad.width==22.5f&&quad.height==7.5f;}check(found,"Fractional physical clip derives from independently authored65,65,15,5 logical rectangle");
 f.focus.focus(&f.tree)!!;keys::NamedKeymap* map=mem::new(keys::NamedKeymap);defer mem::free(map);el::ChordResult* output=mem::new(el::ChordResult);defer mem::free(output);
 (void)map.bind_when({input::Key.F5,(input::Modifiers)0},A,"Editor && mode == insert")!!;(void)map.bind_when({input::Key.F5,(input::Modifiers)0},B,"Editor && mode == normal")!!;check(resolve(f,map,output)==A,"Real conditional binding/action dispatch uses replayed insert context");
 f.model[1].@update(&f.app;entity::Context{Model} model){model.set({1,1})!!;}!!;draw(f)!!;check(f.renders[0]==2&&f.renders[1]==2,"Recorded inner context/anchor change invalidates cached ancestors");
 draw(f,1.5f,3)!!;scopes(f,path);check(mode(path,"normal")&&f.renders[0]==2,"Fresh cache hit retains changed copied context and margin-fit placement");
 hit=f.tree.hit(70,67)!!;check(hit.bounds.x==66&&hit.bounds.y==65&&hit.bounds.width==14&&hit.bounds.height==5,"Snap margin arithmetic remains current on replay");check(resolve(f,map,output)==B,"Changed named value resolves the new conditioned action");
 draw(f,2,0,0,110)!!;check(f.renders[0]==3,"Changed viewport/density key reruns fit and source phases");
 f.close();mem::free(f);
}
fn void failures_and_gates()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;f.focus.focus(&f.tree)!!;draw(f)!!;
 keys::ScopePath* before=mem::new(keys::ScopePath);defer mem::free(before);keys::ScopePath* after=mem::new(keys::ScopePath);defer mem::free(after);scopes(f,before);
 ulong epoch=f.tree.state.committed_epoch;views::CacheSnapshot* prior=views::cache_access(f.cached[0])!!.snapshot;sz quads=f.tree.quads()!!.len;
 check(@fault_is(draw(f,1.5f,60),el::CAPACITY)&&f.tree.state.committed_epoch==epoch&&views::cache_access(f.cached[0])!!.snapshot==prior&&f.tree.quads()!!.len==quads,"Late restored-node/context capacity failure preserves old scene, snapshot and committed route banks");
 scopes(f,after);check(before.same(after)&&mode(after,"insert"),"Aborted candidate context indexes never replace committed scopes");
 f.tree.@frame({0,0,100,90},el::box((el::Key)1,0).column(0,0);el::Frame frame)
 {kc::KeyContext* invalid=mem::new(kc::KeyContext);defer mem::free(invalid);invalid.count=kc::ENTRY_LIMIT+1;check(@fault_is(frame.named_context(frame.root()!!,invalid),kc::INVALID_CONTEXT),"Invalid authored context rejects before publication");}!!;
 scopes(f,after);check(before.same(after),"Failed context admission leaves old condition scope values intact");draw(f)!!;f.cached[0].clear()!!;f.cached[1].clear()!!;scopes(f,after);check(before.same(after),"Committed context values survive freeing every parent/child snapshot copy");f.close();mem::free(f);
 for(uint gate=1;gate<=3;gate++)
 {
  Fixture* limited=mem::new(Fixture);limited.init();draw(limited,1.5f,0,gate)!!;check(!limited.cached[0].info()!!.valid&&limited.cached[0].info()!!.skip==views::CacheSkip.UNSUPPORTED,"External cache-root named context/anchor and anchored ancestor remain conservative functional fallbacks");limited.close();mem::free(limited);
 }
}
fn void chord_scope_replay()
{
 Fixture* f=mem::new(Fixture);f.init();draw(f)!!;f.focus.focus(&f.tree)!!;draw(f)!!;
 keys::NamedKeymap* map=mem::new(keys::NamedKeymap);defer mem::free(map);el::ChordResult* output=mem::new(el::ChordResult);defer mem::free(output);
 keys::Stroke[2] sequence={{input::Key.K,input::CONTROL},{input::Key.R,input::CONTROL}};(void)map.bind_sequence_when(sequence[..],A,"Editor")!!;
 f.tree.key_chords_when(map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},1,output)!!;check(output.pending,"Named chord begins against committed copied scope values");
 // Input changes invalidate paint. Warm once, then prove a genuine hit while
 // the equivalent pending semantic scope survives current-bank reindexing.
 draw(f,1.5f,2)!!;ulong hits=f.cached[0].info()!!.hits;uint renders=f.renders[0];draw(f,1.5f,3)!!;
 check(f.cached[0].info()!!.hits==hits+1&&f.renders[0]==renders&&f.tree.chord_wait(2)!!!=uint::max,"Pending chord survives a genuine cache hit and freshly indexed equivalent named contexts");
 f.tree.key_chords_when(map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.R,.modifiers=input::CONTROL},2,output)!!;
 check(output.count==1&&output.storage[0].kind==el::ChordKind.COMMAND&&output.storage[0].command.action==A,"Retained chord completes through current replayed scope");(void)f.tree.binding_route_when(map,output.storage[0].command)!!;
 f.tree.key_chords_when(map,{.kind=input::Kind.KEY_DOWN,.key=input::Key.K,.modifiers=input::CONTROL},3,output)!!;
 f.model[1].@update(&f.app;entity::Context{Model} model){model.set({1,1})!!;}!!;draw(f,1.5f,4)!!;
 check(f.tree.chord_wait(4)!!==uint::max,"Changed copied context value cancels pending chord even when Editor predicate still matches");
 f.close();mem::free(f);
}
fn void run(){reuse_and_geometry();failures_and_gates();chord_scope_replay();io::printn("Cache scopes V240 passed: copied current named contexts/conditional actions and fitted anchored descendant replay with transactional failures");}
