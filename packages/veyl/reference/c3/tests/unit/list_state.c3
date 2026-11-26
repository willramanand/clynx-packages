module list_state_checks;
import gpui @public,gpui::entity @public,ui,ui::list @public,ui::list::callbacks @public,ui::list::callbacks::capture @public,
    ui::elements @public,list_behavior_checks,ownership,ownership::lease @public,input,input::listeners @public,input::listeners::capture,std::io,libc;
alias li=module ui::list;alias cb=module ui::list::callbacks;alias cap=module ui::list::callbacks::capture;
alias el=module ui::elements;alias base=module list_behavior_checks;alias entity=module gpui::entity;
alias ls=module input::listeners;alias lc=module input::listeners::capture;
excuse { CALLBACK_FAILURE }
fn void check(bool value,String message){if(!value){io::eprintfn("LIST STATE FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void queries_and_scrollbar() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init(10);f.measure_all(50);f.draw(false,200)!!;
    check(!f.handle.is_scrolled_to_end()!!.value,"initial scrollable query");
    check(f.handle.bounds_for_list_item(0)!!.present,"measured source item bounds");
    f.handle.scrollbar_drag_started()!!;check(f.handle.is_scrollbar_dragging()!!,"drag starts");
    f.handle.set_offset_from_scrollbar({9,-150})!!;
    check(f.handle.list_logical_scroll_top()!!.index==3,"negative scrollbar offset resolves logical item");
    f.draw(false,200)!!;check(f.handle.scroll_px_offset_for_scrollbar()!!.y == -150,"negative scrollbar query");
    li::Size[1] grown={{100,550}};f.model.cache_measurements(9,grown[..])!!;f.draw(false,200)!!;
    check(f.handle.max_offset_for_scrollbar()!!.y==300,"frozen height remains500 while content grows1000");
    check(f.handle.scroll_px_offset_for_scrollbar()!!.y == -150,"growth preserves logical drag position");
    f.handle.scrollbar_drag_ended()!!;check(f.handle.max_offset_for_scrollbar()!!.y==800,"release exposes live height");
    f.handle.list_scroll_to({uint::max,55})!!;check(f.handle.list_logical_scroll_top()!!.index==10,"source count sentinel clamps large index");
    f.draw(false,200)!!;check(f.handle.offset()!!.y==800 && f.handle.is_scrolled_to_end()!!.value,"end sentinel settles at true bottom");
    f.handle.list_scroll_to({1,5})!!;f.draw(false,200)!!;
    f.handle.list_scroll_by(50)!!;check(f.handle.list_logical_scroll_top()!!.index==2 && f.handle.list_logical_scroll_top()!!.offset==5,"relative scroll resolves source position");
    f.draw(false,200)!!;check(f.handle.offset()!!.y==105,"relative request commits actual geometry");
    f.handle.set_follow_mode(el::ListFollowMode.TAIL)!!;f.draw(false,200)!!;
    f.handle.list_scroll_by(-50)!!;f.draw(false,200)!!;
    check(f.handle.offset()!!.y==750 && !f.handle.is_following_tail()!!,"relative Tail scroll starts at painted logical top and pauses following");
    f.handle.set_follow_mode(el::ListFollowMode.TAIL)!!;f.draw(false,200)!!;f.handle.scrollbar_drag_started()!!;
    grown[0].height=1050;f.model.cache_measurements(9,grown[..])!!;f.draw(false,200)!!;
    f.handle.set_offset_from_scrollbar({0,-799.5})!!;f.handle.scrollbar_drag_ended()!!;f.draw(false,200)!!;
    check(f.handle.is_following_tail()!! && f.handle.offset()!!.y==1300,"frozen end within1px resumes live tail");
    f.handle.scrollbar_drag_started()!!;f.model.reset(3)!!;
    check(!f.handle.is_scrollbar_dragging()!!,"reset immediately revokes frozen drag");
    check(f.handle.list_logical_scroll_top()!!.index==0,"reset clears Top logical anchor before tail next-frame repair");
    check(!f.handle.is_scrolled_to_end()!!.known,"unknown height query stays unknown");
    check(!f.handle.bounds_for_list_item(0)!!.present,"unknown source item has no measured bounds");
    f.close();
}
struct Target {uint calls;cb::ScrollEvent event;bool fail,not_ready,guards,readonly,release_source;}
base::Fixture* callback_fixture @private;
cap::View{Target,uint} escaped @private;
fn void? on_scroll(cap::View{Target,uint} capture,entity::Context{Target} target,cb::ScrollEvent event)
{
    (void)capture.read()!;escaped=capture;Target value=target.read()!;
    if(value.guards)
    {
        check(@fault_is(callback_fixture.tree.close(),el::FRAME_BUSY),"callback cannot close own Tree");
        check(@fault_is(callback_fixture.model.reset(1),li::FRAME_BUSY),"callback cannot mutate own source list");
        check(@fault_is(callback_fixture.model.clear_scroll_handler(),li::FRAME_BUSY),"callback cannot unsubscribe while delivering");
        check(@fault_is(callback_fixture.tree.scroll(5,5,1),cb::HANDLER_BUSY),"callback reentrant scroll rejects before mutation");
    }
    value.calls++;value.event=event;target.set(value)!;if(value.fail)return CALLBACK_FAILURE~;
}
fn bool? on_ready(cap::View{Target,uint} capture,entity::Context{Target} target,uint index)
{
    (void)capture.read()!;Target value=target.read()!;
    if(value.fail)return CALLBACK_FAILURE~;
    if(value.readonly){check(@fault_is(target.set(value),gpui::READ_ONLY),"readiness target is read-only");check(@fault_is(capture.set(9),gpui::BORROW_CONFLICT),"readiness capture is read-only");}
    return !(value.not_ready && index==0);
}
fn void handlers_and_readiness() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init(6);callback_fixture=f;defer callback_fixture=null;
    entity::Store{Target} targets;targets.init(&f.app)!!;entity::Entity{Target} target=targets.new({})!!;
    cb::Registry registry;registry.init(&f.app)!!;uint payload=7;
    cb::ScrollHandler handler=cap::bind_scroll{Target,uint}(&registry,target.downgrade()!!,payload,&on_scroll)!!;
    cb::WeakScrollHandler weak=handler.downgrade()!!;f.model.set_scroll_handler(&handler)!!;
    check(!handler.value.registry,"handler setter explicitly adopts source");
    target.@update(&f.app;entity::Context{Target} context){context.set({.guards=true})!!;}!!;
    f.draw()!!;(void)f.tree.scroll(5,5,20)!!;
    Target value=target.read(&f.app)!!;check(value.calls==1&&value.event.first==0&&value.event.end==2&&value.event.count==6&&value.event.is_scrolled,"source old range and total count callback");
    check(@fault_is(escaped.read(),cb::STALE_CALLBACK_SCOPE),"saved callback capture expires immediately");
    f.draw()!!;f.handle.list_scroll_to_end()!!;f.draw()!!;
    (void)f.tree.scroll(5,5,20)!!;value=target.read(&f.app)!!;check(value.calls==2,"saturated nonzero wheel still delivers");
    (void)f.tree.scroll(5,5,0)!!;check(target.read(&f.app)!!.calls==2,"zero wheel suppresses callback");
    f.model.clear_scroll_handler()!!;check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"unsubscribe releases installed lease");
    f.draw()!!;handler=cap::bind_scroll{Target,uint}(&registry,target.downgrade()!!,0,&on_scroll)!!;f.model.set_scroll_handler(&handler)!!;
    target.@update(&f.app;entity::Context{Target} context){Target current=context.read()!!;current.fail=true;context.set(current)!!;}!!;
    check(@fault_is(f.tree.scroll(5,5,-20),CALLBACK_FAILURE),"callback fault propagates");
    check(f.handle.offset()!!.y==60 && f.tree.state.layout_dirty,"callback fault preserves committed offset and dirty state");
    check(@fault_is(escaped.read(),cb::STALE_CALLBACK_SCOPE),"callback fault expires scoped capture");
    f.draw()!!;f.model.clear_scroll_handler()!!;
    cb::ReadinessHandler ready=cap::bind_readiness{Target,uint}(&registry,target.downgrade()!!,0,&on_ready)!!;f.model.set_item_measurement_readiness(&ready)!!;
    target.@update(&f.app;entity::Context{Target} context){context.set({.not_ready=true,.readonly=true})!!;}!!;
    f.handle.scroll_to_top()!!;f.model.remeasure_items(0,1)!!;f.draw(true)!!;
    check(!f.model.item(0)!!.measured,"stored predicate gates real sampled row");
    target.@update(&f.app;entity::Context{Target} context){context.set({})!!;}!!;f.draw(true)!!;
    check(f.model.item(0)!!.measured,"ready predicate allows true sample commit");
    f.ready[0]=false;f.model.remeasure_items(0,1)!!;f.draw(true)!!;
    check(!f.model.item(0)!!.measured,"explicit false wins stored true readiness");f.ready[0]=true;
    target.@update(&f.app;entity::Context{Target} context){context.set({.fail=true})!!;}!!;
    ulong epoch=f.tree.state.committed_epoch;ulong revision=f.model.revision()!!;
    check(@fault_is(f.draw(true),CALLBACK_FAILURE),"readiness callback fault aborts candidate frame");
    check(f.tree.state.committed_epoch==epoch && f.model.revision()!!==revision && !registry.running && !lease::access{li::Resource}(f.model.token)!!.captured,"failed sample preserves prior scene/cache and clears guards");
    target.@update(&f.app;entity::Context{Target} context){context.set({})!!;}!!;f.draw(true)!!;
    target.release()!!;targets.close()!!;f.model.remeasure_items(0,1)!!;f.draw(true)!!;
    check(!f.model.item(0)!!.measured,"expired readiness weak target means not ready");
    f.model.clear_item_measurement_readiness()!!;
    registry.close()!!;f.close();
}
fn void? prevent_scroll(lc::View{Target,uint} capture,entity::Context{Target} target,ls::Control control,ls::Event event)
{(void)capture.read()!;control.prevent_default()!;}
fn void listener_interception_and_reset() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init();
    entity::Store{Target} targets;targets.init(&f.app)!!;entity::Entity{Target} target=targets.new({})!!;
    cb::Registry callbacks;callbacks.init(&f.app)!!;ls::Registry listeners;listeners.init(&f.app)!!;
    cb::ScrollHandler scroll=cap::bind_scroll{Target,uint}(&callbacks,target.downgrade()!!,0,&on_scroll)!!;f.model.set_scroll_handler(&scroll)!!;
    ls::Listener listener=lc::bind{Target,uint}(&listeners,ls::scroll(),target.downgrade()!!,0,&prevent_scroll)!!;
    f.tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0).listen(listener)!!;el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!!,el::box((el::Key)2,40),f.model,f.handle)!!;frame.layout()!!;
        frame.@variable_rows(list;uint index,el::Node row){f.row(frame,row,index,false)!!;}!!;
        frame.prepaint()!!;frame.paint()!!;frame.commit()!!;
    }!!;listener.dispose();
    el::EventResult result=f.tree.dispatch_event({.kind=input::Kind.WHEEL,.x=5,.y=5,.delta=-1})!!;
    check(result.default_prevented && f.handle.offset()!!.y==0 && target.read(&f.app)!!.calls==0,"generic interception prevents actual list default and callback");
    f.draw()!!;(void)f.tree.dispatch_event({.kind=input::Kind.WHEEL,.x=5,.y=5,.delta=-1})!!;
    check(f.handle.offset()!!.y==48 && target.read(&f.app)!!.calls==1,"ordinary Window default reaches actual source callback");
    f.draw()!!;f.model.reset_with_uniform_height(6,20)!!;float before=f.handle.offset()!!.y;
    (void)f.tree.scroll(5,5,-20)!!;
    check(f.handle.offset()!!.y==before && target.read(&f.app)!!.calls==1,"reset suppresses both stale wheel movement and callback before repaint");
    f.draw()!!;
    // Resource/serial admission for every affected callback precedes offsets.
    callbacks.serial=ulong::max;before=f.handle.offset()!!.y;
    check(@fault_is(f.tree.scroll(5,5,20),gpui::GENERATION_EXHAUSTED),"callback serial exhaustion preflights");
    check(f.handle.offset()!!.y==before && !f.tree.state.layout_dirty,"preflight fault leaves geometry clean and offset unchanged");callbacks.serial=0;
    f.model.reset(0)!!;f.draw()!!;(void)f.tree.scroll(5,5,20)!!;
    Target empty=target.read(&f.app)!!;
    check(empty.event.count==0&&empty.event.first==0&&empty.event.end==1,"source end cursor can report count+1 even for empty list");
    check(!f.handle.is_scrolled_to_end()!!.known,"non-scrollable end query is unknown");
    f.model.clear_scroll_handler()!!;f.tree.close()!!;listeners.close()!!;
    target.release()!!;targets.close()!!;callbacks.close()!!;f.handle.release()!!;f.scrolls.close()!!;f.model.release()!!;f.models.close()!!;f.app.close()!!;
}
fn void zero_viewport_and_source_queries() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init();f.draw(false,0)!!;
    check(f.handle.list_viewport_bounds()!!.height==0,"zero viewport copied bounds");
    el::ListBool above=f.handle.item_is_above_viewport(0)!!;el::ListBool below=f.handle.item_is_below_viewport(0)!!;
    check(above.known && !above.value && below.known && below.value,"zero viewport source answers remain definitive");
    f.model.remeasure_items(2,3)!!;check(!f.handle.bounds_for_list_item(2)!!.present,"hint is not a measured source item");
    check(!f.handle.item_is_above_viewport(2)!!.known,"unmeasured query is unknown");
    f.handle.list_scroll_to({3,0})!!;
    check(f.handle.item_is_above_viewport(2)!!.value && !f.handle.item_is_below_viewport(2)!!.value,"before-anchor rows have known relative position without bounds");
    f.handle.scrollbar_drag_started()!!;f.model.reset_with_uniform_height(6,20)!!;
    check(!f.handle.is_scrollbar_dragging()!! && f.handle.list_logical_scroll_top()!!.index==0,"reset cancels old drag and source request immediately");
    f.draw(false,40)!!;check(f.handle.offset()!!.y==0,"pre-reset authored request cannot survive frame commit");
    f.handle.list_scroll_to({1,0})!!;f.draw(false,40)!!;check(f.handle.offset()!!.y==20,"post-reset source request remains usable");
    f.close();
}
struct Owned {uint* drops;el::Tree* close_during_drop;bool* guarded;}
fn void Owned.dispose(&self)
{if(self.drops)(*self.drops)++;if(self.close_during_drop && self.guarded)*self.guarded=@fault_is(self.close_during_drop.close(),el::FRAME_BUSY);*self={};}
fn void? owned_scroll(cap::View{Target,Owned} capture,entity::Context{Target} target,cb::ScrollEvent event)
{Target value=target.read()!;value.calls++;value.event=event;target.set(value)!;if(value.release_source)callback_fixture.model.release()!;}
fn void replacement_and_expiry() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init();f.draw()!!;
    cb::Registry callbacks;callbacks.init(&f.app)!!;entity::Store{Target} targets;targets.init(&f.app)!!;entity::Entity{Target} target=targets.new({})!!;
    uint drops=0;Owned source={.drops=&drops};cb::ScrollHandler first=cap::adopt_scroll{Target,Owned}(&callbacks,target.downgrade()!!,&source,&owned_scroll)!!;
    check(!source.drops,"capture adoption clears source only on success");f.model.set_scroll_handler(&first)!!;
    source={.drops=&drops};cb::ScrollHandler second=cap::adopt_scroll{Target,Owned}(&callbacks,target.downgrade()!!,&source,&owned_scroll)!!;
    f.model.set_scroll_handler(&second)!!;check(drops==1,"handler replacement drops previous owned capture once");
    gpui::App* other=mem::new(gpui::App);defer mem::free(other);other.init()!!;
    entity::Store{Target} other_targets;other_targets.init(other)!!;entity::Entity{Target} other_target=other_targets.new({})!!;
    cb::Registry other_callbacks;other_callbacks.init(other)!!;uint wrong_drops=0;Owned wrong_source={.drops=&wrong_drops};
    cb::ScrollHandler wrong=cap::adopt_scroll{Target,Owned}(&other_callbacks,other_target.downgrade()!!,&wrong_source,&owned_scroll)!!;
    check(@fault_is(f.model.set_scroll_handler(&wrong),gpui::WRONG_APP),"cross-App replacement rejects before ownership transfer");
    check(wrong.value.registry==&other_callbacks && wrong_drops==0 && drops==1,"failed replacement preserves both handler owners");
    wrong.dispose();check(wrong_drops==1,"failed transfer remains caller-releasable");other_callbacks.close()!!;other_target.release()!!;other_targets.close()!!;other.close()!!;
    check(@fault_is(callbacks.close(),ownership::OWNERS_REMAIN),"source owner pins installed handler");
    uint thread=f.app.thread;f.app.thread=thread+1;check(@fault_is(f.model.summary(),gpui::WRONG_THREAD),"optimized list thread guard");f.app.thread=thread;
    cb::Registry copied=callbacks;check(@fault_is(copied.close(),ownership::REGISTRY_MOVED),"callback registry address anchor");
    target.release()!!;targets.close()!!;(void)f.tree.scroll(5,5,20)!!;
    check(f.handle.offset()!!.y==20,"expired typed callback target skips after valid scroll");
    f.draw()!!;f.model.clear_scroll_handler()!!;check(drops==2,"unsubscribe drops final owned capture once");
    callbacks.close()!!;f.close();
}
fn void cleanup_keeps_tree_guard() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init();f.draw()!!;callback_fixture=f;defer callback_fixture=null;
    entity::Store{Target} targets;targets.init(&f.app)!!;entity::Entity{Target} target=targets.new({.release_source=true})!!;
    cb::Registry callbacks;callbacks.init(&f.app)!!;uint drops=0;bool guarded=false;Owned source={&drops,&f.tree,&guarded};
    cb::ScrollHandler handler=cap::adopt_scroll{Target,Owned}(&callbacks,target.downgrade()!!,&source,&owned_scroll)!!;f.model.set_scroll_handler(&handler)!!;
    (void)f.tree.scroll(5,5,20)!!;
    check(!f.model.registry && drops==1 && guarded,"last source owner cleanup stays inside Tree guard through payload drop");
    f.tree.close()!!;f.handle.release()!!;f.scrolls.close()!!;f.models.close()!!;
    target.release()!!;targets.close()!!;callbacks.close()!!;f.app.close()!!;
}
fn void numeric_admission_and_weak_model() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init();f.draw()!!;
    ulong before=el::scroll_data(f.handle)!!.revision;
    check(@fault_is(f.handle.list_scroll_to({0,-1}),el::INVALID_ELEMENT),"negative Position strict admission");
    float infinity=bitcast((uint)0x7f800000,float);
    check(@fault_is(f.handle.set_offset_from_scrollbar({infinity,0}),el::INVALID_ELEMENT),"unused scrollbar x still finite-admitted");
    check(@fault_is(f.handle.list_scroll_by((double)infinity),el::INVALID_ELEMENT),"relative infinite distance rejects");
    check(el::scroll_data(f.handle)!!.revision==before && !f.handle.info()!!.pending,"numeric faults preserve prior request");
    li::State moved=f.model.take();moved.release()!!;f.models.close()!!;
    check(@fault_is(f.handle.max_offset_for_scrollbar(),li::REGISTRY_CLOSED),"new facade rejects retired weak source model");
    check(f.handle.offset()!!.y==0,"legacy copied geometry needs no new model owner");
    (void)f.tree.scroll(5,5,20)!!;check(f.handle.offset()!!.y==20,"legacy scroll remains usable after weak model retirement");
    f.tree.close()!!;f.handle.release()!!;f.scrolls.close()!!;f.app.close()!!;
}
fn void bottom_scrollbar_policy() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init(10);f.measure_all(50);
    el::VariableListOptions options={.alignment=el::ListAlignment.BOTTOM};f.draw(false,200,options)!!;
    f.handle.scrollbar_drag_started()!!;li::Size[1] grown={{100,550}};f.model.cache_measurements(9,grown[..])!!;f.draw(false,200,options)!!;
    f.handle.set_offset_from_scrollbar({0,-300})!!;
    check(f.handle.list_logical_scroll_top()!!.index==10 && f.handle.scroll_px_offset_for_scrollbar()!!.y == -300,"Bottom frozen-end setter uses source unanchored sentinel and frozen query");
    f.draw(false,200,options)!!;check(f.handle.offset()!!.y==800,"Bottom source end follows live growth without Tail mode");
    f.handle.scrollbar_drag_ended()!!;f.close();
}
fn void wrong_viewport_admission() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init();f.handle.list_scroll_to({3,0})!!;
    f.tree.@frame({0,0,100,40},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node container=frame.add(frame.root()!!,el::box((el::Key)2,40).column(0,0).scroll_y().track_scroll(f.handle))!!;
        (void)frame.add(container,el::box((el::Key)7,120))!!;frame.finish()!!;
    }!!;
    check(f.handle.info()!!.error==el::NOT_VARIABLE_LIST && !f.handle.info()!!.pending,"prebind source request resolves wrong viewport with typed error");
    ulong revision=el::scroll_data(f.handle)!!.revision;
    check(@fault_is(f.handle.list_scroll_to({0,0}),el::NOT_VARIABLE_LIST) && @fault_is(f.handle.list_scroll_to_end(),el::NOT_VARIABLE_LIST) &&
        @fault_is(f.handle.list_scroll_to_reveal_item(1),el::NOT_VARIABLE_LIST),"bound wrong-type source requests reject");
    check(el::scroll_data(f.handle)!!.revision==revision,"wrong-type admission preserves request state");
    f.handle.set_offset({0,20})!!;f.draw()!!;check(!f.handle.info()!!.error,"ordinary request and variable rebind recover after type fault");
    f.close();
}
fn void? draw_padded(base::Fixture* f,float height=40,float padding=5,bool measured=true)
{
    f.tree.@frame({0,0,100,height},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        el::Node list=frame.variable_list(frame.root()!,el::box((el::Key)2,height).inset(padding),f.model,f.handle)!;frame.layout()!;
        if(measured){frame.@measured_variable_rows(list;el::Frame target,uint index,el::Node row){f.row(target,row,index,true)!;}!;}
        else {frame.@variable_rows(list;uint index,el::Node row){f.row(frame,row,index,false)!;}!;}
        frame.prepaint()!;frame.paint()!;frame.commit()!;
    }!;
}
fn void source_reveal_policy() @noinline
{
    base::Fixture* f=mem::new(base::Fixture);defer mem::free(f);f.init();
    li::Size[1] tall={{100,100}};f.model.cache_measurements(2,tall[..])!!;f.heights[2]=100;draw_padded(f)!!;
    f.handle.reveal_item(2)!!;draw_padded(f)!!;
    check(f.handle.offset()!!.y==40,"existing generic measured NEAREST keeps oversized START policy");
    f.handle.scroll_to_top()!!;draw_padded(f)!!;f.handle.list_scroll_to_reveal_item(2)!!;
    li::Position top=f.handle.list_logical_scroll_top()!!;check(top.index==2&&top.offset==70,"source later tall item derives bottom with both padding sides");
    draw_padded(f)!!;check(f.handle.offset()!!.y==110,"source tall reveal commits BOTTOM not generic START");
    el::ListBounds authored=f.handle.bounds_for_list_item(2)!!;
    check(authored.present&&authored.value.x==5&&authored.value.width==90&&authored.value.y == -70,"source bounds use retained anchor and horizontal padding without vertical padding");
    f.handle.list_scroll_to_reveal_item(2)!!;draw_padded(f)!!;check(f.handle.offset()!!.y==40,"source current anchor item chooses START");
    f.handle.list_scroll_to_reveal_item(0)!!;draw_padded(f)!!;check(f.handle.offset()!!.y==0,"source earlier item chooses START");
    draw_padded(f,40,0)!!;draw_padded(f,0,0)!!;f.handle.list_scroll_to_reveal_item(1)!!;
    top=f.handle.list_logical_scroll_top()!!;check(top.index==1&&top.offset==20,"zero viewport preserves source end-of-item anchor rather than next item");
    draw_padded(f,0,0)!!;top=f.handle.list_logical_scroll_top()!!;
    check(top.index==1&&top.offset==20&&f.handle.bounds_for_list_item(1)!!.present,"committed boundary anchor retains source item bounds");
    (void)f.tree.scroll(5,0,0)!!;
    f.handle.list_scroll_to_reveal_item(4)!!;f.model.reset_with_uniform_height(6,20)!!;
    check(f.handle.list_logical_scroll_top()!!.index==0,"reset immediately expires source reveal anchor and pending intent");
    f.handle.list_scroll_to_reveal_item(1)!!;f.fail=true;f.fail_row=2;ulong epoch=f.tree.state.committed_epoch;
    check(@fault_is(draw_padded(f,40,0),base::ROW_FAILURE),"source reveal candidate render failure propagates");
    check(f.tree.state.committed_epoch==epoch && f.handle.info()!!.pending && f.model.item(2)!!.size.height==20,"failed reveal frame preserves scene/cache and explicit pending request");
    f.fail=false;draw_padded(f,40,0)!!;
    f.handle.set_follow_mode(el::ListFollowMode.TAIL)!!;draw_padded(f,40,0)!!;
    f.handle.list_scroll_to_reveal_item(0)!!;check(f.handle.is_following_tail()!!,"source reveal itself does not pause Tail mode");
    draw_padded(f,40,0)!!;check(f.handle.offset()!!.y==f.handle.info()!!.maximum.y,"active Tail overrides reveal on layout like source");
    f.close();
    base::Fixture* before=mem::new(base::Fixture);defer mem::free(before);before.init();
    before.handle.list_scroll_to_reveal_item(2)!!;draw_padded(before,40,0,false)!!;
    top=before.handle.list_logical_scroll_top()!!;
    check(before.handle.offset()!!.y==60&&top.index==2&&top.offset==20,"prebind source reveal resolves with absent prior viewport and keeps boundary anchor");
    before.close();
}
fn void run(){queries_and_scrollbar();handlers_and_readiness();zero_viewport_and_source_queries();replacement_and_expiry();listener_interception_and_reset();numeric_admission_and_weak_model();cleanup_keeps_tree_guard();bottom_scrollbar_policy();wrong_viewport_admission();source_reveal_policy();io::printn("ListState V233 authoring/query/drag/callback/readiness checks passed");}
