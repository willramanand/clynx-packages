module hit_test_checks;
import input,input::listeners @public,input::listeners::capture,gpui @public,gpui::entity @public;
import ui,ui::elements @public,std::io,libc;
alias el=module ui::elements;alias entity=module gpui::entity;alias lc=module input::listeners::capture;alias ls=module input::listeners;
fn void check(bool value,String message){if(!value){io::eprintfn("HIT TEST FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
const LOG=64;
struct Model {uint[LOG] tags;ls::Kind[LOG] kinds;bool[LOG] hovered;uint count;}
struct Payload {uint tag;}
alias CaptureView=lc::View{Model,Payload};
fn void? callback(CaptureView capture,entity::Context{Model} context,ls::Control control,ls::Event event)
{
    Payload payload=capture.read()!;
    Model model=context.read()!;
    if(model.count<LOG){model.tags[model.count]=payload.tag;model.kinds[model.count]=event.kind;model.hovered[model.count]=event.hovered;model.count++;}
    context.set(model)!;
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
fn ls::Listener make(Fixture* f,ls::Spec spec,uint tag)
{Payload payload={tag};return lc::adopt{Model,Payload}(&f.listeners,spec,f.model.downgrade()!!,&payload,&callback)!!;}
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
    f.tree.close()!!;
    now_ms+=1000;(void)f.app.flush()!!;
    f.listeners.close()!!;f.model.release()!!;f.store.close()!!;f.app.close()!!;mem::free(f);
}
fn void run()
{
    occlusion();block_except_scroll();capture_and_out();hover_and_exit();hover_after_layout();tooltips();hoverable_tooltip();close_cancels();
    io::printn("Hit test W1.5A: occlusion, capture, out/exit/hover listeners, tooltip timing passed; portable, no OS input");
}
