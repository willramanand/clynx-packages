module internal_drag_checks;
import gpu,gpui @public,gpui::entity,ownership,ui,ui::elements @public,ui::drag @public,ui::drag::payload @public,ui::drag::source,ui::drag::move,ui::drag::drop,ui::views @public,ui::view,ui::windows @public,ui::custom,ui::layout,input,input::listeners @public,input::listeners::capture,platform::cursor,platform::windowing,text,text::backend @public,std::io,libc;
alias el=module ui::elements;alias entity=module gpui::entity;alias drag=module ui::drag;alias item=module ui::drag::payload;alias source=module ui::drag::source;alias moved=module ui::drag::move;alias dropped=module ui::drag::drop;alias ls=module input::listeners;alias lc=module input::listeners::capture;alias view=module ui::view;alias views=module ui::views;alias cw=module platform::windowing;alias custom=module ui::custom;
excuse {CALLBACK_FAILED,PAINT_FAILED}
fn void check(bool value,String message){if(!value){io::eprintfn("INTERNAL DRAG V245 FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
struct Model {uint starts,moves,drops,predicates,wrong;bool reject,fail_start,fail_move,fail_drop,stop_move;drag::Point offset;ui::Rect bounds;}
struct PreviewModel {Fixture* fixture;}
struct Payload {Fixture* fixture;}
struct Fixture {
 gpui::App app;entity::Store{Model} models;entity::Entity{Model} model;
 entity::Store{PreviewModel} previews;entity::Entity{PreviewModel} preview;
 views::Registry views;ls::Registry listeners;drag::Registry dragging;el::Tree tree;
 ls::Listener start,move,drop,wrong,stop_up;item::WeakItem{uint} weak;
 text::Font font;float text_size;drag::Size preview_size;bool fail_paint,block_up,fail_up;uint guards,payload_live,payload_drops;bool preview_mounted;
}
item::Ref{uint} escaped;
fn custom::Layout{Payload,uint,uint}? request(Payload* data,el::CustomContext context)=>{.intrinsic={1,1},.state=0};
fn ui::layout::Size? measure(Payload* data,uint* state,el::CustomContext context,ui::layout::Measurement input)=>{1,1};
fn uint? prepaint(Payload* data,uint* state,el::CustomContext context){
 check(@fault_is(data.fixture.dragging.stop(),drag::DRAG_BUSY)&&@fault_is(data.fixture.dragging.close(),drag::DRAG_BUSY),"Preview registry header guard covers custom prepaint and close");data.fixture.guards++;return 0;
}
fn void? paint(Payload* data,uint* state,uint* painted,el::CustomContext context){
 check(@fault_is(data.fixture.dragging.stop(),drag::DRAG_BUSY),"Preview guard covers last custom paint");data.fixture.guards++;if(data.fixture.fail_paint)return PAINT_FAILED~;
}
fn custom::Callbacks{Payload,uint,uint} callbacks()=>{.request=&request,.measure=&measure,.prepaint=&prepaint,.paint=&paint};
fn void? render_preview(entity::Context{PreviewModel} model,el::ComposeContext builder){
 Fixture* f=model.read()!.fixture;check(@fault_is(f.dragging.stop(),drag::DRAG_BUSY),"Preview guard installed before View constructor renders");
 (void)builder.add(el::box((el::Key)11,f.preview_size.height).width(el::px(f.preview_size.width)).bg(ui::rgb(0xff0000)))!;
 (void)builder.add(el::box((el::Key)14,0).shaped_label("A",f.text_size,ui::rgb(0xffffff)).font(f.font).absolute().left(el::px(10)))!;
 el::Node nested=builder.add(el::box((el::Key)12,4).width(el::px(4)).absolute().left(el::px(2)).top(el::px(2)).bg(ui::rgb(0xffff00)))!;builder.defer_draw(nested,{.priority=uint::max})!;
 Payload payload={f};(void)custom::adopt{Payload,uint,uint}(builder.frame,builder.root()!,el::box((el::Key)13,1).absolute(),&payload,callbacks())!;
}
fn drag::Preview? start(lc::View{Model,Payload} capture,entity::Context{Model} model,ls::Control control,item::Ref{uint} value,drag::StartEvent event){
 Fixture* f=capture.read()!.fixture;Model state=model.read()!;state.starts++;state.offset=event.cursor_offset;model.set(state)!;escaped=value;
 check(value.read()! == 42&&!f.dragging.has_active()!,"Source callback sees immutable typed value before active publish");if(state.fail_start)return CALLBACK_FAILED~;
 view::View{PreviewModel} typed=view::clone_entity{PreviewModel}(&f.app,f.preview,&render_preview)!;defer typed.dispose();views::AnyView erased=view::erase{PreviewModel}(&f.views,&typed)!;return{erased.take(),f.preview_size};
}
fn void? moving(lc::View{Model,Payload} capture,entity::Context{Model} model,ls::Control control,item::Ref{uint} value,drag::MoveEvent event){
 Fixture* f=capture.read()!.fixture;Model state=model.read()!;state.moves++;state.bounds=event.bounds;model.set(state)!;escaped=value;
 check(value.read()! == 42,"Move scope pins original immutable value");if(state.stop_move){check(f.dragging.stop()!&&value.read()! == 42,"Stopping inside move detaches active while current payloadpin remains alive");}if(state.fail_move)return CALLBACK_FAILED~;
}
fn void? wrong(lc::View{Model,Payload} capture,entity::Context{Model} model,ls::Control control,item::Ref{long} value,drag::MoveEvent event){Model state=model.read()!;state.wrong++;model.set(state)!;}
fn bool? can_drop(lc::View{Model,Payload} capture,entity::Context{Model} model,ls::Control control,item::Ref{uint} value,drag::DropEvent event){
 Fixture* f=capture.read()!.fixture;check(!f.dragging.has_active()!&&value.read()! == 42,"Drop takes global active BEFORE predicate, with separately pinned value");Model state=model.read()!;state.predicates++;model.set(state)!;return !state.reject;
}
fn void? drop(lc::View{Model,Payload} capture,entity::Context{Model} model,ls::Control control,item::Ref{uint} value,drag::DropEvent event){Model state=model.read()!;state.drops++;model.set(state)!;check(value.read()! == 42,"Accepted drop payload remains live inside callback");if(state.fail_drop)return CALLBACK_FAILED~;}
fn void? stopped_up(lc::View{Model,Payload} capture,entity::Context{Model} model,ls::Control control,ls::Event event){Fixture* f=capture.read()!.fixture;if(f.fail_up)return CALLBACK_FAILED~;control.stop_propagation()!;}
fn void setup(Fixture* f){
 text::backend::Layout probe;bool native=probe.open_font("A",20,{});probe.close();f.font=native?(text::Font){}:text::font("GPUI-C3-MetricsProbe")!!;f.text_size=8;f.preview_size={20,10};
 f.app.init()!!;f.models.init(&f.app)!!;f.previews.init(&f.app)!!;f.views.init(&f.app)!!;f.listeners.init(&f.app)!!;f.dragging.init(&f.app)!!;f.tree.init(&f.app)!!;
 f.model=f.models.new({})!!;f.preview=f.previews.new({f})!!;item::Item{uint} value=item::bind{uint}(&f.dragging,42)!!;f.weak=value.downgrade()!!;
 f.start=source::bind{Model,Payload,uint}(&f.listeners,f.model.downgrade()!!,{f},&value,&start)!!;check(!value.value.registry,"Source adopt explicitly clears caller item only after listener publication");
 f.move=moved::bind{Model,Payload,uint}(&f.listeners,f.model.downgrade()!!,{f},&moving)!!;
 f.wrong=moved::bind{Model,Payload,long}(&f.listeners,f.model.downgrade()!!,{f},&wrong)!!;
 f.stop_up=lc::bind{Model,Payload}(&f.listeners,ls::any_mouse_up(ls::Phase.CAPTURE),f.model.downgrade()!!,{f},&stopped_up)!!;
 f.drop=dropped::bind{Model,Payload,uint}(&f.listeners,f.model.downgrade()!!,{f},&drop,&can_drop)!!;
}
fn void cleanup(Fixture* f){
 (void)f.dragging.stop()!!;f.tree.close()!!;f.start.release()!!;f.move.release()!!;f.wrong.release()!!;f.drop.release()!!;f.stop_up.release()!!;f.listeners.close()!!;
 check(@fault_is(f.weak.upgrade(),ownership::STALE_HANDLE),"All active and source owners released exactly once before registry close");f.dragging.close()!!;f.views.close()!!;if(f.model.store)f.model.release()!!;if(f.preview.store)f.preview.release()!!;f.models.close()!!;f.previews.close()!!;f.app.close()!!;
}
fn void? frame(Fixture* f,bool preview=true){
 el::Element root=el::box((el::Key)1,0).column(0,0).on_drop(f.drop)!;if(f.block_up)root=root.listen(f.stop_up)!;
 f.tree.@frame({0,0,100,80},root;el::Frame build){
  el::Element description=el::box((el::Key)2,20).width(el::px(20)).bg(ui::rgb(0x333333)).on_click((ui::Action)7).cursor(cw::CursorStyle.DRAG_COPY);
  description=description.on_drag(f.start)!.on_drag_move(f.move)!;(void)build.add(build.root()!,description)!;
  (void)build.add(build.root()!,el::box((el::Key)3,20).width(el::px(20)).absolute().left(el::px(60)).on_drop(f.drop)!)!;
  (void)build.add(build.root()!,el::box((el::Key)4,20).width(el::px(20)).absolute().top(el::px(50)).on_drag_move(f.move)!.on_drag_move(f.wrong)!)!;
  el::Node ordinary=build.add(build.root()!,el::box((el::Key)5,20).width(el::px(20)).column(0,0).absolute().bg(ui::rgb(0x0000ff)))!;build.defer_draw(ordinary,{.priority=uint::max})!;
  el::Node later=build.add(ordinary,el::box((el::Key)6,5).width(el::px(5)).absolute().bg(ui::rgb(0x00ff00)))!;build.defer_draw(later,{.priority=uint::max})!;
  if(preview)f.preview_mounted=build.mount_drag_preview(build.root()!,(el::Key)1000)!;
  build.finish()!;
 }!;
}
fn input::Event down(float x=1,float y=1,input::MouseButton button=input::MouseButton.LEFT)=>{.kind=input::Kind.PRESS,.x=x,.y=y,.button=button,.click_count=1};
fn input::Event move(float x,float y)=>{.kind=input::Kind.MOVE,.x=x,.y=y,.pressed_button=input::MouseButton.LEFT};
fn input::Event up(float x=1,float y=1,input::MouseButton button=input::MouseButton.LEFT)=>{.kind=input::Kind.RELEASE,.x=x,.y=y,.button=button,.click_count=1};
fn void run() @noinline {
 Fixture* f=mem::new(Fixture);defer mem::free(f);setup(f);frame(f)!!;
 (void)f.tree.dispatch_event(down())!!;(void)f.tree.dispatch_event(move(3,1))!!;check(!f.dragging.has_active()!!&&!f.model.read(&f.app)!!.starts,"Strict exactly2logical threshold does notstart");
 el::EventResult result=f.tree.dispatch_event(move(3.01,1))!!;check(!result.propagate&&f.dragging.has_active()!!&&f.model.read(&f.app)!!.starts==1&&f.model.read(&f.app)!!.offset.x==3.01f,"Strict greaterthan2 starts once and stops propagation with current-move relative offset");
 check(@fault_is(escaped.read(),ls::STALE_LISTENER_SCOPE)&&@fault_is(f.dragging.close(),drag::ACTIVE_DRAG),"Scoped drag values expire; active owned session blocks registry close");
 frame(f)!!;check(f.preview_mounted&&f.guards==2&&!f.dragging.previewing,"Real preview View mounted into sameFrame, customguard covers prepaint/paint and commits exactlyonce");
 gpu::Quad[] quads=f.tree.quads()!!;check(quads.len>=5&&quads[quads.len-1].r==1&&quads[quads.len-1].g==1&&quads[quads.len-1].b==0,"Preview nested deferred layer is globally last after ordinaryUINT_MAX and nested discoveries");
 (void)f.tree.dispatch_event(move(70,10))!!;check(f.tree.current_cursor()!!.style==cw::CursorStyle.DRAG_COPY,"Active authored drag cursor wins before nextpaint");f.dragging.set_cursor_style({cw::CursorStyle.IBEAM,true})!!;check(f.tree.current_cursor()!!.style==cw::CursorStyle.IBEAM,"Explicit active cursor update publishes copied request");f.dragging.set_cursor_style({cw::CursorStyle.DRAG_COPY,true})!!;check(f.model.read(&f.app)!!.moves==2&&!f.model.read(&f.app)!!.wrong,"Every matching-type capture move fires even outside source/other node; unmatched type skipped");
 result=f.tree.dispatch_event(up(70,10))!!;check(!f.dragging.has_active()!!&&!result.propagate&&f.model.read(&f.app)!!.drops==1&&f.model.read(&f.app)!!.predicates==1,"Accepted matching drop consumed once, predicate after take, and stops ordinary propagation");
 frame(f)!!;check(!f.preview_mounted,"Successful nextframe removes retired preview without stale owner");cleanup(f);external_file_separation();fault_cases();ownership_cases();cache_cases();window_cases();io::printn("Internal drag V245 lifecycle/preview/fault/ownership checks PASS");
}fn void set_model(Fixture* f,Model value){f.model.@update(&f.app;entity::Context{Model} context){context.set(value)!!;}!!;}
fn void start_drag(Fixture* f){(void)f.tree.dispatch_event(down())!!;(void)f.tree.dispatch_event(move(4,1))!!;check(f.dragging.has_active()!!,"Fixture gesture starts real typed drag session");}
fn void fault_cases() @noinline {
 Fixture* f=mem::new(Fixture);defer mem::free(f);setup(f);frame(f)!!;
 (void)f.tree.dispatch_event(down(1,1,input::MouseButton.RIGHT))!!;(void)f.tree.dispatch_event(move(10,1))!!;check(!f.dragging.has_active()!!,"Nonprimary press cannot start an internal drag");(void)f.tree.dispatch_event(up(10,1,input::MouseButton.RIGHT))!!;
 (void)f.tree.dispatch_event(down())!!;(void)f.tree.dispatch_event(move(2.5,2.5))!!;check(f.dragging.has_active()!!,"Euclidean diagonal threshold starts above2logical, not peraxis threshold");(void)f.tree.dispatch_event(up(150,150,input::MouseButton.RIGHT))!!;check(!f.dragging.has_active()!!,"Any MouseUp button clears active even outside every drop region");frame(f)!!;
 set_model(f,{.reject=true});start_drag(f);el::EventResult rejected=f.tree.dispatch_event(up(70,10))!!;check(!f.dragging.has_active()!!&&rejected.propagate&&!f.model.read(&f.app)!!.drops&&f.model.read(&f.app)!!.predicates==1,"Rejected first matching drop consumes before can_drop, parent cannot receive it, ordinary bubbling continues");frame(f)!!;
 f.block_up=true;frame(f)!!;set_model(f,{});start_drag(f);el::EventResult stopped=f.tree.dispatch_event(up())!!;check(!stopped.propagate&&!f.dragging.has_active()!!,"Capture stop does not bypass global MouseUp cleanup");frame(f)!!;
 f.fail_up=true;start_drag(f);check(@fault_is(f.tree.dispatch_event(up()),CALLBACK_FAILED)&&!f.dragging.has_active()!!&&!f.dragging.dispatching,"MouseUp callback fault still detaches session and unwinds App dispatch authority");f.fail_up=f.block_up=false;frame(f)!!;
 set_model(f,{.fail_start=true});(void)f.tree.dispatch_event(down())!!;check(@fault_is(f.tree.dispatch_event(move(4,1)),CALLBACK_FAILED)&&!f.dragging.has_active()!!&&!f.dragging.dispatching,"Failed preview constructor publishes no active owners");(void)f.tree.dispatch_event(move(5,1))!!;check(f.model.read(&f.app)!!.starts==1,"Consumed frame source attempt is not called twice when failed input is retried");frame(f)!!;
 set_model(f,{.stop_move=true});start_drag(f);(void)f.tree.dispatch_event(move(70,10))!!;check(!f.dragging.has_active()!!&&f.model.read(&f.app)!!.moves==1,"Move stop immediately prevents later matching captures while scoped value remains alive");frame(f)!!;
 set_model(f,{.fail_drop=true});start_drag(f);check(@fault_is(f.tree.dispatch_event(up(70,10)),CALLBACK_FAILED)&&!f.dragging.has_active()!!&&!f.dragging.dispatching&&f.model.read(&f.app)!!.drops==1,"Faulting accepted drop consumes once and leaves no active session");(void)f.tree.dispatch_event(up(70,10))!!;check(f.model.read(&f.app)!!.drops==1,"Retry of faulting MouseUp cannot redeliver taken drag payload");frame(f)!!;
 set_model(f,{});start_drag(f);frame(f)!!;ulong epoch=f.tree.state.committed_epoch;sz count=f.tree.quads()!!.len;f.fail_paint=true;
 check(@fault_is(frame(f),PAINT_FAILED)&&f.tree.state.committed_epoch==epoch&&f.tree.quads()!!.len==count&&!f.dragging.previewing&&f.dragging.has_active()!!,"Late preview paint failure retains previous Scene and clears Frame header guard exactly once");check(f.dragging.stop()!!,"Registry stop succeeds immediately after aborted preview guard");f.fail_paint=false;frame(f)!!;
 f.tree.set_scale(1.5)!!;frame(f)!!;input::Event logical=f.tree.logical_event(down(1.5,1.5))!!;(void)f.tree.dispatch_event(logical)!!;logical=f.tree.logical_event(move(6,1.5))!!;(void)f.tree.dispatch_event(logical)!!;check(f.dragging.has_active()!!&&f.dragging.info()!!.cursor_offset.x==4,"144dpi coordinates normalize once before logical threshold/offset");frame(f)!!;check(f.tree.state.scene.atlas.raster_scale()==1.5&&f.tree.text_pixels()!!.len>0,"Retained preview text uses native/synthetic glyph raster at currentTree density, not scaled oldbitmap");gpu::Quad[] quads=f.tree.quads()!!;check(quads[quads.len-1].width==6&&quads[quads.len-1].height==6,"Actual retained preview quads use currentTree device density once");
 input::Event invalid=up();invalid.x=bitcast(0x7fc00000U,float);check(@fault_is(f.tree.dispatch_event(invalid),input::INVALID_EVENT)&&f.dragging.has_active()!!,"Malformed MouseUp rejects before touching active owners");
 f.model.release()!!;(void)f.tree.dispatch_event(up(70,10))!!;check(!f.dragging.has_active()!!,"Dead weak drop target consumes safely without retaining dead model");cleanup(f);
}
struct Owned {Fixture* fixture;bool owned,guard;}
fn Owned Owned.clone(self){self.fixture.payload_live++;return {self.fixture,true,false};}
fn void Owned.dispose(&self){if(!self.owned)return;Fixture* f=self.fixture;if(self.guard){check(f.app.global_mutating&&f.dragging.cleanup>0&&@fault_is(f.dragging.close(),drag::DRAG_BUSY)&&@fault_is(f.dragging.stop(),drag::DRAG_BUSY)&&@fault_is(f.app.close(),gpui::GLOBAL_BUSY),"Last drag payload destructor is guarded against registry/App reentry");}f.payload_live--;f.payload_drops++;*self={};}
fn void ownership_cases() @noinline {
 Fixture* f=mem::new(Fixture);defer mem::free(f);setup(f);frame(f)!!;
 Owned value={f,true,true};f.payload_live=1;item::Item{Owned} owner=item::adopt{Owned}(&f.dragging,&value)!!;check(!value.owned,"Disposable adoption clears caller source explicitly");item::WeakItem{Owned} weak=owner.downgrade()!!;item::Item{Owned} clone=owner.clone()!!;Owned independent=clone.clone_owned()!!;
 owner.release()!!;item::Item{Owned} upgraded=weak.upgrade()!!;upgraded.release()!!;check(f.payload_live==2&&!f.payload_drops,"Owner clone is independent lease without cloning payload, explicit clone_owned does clone");independent.dispose();clone.release()!!;check(!f.payload_live&&f.payload_drops==2&&@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Last lease disposes immutable item exactlyonce and weak generation expires");
 item::Item{uint}[63] owners;for(uint i=0;i<63;i++)owners[i]=item::bind{uint}(&f.dragging,i)!!;uint candidate=77;check(@fault_is(item::adopt{uint}(&f.dragging,&candidate),gpui::CAPACITY)&&candidate==77&&f.dragging.values==drag::ITEM_LIMIT,"Bounded admission failure retains borrowed caller source and all existing owners");foreach(&entry:owners)entry.release()!!;
 drag::Registry copied=f.dragging;check(@fault_is(copied.has_active(),drag::REGISTRY_MOVED),"Copied registry header cannot borrow App bridge authority");uint thread=f.app.thread;f.app.thread++;check(@fault_is(f.dragging.info(),gpui::WRONG_THREAD),"Optimized ownership keeps mainthread runtime guard");f.app.thread=thread;
 cleanup(f);
}struct CacheModel {Fixture* fixture;bool inspect;}
uint cache_renders;
fn void? cached_render(entity::Context{CacheModel} context,el::ComposeContext builder){
 CacheModel model=context.read()!;Fixture* f=model.fixture;cache_renders++;if(model.inspect)(void)f.dragging.has_active()!;
 (void)builder.add(el::box((el::Key)2,20).width(el::px(20)).bg(ui::rgb(0x333333)).on_drag(f.start)!.on_drag_move(f.move)!)!;
 (void)builder.add(el::box((el::Key)3,20).width(el::px(20)).absolute().left(el::px(60)).on_drop(f.drop)!)!;
}
fn void? cached_frame(Fixture* f,views::CachedView cached){f.tree.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0);el::Frame frame){(void)cached.mount(frame,frame.root()!,el::box((el::Key)20,80).width(el::px(100)).column(0,0))!;(void)frame.mount_drag_preview(frame.root()!,(el::Key)1000)!;frame.finish()!;}!;}
fn void cache_cases() @noinline {
 Fixture* f=mem::new(Fixture);defer mem::free(f);setup(f);entity::Store{CacheModel} store;store.init(&f.app)!!;entity::Entity{CacheModel} model=store.new({f,false})!!;
 view::View{CacheModel} typed=view::clone_entity{CacheModel}(&f.app,model,&cached_render)!!;views::AnyView erased=view::erase{CacheModel}(&f.views,&typed)!!;views::CacheRegistry caches;caches.init(&f.app)!!;views::CachedView cached=caches.cache_clone(erased)!!;cache_renders=0;
 cached_frame(f,cached)!!;cached_frame(f,cached)!!;check(cache_renders==1&&cached.info()!!.hits==1,"Genuine cached hit replays current typed drag listener ownerbank");start_drag(f);cached_frame(f,cached)!!;uint active_renders=cache_renders;ulong active_hits=cached.info()!!.hits;cached_frame(f,cached)!!;check(f.dragging.has_active()!!&&cache_renders==active_renders&&cached.info()!!.hits==active_hits+1&&f.tree.text_pixels()!!.len>0,"Cached source hit starts drag; after explicit start invalidation, genuine active hit retains fresh separate preview outside cachedroot");(void)f.tree.dispatch_event(up(70,10))!!;check(f.model.read(&f.app)!!.drops==1&&!f.dragging.has_active()!!,"Typed drop metadata remains current across cached source replay");
 model.@update(&f.app;entity::Context{CacheModel} context){context.set({f,true})!!;}!!;(void)f.app.flush()!!;cached_frame(f,cached)!!;ulong hits=cached.info()!!.hits;uint renders=cache_renders;cached_frame(f,cached)!!;
 check(cache_renders==renders+1&&cached.info()!!.hits==hits&&cached.info()!!.skip==views::CacheSkip.VOLATILE,"Reading active drag in cachedrender marks volatile, even wheninactive, instead of freezing visuals");
 cached.release()!!;caches.close()!!;erased.release()!!;model.release()!!;store.close()!!;cleanup(f);
}fn void window_cases() @noinline {
 Fixture* f=mem::new(Fixture);defer mem::free(f);setup(f);entity::Store{CacheModel} store;store.init(&f.app)!!;entity::Entity{CacheModel} model=store.new({f,false})!!;
 view::View{CacheModel} typed=view::clone_entity{CacheModel}(&f.app,model,&cached_render)!!;views::AnyView root=view::erase{CacheModel}(&f.views,&typed)!!;ui::windows::Registry windows;windows.init(&f.app)!!;ui::windows::AnyWindowHandle window=windows.create(&root,{0,0,100,80})!!;
 check(window.render()!!,"Real retained Window first commits ordinary View");(void)window.dispatch_event(down())!!;(void)window.dispatch_event(move(4,1))!!;check(f.dragging.has_active()!!&&window.render()!!,"Retained Window automatically mounts actual preview without manual Frame helper");
 gpu::Quad[] quads=window.quads()!!;check(quads[quads.len-1].r==1&&quads[quads.len-1].g==1&&f.guards>=2,"Automatic Window preview uses terminal layer and guarded complete Frame");window.remove()!!;windows.close()!!;check(f.dragging.has_active()!!,"Source Window removal has no hidden Tree retain; global item/preview remain independently owned until stop/drop");
 el::Tree other;other.init(&f.app)!!;other.@frame({0,0,100,80},el::box((el::Key)1,0).column(0,0).on_drop(f.drop)!!;el::Frame frame){frame.finish()!!;}!!;
 (void)other.dispatch_event(up())!!;check(!f.dragging.has_active()!!&&f.model.read(&f.app)!!.drops==1,"SameApp differentTree drop consumes globally owned typed session after source Window retirement");other.close()!!;
 model.release()!!;store.close()!!;cleanup(f);
}
fn void external_file_separation() @noinline {
 Fixture* f=mem::new(Fixture);defer mem::free(f);setup(f);frame(f)!!;start_drag(f);
 input::Batch* batch=mem::new(input::Batch);defer mem::free(batch);batch.count=1;
 batch.files.append("C:/virtual/drop.txt")!!;
 batch.storage[0]={.kind=input::Kind.FILE_ENTER,.x=70,.y=10,.file_window=1,.file_session=1,.file_count=1};
 (void)f.tree.dispatch_batch_event(batch,0)!!;
 batch.storage[0]={.kind=input::Kind.FILE_PENDING,.x=70,.y=10,.file_window=1,.file_session=1};
 (void)f.tree.dispatch_batch_event(batch,0)!!;
 check(f.dragging.has_active()!!&&!f.model.read(&f.app)!!.moves,"External file movement cannot invoke internal typed drag handlers");
 batch.storage[0]={.kind=input::Kind.FILE_SUBMIT,.x=70,.y=10,.file_window=1,.file_session=1};
 (void)f.tree.dispatch_batch_event(batch,0)!!;
 check(f.dragging.has_active()!!&&!f.model.read(&f.app)!!.drops&&!f.model.read(&f.app)!!.predicates,"External file submit cannot consume internal typed drag payload");
 (void)f.tree.dispatch_event(up(70,10))!!;
 check(!f.dragging.has_active()!!&&f.model.read(&f.app)!!.drops==1,"Admitted internal mouse release still consumes its own typed session");cleanup(f);
}
