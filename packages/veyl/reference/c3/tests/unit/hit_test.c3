module hit_test_checks;
import input,input::listeners @public,input::listeners::capture,gpui @public,gpui::entity @public;
import ui,ui::elements @public,ui::views @public,ui::view,ui::custom,ui::container_query,ui::list @public,ui::anchored,gpu,std::io,libc;
alias views=module ui::views;alias view=module ui::view;alias custom=module ui::custom;alias query=module ui::container_query;
alias li=module ui::list;alias el=module ui::elements;alias entity=module gpui::entity;alias lc=module input::listeners::capture;alias ls=module input::listeners;
fn void check(bool value,String message){if(!value){io::eprintfn("HIT TEST FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
const LOG=64;
struct Model {uint[LOG] tags;ls::Kind[LOG] kinds;bool[LOG] hovered;uint count;}
struct Payload {uint tag;bool stop;}
alias CaptureView=lc::View{Model,Payload};
fn void? callback(CaptureView capture,entity::Context{Model} context,ls::Control control,ls::Event event)
{
    Payload payload=capture.read()!;
    Model model=context.read()!;
    if(model.count<LOG){model.tags[model.count]=payload.tag;model.kinds[model.count]=event.kind;model.hovered[model.count]=event.hovered;model.count++;}
    context.set(model)!;
    if(payload.stop)control.stop_propagation()!;
}
ulong now_ms;
fn ulong clock()=>now_ms;
struct Fixture {gpui::App app;entity::Store{Model} store;entity::Entity{Model} model;ls::Registry listeners;el::Tree tree;}
fn Fixture* fixture()
{
    Fixture* f=mem::new(Fixture);now_ms=1000;
    f.app.init(&clock)!!;f.store.init(&f.app)!!;f.model=f.store.new({})!!;f.listeners.init(&f.app)!!;f.tree.init(&f.app)!!;
    return f;
}
fn void Fixture.close(&self)
{self.tree.close()!!;self.listeners.close()!!;self.model.release()!!;self.store.close()!!;self.app.close()!!;mem::free(self);}
fn ls::Listener make(Fixture* f,ls::Spec spec,uint tag,bool stop=false)
{Payload payload={tag,stop};return lc::adopt{Model,Payload}(&f.listeners,spec,f.model.downgrade()!!,&payload,&callback)!!;}
fn Model read(Fixture* f)=>f.model.read(&f.app)!!;
fn void clear(Fixture* f){f.model.@update(&f.app;entity::Context{Model} context){context.set((Model){})!!;}!!;}
fn uint count_kind(Model model,ls::Kind kind,uint tag)
{uint n=0;for(uint i=0;i<model.count;i++)if(model.kinds[i]==kind && model.tags[i]==tag)n++;return n;}
fn input::Event mouse(input::Kind kind,float x,float y,input::MouseButton button=input::MouseButton.LEFT)
{
    bool click=kind==input::Kind.PRESS || kind==input::Kind.RELEASE;
    return {.kind=kind,.x=x,.y=y,.button=click ? button : input::MouseButton.NONE,.click_count=click ? 1 : 0};
}
fn void send(Fixture* f,input::Event event){(void)f.tree.dispatch_event(event)!!;}
fn el::Element root()=>el::box((el::Key)1,200).column(0,0);
// Target A at (0,0,100,40); optional overlay B absolutely over A's left half.
fn el::Element target(float top=0)=>el::box((el::Key)2,40).width(el::px(100)).absolute().left(el::px(0)).top(el::px(top));
fn el::Element overlay()=>el::box((el::Key)3,40).width(el::px(50)).absolute().left(el::px(0)).top(el::px(0));
fn void render(Fixture* f,el::Element a,el::Element b,bool with_b=true)
{
    f.tree.@frame({0,0,200,200},root();el::Frame frame)
    {
        el::Node r=frame.root()!!;(void)frame.add(r,a)!!;
        if(with_b)(void)frame.add(r,b)!!;
        frame.finish()!!;
    }!!;
}
fn el::ElementId a_id(Fixture* f)=>f.tree.find({(el::Key)1,(el::Key)2})!!;
fn el::ElementId b_id(Fixture* f)=>f.tree.find({(el::Key)1,(el::Key)3})!!;

fn void occlusion() @noinline
{
    Fixture* f=fixture();
    ls::Listener down=make(f,ls::mouse_down(),1);ls::Listener move=make(f,ls::mouse_move(),2);
    // NORMAL overlay: both A and B are hovered; A still receives events.
    render(f,target().listen(down)!!.listen(move)!!.on_click((ui::Action)7),overlay());
    send(f,mouse(input::Kind.MOVE,10,10));
    check(f.tree.element_hovered(a_id(f))!! && f.tree.element_hovered(b_id(f))!!,"NORMAL hitbox in front leaves the hitbox behind hovered");
    check(count_kind(read(f),ls::Kind.MOUSE_MOVE,2)==1,"Mouse move reaches A through a NORMAL overlay");
    // BLOCK_MOUSE overlay: A is neither hovered nor a listener/legacy action target.
    clear(f);
    render(f,target().listen(down)!!.listen(move)!!.on_click((ui::Action)7),overlay().occlude());
    send(f,mouse(input::Kind.MOVE,10,10));
    check(!f.tree.element_hovered(a_id(f))!! && f.tree.element_hovered(b_id(f))!!,"occlude hides the hitbox behind it");
    el::Hitbox a=f.tree.element_hitbox(a_id(f))!!;
    check(!f.tree.should_handle_scroll(a.id)!!,"BLOCK_MOUSE also blocks scroll targets behind it");
    check(f.tree.is_hovered_at(a.id,80,10)!! && !f.tree.is_hovered_at(a.id,10,10)!!,"is_hovered_at probes the committed frame at any point");
    send(f,mouse(input::Kind.PRESS,10,10));
    check(f.tree.dispatch(mouse(input::Kind.RELEASE,10,10))!!==(ui::Action)0,"Legacy action behind an occluder does not activate");
    check(count_kind(read(f),ls::Kind.MOUSE_DOWN,1)==0 && count_kind(read(f),ls::Kind.MOUSE_MOVE,2)==0,"Listeners behind an occluder do not run");
    // Uncovered right half still works.
    send(f,mouse(input::Kind.PRESS,80,10));
    check(f.tree.dispatch(mouse(input::Kind.RELEASE,80,10))!!==(ui::Action)7,"Uncovered part keeps legacy action");
    check(count_kind(read(f),ls::Kind.MOUSE_DOWN,1)==1,"Uncovered part keeps listeners");
    down.dispose();move.dispose();f.close();
}
fn void block_except_scroll() @noinline
{
    Fixture* f=fixture();
    ls::Listener move=make(f,ls::mouse_move(),2);ls::Listener wheel=make(f,ls::scroll(),3);
    render(f,target().listen(move)!!.listen(wheel)!!,overlay().block_mouse_except_scroll());
    send(f,mouse(input::Kind.MOVE,10,10));
    el::Hitbox a=f.tree.element_hitbox(a_id(f))!!;
    check(!f.tree.is_hovered(a.id)!! && f.tree.should_handle_scroll(a.id)!!,"BLOCK_MOUSE_EXCEPT_SCROLL keeps scroll but not hover behind it");
    send(f,{.kind=input::Kind.WHEEL,.x=10,.y=10,.delta=1});
    Model model=read(f);
    check(count_kind(model,ls::Kind.SCROLL,3)==1 && count_kind(model,ls::Kind.MOUSE_MOVE,2)==0,"Scroll passes the overlay; move does not");
    move.dispose();wheel.dispose();f.close();
}
fn void capture_and_out() @noinline
{
    Fixture* f=fixture();
    ls::Listener move=make(f,ls::mouse_move(),2);ls::Listener down_out=make(f,ls::mouse_down_out(),4);ls::Listener up_out=make(f,ls::mouse_up_out(),5);
    render(f,target().listen(move)!!.listen(down_out)!!.listen(up_out)!!,overlay(),false);
    send(f,mouse(input::Kind.PRESS,150,150));
    check(count_kind(read(f),ls::Kind.MOUSE_DOWN_OUT,4)==1,"mouse_down_out fires outside the element");
    send(f,mouse(input::Kind.RELEASE,150,150));
    check(count_kind(read(f),ls::Kind.MOUSE_UP_OUT,5)==1,"mouse_up_out fires outside the element");
    send(f,mouse(input::Kind.PRESS,10,10));send(f,mouse(input::Kind.RELEASE,10,10));
    check(count_kind(read(f),ls::Kind.MOUSE_DOWN_OUT,4)==1 && count_kind(read(f),ls::Kind.MOUSE_UP_OUT,5)==1,"Out listeners stay silent inside");
    send(f,mouse(input::Kind.RELEASE,150,150,input::MouseButton.RIGHT));
    check(count_kind(read(f),ls::Kind.MOUSE_UP_OUT,5)==1,"mouse_up_out matches its button");
    // Capture: A stays hovered while the pointer is elsewhere; MouseUp releases.
    send(f,mouse(input::Kind.PRESS,10,10));
    el::Hitbox a=f.tree.element_hitbox(a_id(f))!!;
    f.tree.capture_pointer(a.id)!!;
    check(f.tree.captured_hitbox()!!.equals(a.id),"capture_pointer records the hitbox");
    clear(f);
    send(f,mouse(input::Kind.MOVE,150,150));
    check(f.tree.is_hovered(a.id)!! && count_kind(read(f),ls::Kind.MOUSE_MOVE,2)==1,"Captured hitbox stays hovered outside its bounds");
    send(f,mouse(input::Kind.RELEASE,150,150));
    check(@fault_is(f.tree.captured_hitbox(),el::NO_HITBOX) && !f.tree.is_hovered(a.id)!!,"MouseUp releases pointer capture");
    f.tree.capture_pointer(a.id)!!;f.tree.release_pointer()!!;
    check(@fault_is(f.tree.captured_hitbox(),el::NO_HITBOX),"release_pointer clears capture");
    check(@fault_is(f.tree.capture_pointer({}),el::NO_HITBOX),"capture rejects an absent hitbox");
    move.dispose();down_out.dispose();up_out.dispose();f.close();
}
fn void hover_and_exit() @noinline
{
    Fixture* f=fixture();
    ls::Listener hover=make(f,ls::hover(),6);ls::Listener exit=make(f,ls::mouse_exit(),7);
    render(f,target().listen(hover)!!.listen(exit)!!,overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));send(f,mouse(input::Kind.MOVE,20,10));
    Model model=read(f);
    check(count_kind(model,ls::Kind.HOVER,6)==1 && model.hovered[0],"on_hover reports enter once");
    send(f,mouse(input::Kind.MOVE,150,150));
    model=read(f);
    check(count_kind(model,ls::Kind.HOVER,6)==2 && !model.hovered[1],"on_hover reports leave");
    send(f,mouse(input::Kind.MOVE,10,10));clear(f);
    send(f,{.kind=input::Kind.LEAVE});
    model=read(f);
    check(count_kind(model,ls::Kind.MOUSE_EXIT,7)==1 && count_kind(model,ls::Kind.HOVER,6)==1 && !model.hovered[1],"Window leave runs on_mouse_exit then on_hover(false)");
    check(!f.tree.element_hovered(a_id(f))!!,"Leave clears hover");
    // Keyboard modality suppresses hover until the next mouse move.
    send(f,mouse(input::Kind.MOVE,10,10));
    check(f.tree.element_hovered(a_id(f))!!,"Mouse move hovers again");
    send(f,{.kind=input::Kind.KEY_DOWN,.key=input::Key.A});
    check(f.tree.last_input_was_keyboard()!! && !f.tree.element_hovered(a_id(f))!!,"Key down switches to keyboard modality and hides hover");
    send(f,mouse(input::Kind.MOVE,11,10));
    check(!f.tree.last_input_was_keyboard()!! && f.tree.element_hovered(a_id(f))!!,"Mouse move restores mouse modality");
    hover.dispose();exit.dispose();f.close();
}
fn void hover_after_layout() @noinline
{
    Fixture* f=fixture();
    ls::Listener hover=make(f,ls::hover(),6);
    render(f,target(100).listen(hover)!!,overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));
    check(read(f).count==0,"Pointer outside A: no hover");
    // A moves under the still pointer; pinned paint defers the update.
    render(f,target(0).listen(hover)!!,overlay(),false);
    check(read(f).count==0,"Layout hover change is deferred past the frame");
    (void)f.app.flush()!!;
    Model model=read(f);
    check(model.count==1 && model.hovered[0],"Deferred on_hover(true) after layout moved A under the pointer");
    render(f,target(100).listen(hover)!!,overlay(),false);(void)f.app.flush()!!;
    model=read(f);
    check(model.count==2 && !model.hovered[1],"Deferred on_hover(false) after layout moved A away");
    hover.dispose();f.close();
}
uint builds;
fn void? tip(el::Frame frame,el::Node tooltip,void* context)
{
    builds++;
    (void)frame.add(tooltip,el::box((el::Key)9,12).width(el::px(30)))!;
}
fn el::ElementId? tooltip_id(Fixture* f)=>f.tree.find({(el::Key)1,el::TOOLTIP_KEY});
fn bool tooltip_painted(Fixture* f)
{
    el::ElementId? id=tooltip_id(f);
    if(catch id)return false;
    if(catch f.tree.element_hitbox(id))return false;
    return true;
}
fn void? orphan_delay(Fixture* f)
{
    f.tree.@frame({0,0,200,200},root();el::Frame frame){(void)frame.add(frame.root()!,el::box((el::Key)4,10).tooltip_delay(100))!;frame.finish()!;}!;
}
fn void advance(Fixture* f,ulong ms){now_ms+=ms;(void)f.app.flush()!!;}
fn void tooltips() @noinline
{
    Fixture* f=fixture();
    render(f,target().tooltip(&tip),overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));
    advance(f,499);render(f,target().tooltip(&tip),overlay(),false);
    check(!tooltip_painted(f) && builds==0,"Tooltip waits for the 500 ms show delay");
    advance(f,1);render(f,target().tooltip(&tip),overlay(),false);
    check(tooltip_painted(f) && builds==1,"Tooltip shows after the delay");
    ui::Rect bounds=f.tree.element_hitbox(tooltip_id(f)!!)!!.bounds;
    check(bounds.x==11 && bounds.y==11,"Tooltip sits at mouse + (1,1)");
    check(f.tree.element_hovered(a_id(f))!!,"Tooltip overlay does not occlude its source");
    // Moving away hides a non-hoverable tooltip at the next frame.
    send(f,mouse(input::Kind.MOVE,150,150));
    render(f,target().tooltip(&tip),overlay(),false);
    check(!tooltip_painted(f),"Leaving the source hides the tooltip");
    render(f,target().tooltip(&tip),overlay(),false);
    check(@fault_is(tooltip_id(f),el::STALE_ELEMENT),"Hidden tooltip is not rebuilt");
    // Leaving before the delay cancels the pending show.
    send(f,mouse(input::Kind.MOVE,10,10));send(f,mouse(input::Kind.MOVE,150,150));
    advance(f,600);render(f,target().tooltip(&tip),overlay(),false);
    check(!tooltip_painted(f),"Leaving during the delay cancels show");
    // Custom delay, then mouse down clears a non-hoverable tooltip.
    render(f,target().tooltip(&tip).tooltip_delay(100),overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));advance(f,100);
    render(f,target().tooltip(&tip).tooltip_delay(100),overlay(),false);
    check(tooltip_painted(f),"tooltip_delay sets the show delay");
    send(f,mouse(input::Kind.PRESS,10,10));send(f,mouse(input::Kind.RELEASE,10,10));
    render(f,target().tooltip(&tip).tooltip_delay(100),overlay(),false);
    check(!tooltip_painted(f),"Mouse down clears a non-hoverable tooltip");
    // An occluded source never schedules a tooltip.
    send(f,mouse(input::Kind.MOVE,150,150));
    render(f,target().tooltip(&tip),overlay().occlude());
    send(f,mouse(input::Kind.MOVE,10,10));advance(f,600);
    render(f,target().tooltip(&tip),overlay().occlude());
    check(!tooltip_painted(f),"Occluded source shows no tooltip");
    check(@fault_is(orphan_delay(f),el::INVALID_ELEMENT),"Tooltip options without a builder are rejected");
    f.close();
}
fn void hoverable_tooltip() @noinline
{
    Fixture* f=fixture();
    render(f,target().hoverable_tooltip(&tip),overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));advance(f,500);
    render(f,target().hoverable_tooltip(&tip),overlay(),false);
    check(tooltip_painted(f),"Hoverable tooltip shows");
    // Move onto the tooltip body, outside the 40 px tall source.
    send(f,mouse(input::Kind.MOVE,20,45));
    render(f,target().hoverable_tooltip(&tip),overlay(),false);
    check(tooltip_painted(f),"Pointer on a hoverable tooltip keeps it");
    send(f,mouse(input::Kind.MOVE,180,180));
    render(f,target().hoverable_tooltip(&tip),overlay(),false);
    check(tooltip_painted(f),"Hoverable tooltip waits before hiding");
    advance(f,499);render(f,target().hoverable_tooltip(&tip),overlay(),false);
    check(tooltip_painted(f),"Hide delay has not elapsed");
    advance(f,1);render(f,target().hoverable_tooltip(&tip),overlay(),false);
    check(!tooltip_painted(f),"Hoverable tooltip hides after 500 ms");
    f.close();
}
fn void close_cancels() @noinline
{
    Fixture* f=fixture();
    render(f,target().tooltip(&tip),overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));
    check(f.app.timer_wait()!!==500,"Hover schedules the show timer");
    f.tree.close()!!;
    check(f.app.timer_wait()!!==uint::max,"Tree.close cancels a pending tooltip timer");
    now_ms+=1000;(void)f.app.flush()!!;
    f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
    // Removing the source node drops its keyed state and cancels the timer.
    f=fixture();
    render(f,target().tooltip(&tip),overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));
    check(f.app.timer_wait()!!==500,"Show timer pending before removal");
    render(f,el::box((el::Key)4,40).width(el::px(100)),overlay(),false);
    check(f.app.timer_wait()!!==uint::max,"Removing the source while waiting cancels the show timer");
    advance(f,600);render(f,target().tooltip(&tip),overlay(),false);
    check(!tooltip_painted(f),"Removed source never shows its tooltip");
    f.close();
}
// Blocker: uniform lists re-enter Frame.layout; the tooltip is built once.
fn void tooltip_with_uniform_list() @noinline
{
    Fixture* f=fixture();
    el::ScrollRegistry registry;registry.init(&f.app)!!;el::ScrollHandle handle=registry.create()!!;
    render_list(f,handle)!!;
    send(f,mouse(input::Kind.MOVE,10,10));advance(f,500);
    uint before=builds;
    render_list(f,handle)!!;
    check(tooltip_painted(f) && builds==before+1,"Visible tooltip next to a uniform list commits and builds once");
    render_list(f,handle)!!;
    check(tooltip_painted(f) && builds==before+2,"Each later frame builds the tooltip once");
    f.tree.close()!!;handle.release()!!;registry.close()!!;
    f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
}
fn void? render_list(Fixture* f,el::ScrollHandle handle)
{
    f.tree.@frame({0,0,200,200},root();el::Frame frame)
    {
        el::Node r=frame.root()!;(void)frame.add(r,target().tooltip(&tip))!;
        el::Node list=frame.uniform_list(r,el::box((el::Key)5,60).absolute().top(el::px(100)).width(el::px(80)),{10,20,1,false},handle)!;
        frame.layout()!;
        frame.@uniform_rows(list;uint index,el::Node row){(void)frame.add(row,el::box((el::Key)7,20))!;}!;
        frame.prepaint()!;frame.paint()!;frame.commit()!;
    }!;
}
// Major 2: nodes admitted in prepaint (cached views, container queries).
Fixture* cache_owner;ls::Listener cache_hover;bool cache_context;int marker;void* seen_context;uint cache_renders;
fn void? context_tip(el::Frame frame,el::Node tooltip,void* context)
{
    seen_context=context;builds++;
    (void)frame.add(tooltip,el::box((el::Key)9,12).width(el::px(30)))!;
}
fn el::Element late_target()=>el::box((el::Key)10,40).width(el::px(100)).tooltip(&context_tip,cache_context ? (void*)&marker : null).listen(cache_hover)!!;
fn void? cached_render(entity::Context{Model} model,el::ComposeContext builder)
{
    cache_renders++;(void)builder.add(late_target())!;
}
struct CacheFixture {views::Registry erased;views::AnyView source;views::CacheRegistry caches;views::CachedView cached;}
fn void? render_cached(Fixture* f,CacheFixture* c)
{
    f.tree.@frame({0,0,200,200},root();el::Frame frame)
    {
        (void)c.cached.mount(frame,frame.root()!,el::box((el::Key)2,40).width(el::px(100)).column(0,0))!;
        frame.finish()!;
    }!;
}
fn el::ElementId? late_tooltip(Fixture* f)=>f.tree.find({(el::Key)1,el::TOOLTIP_KEY});
fn void cached_view_interactions(bool with_context) @noinline
{
    Fixture* f=fixture();cache_owner=f;cache_context=with_context;cache_hover=make(f,ls::hover(),6);
    CacheFixture* c=mem::new(CacheFixture);
    c.erased.init(&f.app)!!;view::View{Model} typed=view::clone_entity{Model}(&f.app,f.model,&cached_render)!!;c.source=view::erase{Model}(&c.erased,&typed)!!;
    c.caches.init(&f.app)!!;c.cached=c.caches.cache_clone(c.source)!!;
    render_cached(f,c)!!;render_cached(f,c)!!;
    uint hits=(uint)c.cached.info()!!.hits;
    check(with_context ? hits==0 : hits==1,with_context ? "A tooltip context keeps the view from being snapshotted" : "Cached view replays on the second frame");
    send(f,mouse(input::Kind.MOVE,10,10));
    Model model=read(f);
    check(count_kind(model,ls::Kind.HOVER,6)==1 && model.hovered[0],"on_hover works inside a cached view");
    advance(f,500);seen_context=null;uint before=builds;
    render_cached(f,c)!!;
    check(builds==before+1 && @ok(late_tooltip(f)),"Tooltip inside a cached view shows");
    check(seen_context==(with_context ? (void*)&marker : null),"Builder receives the current frame's context");
    // The hover callback wrote the view's model, so that frame missed; the
    // next quiet frame replays the view and still builds the tooltip.
    hits=(uint)c.cached.info()!!.hits;before=builds;
    render_cached(f,c)!!;
    check(builds==before+1 && @ok(late_tooltip(f)),"Tooltip stays visible across the next frame");
    check(with_context ? c.cached.info()!!.hits==0 : c.cached.info()!!.hits==(ulong)hits+1,with_context ? "Context-bearing view keeps rendering afresh" : "Tooltip source restored from a cache hit keeps its tooltip");
    f.tree.close()!!;c.cached.release()!!;c.caches.close()!!;c.source.release()!!;c.erased.close()!!;mem::free(c);
    cache_hover.dispose();f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
}
macro bool @ok(#expression){if(catch #expression)return false;return true;}
struct QueryCapture {bool live;}
fn void QueryCapture.dispose(&self){*self={};}
fn void? query_render(QueryCapture* value,el::ContainerQueryContext context)
{
    context.@children(;el::ComposeContext builder){(void)builder.add(late_target())!;}!;
}
fn void? render_query(Fixture* f)
{
    f.tree.@frame({0,0,200,200},root();el::Frame frame)
    {
        QueryCapture value={true};
        (void)query::adopt{QueryCapture}(frame,frame.root()!,el::container_query((el::Key)2).width(el::px(100)).height(el::px(40)),&value,&query_render)!;
        frame.finish()!;
    }!;
}
fn void container_query_interactions() @noinline
{
    Fixture* f=fixture();cache_context=false;cache_hover=make(f,ls::hover(),6);
    render_query(f)!!;
    send(f,mouse(input::Kind.MOVE,10,10));
    Model model=read(f);
    check(count_kind(model,ls::Kind.HOVER,6)==1,"on_hover works inside a container query");
    advance(f,500);uint before=builds;render_query(f)!!;
    check(builds==before+1 && @ok(late_tooltip(f)),"Tooltip inside a container query shows");
    cache_hover.dispose();f.close();
}
// Minor 5/6/9 follow-ups.
fn void scroll_occlusion() @noinline
{
    Fixture* f=fixture();
    el::Element pane=el::box((el::Key)2,40).width(el::px(100)).absolute().left(el::px(0)).top(el::px(0)).column(0,0).scroll_y();
    f.tree.@frame({0,0,200,200},root();el::Frame frame)
    {
        el::Node r=frame.root()!!;el::Node p=frame.add(r,pane)!!;
        (void)frame.add(p,el::box((el::Key)5,200).width(el::px(100)))!!;
        (void)frame.add(r,overlay().occlude())!!;
        frame.finish()!!;
    }!!;
    el::ScrollResult2D blocked=f.tree.scroll_by(10,10,{0,20})!!;
    el::ScrollResult2D open=f.tree.scroll_by(80,10,{0,20})!!;
    check(blocked.consumed.y==0 && open.consumed.y==20,"scroll_by skips a scroll container behind an occluder");
    f.close();
}
struct Probe {uint dummy;}
struct Unit {bool ready;}
el::Hitbox[2] probe_boxes;bool probe_first_hovered,probe_second_hovered;
fn custom::Layout{Probe,Unit,Unit}? probe_request(Probe* value,el::CustomContext context)=>{{100,40},{true}};
fn Unit? probe_prepaint(Probe* value,Unit* layout,el::CustomContext context)
{
    probe_boxes[0]=context.insert_hitbox({0,0,100,40})!;
    probe_boxes[1]=context.insert_hitbox({0,0,50,40},el::HitboxBehavior.BLOCK_MOUSE)!;
    return {true};
}
fn void? probe_paint(Probe* value,Unit* layout,Unit* state,el::CustomContext context)
{
    probe_first_hovered=context.is_hovered(probe_boxes[0].id)!;probe_second_hovered=context.is_hovered(probe_boxes[1].id)!;
}
fn void custom_hitbox_order() @noinline
{
    Fixture* f=fixture();
    send(f,mouse(input::Kind.MOVE,10,10));
    for(uint pass=0;pass<2;pass++)
    {
        f.tree.@frame({0,0,200,200},root();el::Frame frame)
        {
            (void)custom::add{Probe,Unit,Unit}(frame,frame.root()!!,el::box((el::Key)2,0).height(el::content()),{},{.request=&probe_request,.prepaint=&probe_prepaint,.paint=&probe_paint})!!;
            frame.finish()!!;
        }!!;
    }
    check(!probe_first_hovered && probe_second_hovered,"Later custom hitbox occludes the earlier one");
    check(f.tree.is_hovered_at(probe_boxes[0].id,80,10)!! && !f.tree.is_hovered_at(probe_boxes[0].id,10,10)!!,"Custom hitboxes keep insertion order in the committed test");
    check(!f.tree.element_hovered(f.tree.find({(el::Key)1,(el::Key)2})!!)!!,"Custom hitboxes paint above their own node hitbox");
    f.close();
}
fn bool painted_color(Fixture* f,float r,float g)
{
    foreach(quad:f.tree.quads()!!)if(quad.r==r && quad.g==g && quad.a>0)return true;
    return false;
}
fn void hover_bg_occlusion() @noinline
{
    Fixture* f=fixture();
    send(f,mouse(input::Kind.MOVE,10,10));
    render(f,target().bg(ui::rgb(0x0000ff)).hover_bg(ui::rgb(0xff0000)),overlay(),false);render(f,target().bg(ui::rgb(0x0000ff)).hover_bg(ui::rgb(0xff0000)),overlay(),false);
    check(painted_color(f,1,0),"hover_bg paints for the hovered element");
    render(f,target().bg(ui::rgb(0x0000ff)).hover_bg(ui::rgb(0xff0000)),overlay().occlude().bg(ui::rgb(0x00ff00)));
    check(!painted_color(f,1,0),"hover_bg does not paint behind an occluder");
    f.close();
}
fn void frame_queries() @noinline
{
    Fixture* f=fixture();
    send(f,mouse(input::Kind.MOVE,10,10));
    render(f,target(),overlay(),false);
    bool hovered;el::Hitbox box;bool early_rejected;
    f.tree.@frame({0,0,200,200},root();el::Frame frame)
    {
        el::Node a=frame.add(frame.root()!!,target())!!;
        early_rejected=@fault_is(frame.hitbox(a),el::WRONG_PHASE);
        frame.layout()!!;frame.prepaint()!!;
        box=frame.hitbox(a)!!;hovered=frame.is_hovered(a)!!;
        frame.paint()!!;frame.commit()!!;
    }!!;
    check(early_rejected && hovered && box.bounds.width==100 && f.tree.element_hitbox(a_id(f))!!.id.equals(box.id),"Frame.hitbox/is_hovered report the prepainted hitbox");
    f.close();
}
fn void exit_stop_propagation() @noinline
{
    Fixture* f=fixture();
    ls::Listener exit=make(f,ls::mouse_exit(),7,true);
    render(f,target().listen(exit)!!,overlay(),false);
    send(f,mouse(input::Kind.MOVE,10,10));
    send(f,{.kind=input::Kind.LEAVE});
    check(count_kind(read(f),ls::Kind.MOUSE_EXIT,7)==1 && !f.tree.element_hovered(a_id(f))!!,"Leave clears the hit test even when mouse_exit stops propagation");
    exit.dispose();f.close();
}
fn void? reserved_key_frame(Fixture* f)
{
    f.tree.@frame({0,0,200,200},root();el::Frame frame){(void)frame.add(frame.root()!,el::box(el::TOOLTIP_KEY,10))!;frame.finish()!;}!;
}
fn void reserved_tooltip_key() @noinline
{
    Fixture* f=fixture();
    check(@fault_is(reserved_key_frame(f),el::INVALID_ELEMENT),"User content cannot claim the root tooltip key");
    f.close();
}
// Verifier blocker: list and cache builders need layout re-entry or cache
// resolution that the prepaint-time tooltip body never gets. They are refused
// with TOOLTIP_UNSUPPORTED and the failed tooltip resets so later frames work.
enum TipBody { UNIFORM, VARIABLE, CACHED, CONTAINER_QUERY, OUTER_ADD, LAYOUT, OUTER_ANCHOR, FAIL_ONCE, PREPAINT_FAIL, PAINT_FAIL }
TipBody tip_body;fault tip_fault;uint tip_failures;
el::ScrollHandle tip_handle;li::State tip_model;CacheFixture* tip_cache;
fn custom::Layout{Probe,Unit,Unit}? failing_request(Probe* value,el::CustomContext context)=>{{20,10},{true}};
fn Unit? failing_prepaint(Probe* value,Unit* layout,el::CustomContext context)=>el::CUSTOM_INVALID~;
fn void? failing_paint(Probe* value,Unit* layout,Unit* state,el::CustomContext context){}
fn Unit? passing_prepaint(Probe* value,Unit* layout,el::CustomContext context)=>{true};
fn void? fault_paint(Probe* value,Unit* layout,Unit* state,el::CustomContext context)=>el::CUSTOM_INVALID~;
fn void? tip_query_render(QueryCapture* value,el::ContainerQueryContext context)
{
    context.@children(;el::ComposeContext builder){(void)builder.add(el::box((el::Key)22,10).width(el::px(10)))!;}!;
}
fn void? plain_cached_render(entity::Context{Model} model,el::ComposeContext builder){(void)builder.add(el::box((el::Key)21,10).width(el::px(10)))!;}
fn void? body_tip(el::Frame frame,el::Node tooltip,void* context)
{
    tip_fault={};
    switch(tip_body)
    {
        case UNIFORM:
            if(catch err=frame.uniform_list(tooltip,el::box((el::Key)20,60).width(el::px(80)),{10,20,1,false},tip_handle)){tip_fault=err;return err~;}
        case VARIABLE:
            if(catch err=frame.variable_list(tooltip,el::box((el::Key)20,60).width(el::px(80)),tip_model,tip_handle)){tip_fault=err;return err~;}
        case CACHED:
            if(catch err=tip_cache.cached.mount(frame,tooltip,el::box((el::Key)20,40).width(el::px(100)).column(0,0))){tip_fault=err;return err~;}
        case CONTAINER_QUERY:
            QueryCapture value={true};
            if(catch err=query::adopt{QueryCapture}(frame,tooltip,el::container_query((el::Key)20).width(el::px(50)).height(el::px(20)),&value,&tip_query_render)){tip_fault=err;return err~;}
        case OUTER_ADD:
            if(catch err=frame.add(frame.root()!,el::box((el::Key)30,10).width(el::px(10)))){tip_fault=err;return err~;}
        case LAYOUT:
            (void)frame.add(tooltip,el::box((el::Key)9,12).width(el::px(30)))!;
            if(catch err=frame.layout()){tip_fault=err;return err~;}
        case OUTER_ANCHOR:
            if(catch err=frame.set_anchor(frame.root()!,ui::anchored::anchored())){tip_fault=err;return err~;}
        case FAIL_ONCE:
            if(tip_failures++==0)return el::INVALID_ELEMENT~;
            (void)frame.add(tooltip,el::box((el::Key)9,12).width(el::px(30)))!;
        case PREPAINT_FAIL:
            (void)custom::add{Probe,Unit,Unit}(frame,tooltip,el::box((el::Key)20,0).height(el::content()),{},{.request=&failing_request,.prepaint=&failing_prepaint,.paint=&failing_paint})!;
        case PAINT_FAIL:
            (void)custom::add{Probe,Unit,Unit}(frame,tooltip,el::box((el::Key)20,0).height(el::content()),{},{.request=&failing_request,.prepaint=&passing_prepaint,.paint=&fault_paint})!;
    }
}
fn void? render_tip(Fixture* f)
{
    f.tree.@frame({0,0,200,200},root();el::Frame frame){(void)frame.add(frame.root()!,target().tooltip(&body_tip))!;frame.finish()!;}!;
}
fn void tooltip_body_case(TipBody body,String refused,String recovered) @noinline
{
    Fixture* f=fixture();tip_body=body;tip_failures=0;
    el::ScrollRegistry registry;registry.init(&f.app)!!;tip_handle=registry.create()!!;
    li::Registry lists;lists.init(&f.app)!!;tip_model=lists.create(3)!!;tip_model.reset_with_uniform_height(3,20)!!;
    CacheFixture* c=mem::new(CacheFixture);tip_cache=c;
    c.erased.init(&f.app)!!;view::View{Model} typed=view::clone_entity{Model}(&f.app,f.model,&plain_cached_render)!!;c.source=view::erase{Model}(&c.erased,&typed)!!;
    c.caches.init(&f.app)!!;c.cached=c.caches.cache_clone(c.source)!!;
    render_tip(f)!!;
    send(f,mouse(input::Kind.MOVE,10,10));advance(f,500);
    if(body==TipBody.UNIFORM || body==TipBody.VARIABLE || body==TipBody.CACHED || body==TipBody.CONTAINER_QUERY ||
        body==TipBody.OUTER_ADD || body==TipBody.LAYOUT || body==TipBody.OUTER_ANCHOR)
    {
        check(@fault_is(render_tip(f),el::TOOLTIP_UNSUPPORTED) && tip_fault==el::TOOLTIP_UNSUPPORTED,refused);
    }
    else if(body==TipBody.FAIL_ONCE)
    {
        check(@fault_is(render_tip(f),el::INVALID_ELEMENT),refused);
    }
    else
    {
        check(@fault_is(render_tip(f),el::CUSTOM_INVALID),refused);
    }
    // Pointer still over the source: the failed tooltip must not be rebuilt.
    check(@ok(render_tip(f)) && !tooltip_painted(f),recovered);
    send(f,mouse(input::Kind.MOVE,150,150));
    check(@ok(render_tip(f)) && !tooltip_painted(f),"Frame after leaving the source succeeds");
    // A fresh hover shows the tooltip again once the builder can succeed.
    if(body==TipBody.FAIL_ONCE)
    {
        send(f,mouse(input::Kind.MOVE,10,10));advance(f,500);
        check(@ok(render_tip(f)) && tooltip_painted(f),"A fresh hover rebuilds the tooltip after a failed build");
    }
    f.tree.close()!!;c.cached.release()!!;c.caches.close()!!;c.source.release()!!;c.erased.close()!!;mem::free(c);
    tip_model.release()!!;lists.close()!!;tip_handle.release()!!;registry.close()!!;
    f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
}
fn void tooltip_bodies() @noinline
{
    tooltip_body_case(TipBody.UNIFORM,"uniform_list inside a tooltip faults TOOLTIP_UNSUPPORTED","Refused uniform_list tooltip resets; next frame succeeds");
    tooltip_body_case(TipBody.VARIABLE,"variable_list inside a tooltip faults TOOLTIP_UNSUPPORTED","Refused variable_list tooltip resets; next frame succeeds");
    tooltip_body_case(TipBody.CACHED,"CachedView.mount inside a tooltip faults TOOLTIP_UNSUPPORTED","Refused cached-view tooltip resets; next frame succeeds");
    tooltip_body_case(TipBody.CONTAINER_QUERY,"container query inside a tooltip faults TOOLTIP_UNSUPPORTED","Refused container-query tooltip resets; next frame succeeds");
    tooltip_body_case(TipBody.OUTER_ADD,"Tooltip builder add under the outer root faults TOOLTIP_UNSUPPORTED","Refused outer add resets; next frame succeeds");
    tooltip_body_case(TipBody.LAYOUT,"Frame.layout inside a tooltip builder faults TOOLTIP_UNSUPPORTED","Refused layout resets; next frame succeeds");
    tooltip_body_case(TipBody.OUTER_ANCHOR,"set_anchor on an outer node faults TOOLTIP_UNSUPPORTED","Refused outer set_anchor resets; next frame succeeds");
    tooltip_body_case(TipBody.FAIL_ONCE,"Tooltip builder fault fails the frame","Failed tooltip build resets the tooltip to hidden");
    tooltip_body_case(TipBody.PREPAINT_FAIL,"Tooltip body prepaint fault fails the frame","Failed tooltip prepaint resets the tooltip to hidden");
    tooltip_body_case(TipBody.PAINT_FAIL,"Tooltip body paint fault fails the frame","Failed tooltip paint resets the tooltip to hidden");
}
// Minor 3: a stopped mouse_exit skips pointer_leave; the fallback still redraws.
fn void? stop_only(CaptureView capture,entity::Context{Model} context,ls::Control control,ls::Event event){control.stop_propagation()!;}
fn void leave_stop_redraws() @noinline
{
    Fixture* f=fixture();
    Payload payload={7,true};
    ls::Listener exit=lc::adopt{Model,Payload}(&f.listeners,ls::mouse_exit(),f.model.downgrade()!!,&payload,&stop_only)!!;
    render(f,target().listen(exit)!!.bg(ui::rgb(0x0000ff)).hover_bg(ui::rgb(0xff0000)),overlay(),false);
    // Press/release (no move) hovers A without marking the window cursor
    // hovered, so cursor tracking does not invalidate on leave either.
    send(f,mouse(input::Kind.PRESS,10,10));send(f,mouse(input::Kind.RELEASE,10,10));
    render(f,target().listen(exit)!!.bg(ui::rgb(0x0000ff)).hover_bg(ui::rgb(0xff0000)),overlay(),false);
    check(painted_color(f,1,0),"hover_bg paints before leave");
    f.app.dirty=false;
    send(f,{.kind=input::Kind.LEAVE});
    check(f.app.dirty,"Leave stopped by mouse_exit still requests a redraw");
    render(f,target().listen(exit)!!.bg(ui::rgb(0x0000ff)).hover_bg(ui::rgb(0xff0000)),overlay(),false);
    check(!painted_color(f,1,0),"hover_bg clears on the redraw after a stopped leave");
    exit.dispose();f.close();
}
// Prior fix: refused dispatch must not run hit tracking (capture survives).
fn void refused_release_keeps_capture() @noinline
{
    Fixture* f=fixture();
    ls::Listener move=make(f,ls::mouse_move(),2);
    render(f,target().listen(move)!!,overlay(),false);
    send(f,mouse(input::Kind.PRESS,10,10));
    el::Hitbox a=f.tree.element_hitbox(a_id(f))!!;
    f.tree.capture_pointer(a.id)!!;
    f.tree.set_scale(2)!!;
    check(@fault_is(f.tree.dispatch_event(mouse(input::Kind.RELEASE,150,150)),el::STALE_LAYOUT),"Release on stale layout is refused");
    check(f.tree.captured_hitbox()!!.equals(a.id),"Refused release keeps pointer capture");
    move.dispose();f.close();
}
fn void run()
{
    occlusion();block_except_scroll();capture_and_out();hover_and_exit();hover_after_layout();tooltips();hoverable_tooltip();close_cancels();
    tooltip_with_uniform_list();cached_view_interactions(false);cached_view_interactions(true);container_query_interactions();
    scroll_occlusion();custom_hitbox_order();hover_bg_occlusion();frame_queries();exit_stop_propagation();reserved_tooltip_key();
    tooltip_bodies();leave_stop_redraws();refused_release_keeps_capture();
    io::printn("Hit test W1.5A: occlusion, capture, out/exit/hover listeners, tooltip timing passed; portable, no OS input");
}
