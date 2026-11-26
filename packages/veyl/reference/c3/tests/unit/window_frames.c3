module window_frames_checks;
import gpui @public,gpui::desktop @public,gpui::entity @public,ui,ui::elements,ui::windows @public,ui::window_frame,ui::window_frame_context,ui::view,ui::views,platform::desktop @public,platform::wake @public,input,gpu,ownership,std::io,libc;
alias windows=module ui::windows;alias frames=module ui::window_frame;alias target_frames=module ui::window_frame_context;
alias host=module gpui::desktop;alias entity=module gpui::entity;alias view=module ui::view;alias views=module ui::views;alias el=module ui::elements;alias driver=module platform::desktop;
excuse{TEST_FAILED,DRAW_FAILED}
struct Model {uint height;}
struct Terminal {uint draws;bool closed,skip,fail;float last_height;}
struct DriverState {Terminal[2] targets;uint opened;}
struct Payload {uint id;bool chain,fail,remove;}
struct Owned {uint value;}
alias Capture=frames::View{Payload};
ulong now_ms;uint calls,drops,target_calls,plain_calls;uint[128] order;gpui::FrameTick[2] ticks;Capture expired;
fn void check(bool value,String message){if(!value){io::eprintfn("WINDOW FRAME CHECK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn ulong clock()=>now_ms;
fn void Owned.dispose(&self){if(self.value){drops++;self.value=0;}}
fn Owned? Owned.clone(&self)=>*self;
fn void*? open(void* user,String title,uint width,uint height){DriverState* state=user;return &state.targets[state.opened++];}
fn void close(void* user,void* pointer){Terminal* target=pointer;target.closed=true;}
fn bool? poll(void* user,void* pointer,input::Batch* output,bool wait,uint timeout,wake::Signal signal){*output={.size={100,80}};return true;}
fn bool? draw(void* user,void* pointer,gpu::Quad[] quads,char[] text,char[] images){Terminal* target=pointer;target.last_height=quads.len?quads[0].height:0;if(target.fail)return DRAW_FAILED~;if(target.skip)return false;target.draws++;return true;}
fn void? key(void* user,void* pointer,input::KeyTicket ticket,bool consumed){}
fn bool? text_input(void* user,void* pointer,input::TextInput settings)=>false;
fn driver::Driver ops(DriverState* state)=>{state,&open,&close,&poll,&draw,&key,&text_input,null,null};
fn void? render(entity::Context{Model} model,el::ComposeContext context){(void)context.add(el::box((el::Key)3,(float)model.read()!.height).bg(ui::rgb(0xffffff)))!;}
fn windows::AnyWindowHandle create(host::Host* desktop,views::Registry* erased,entity::Entity{Model} model,gpui::App* app){
    view::View{Model} typed=view::clone_entity{Model}(app,model,&render)!!;defer typed.release()!!;
    views::AnyView root=view::erase_clone{Model}(erased,typed)!!;defer root.dispose();return desktop.open(&root,"frame",100,80)!!;
}
fn void? callback(Capture capture,windows::Context window,gpui::FrameTick tick){
    Payload state=capture.read()!;order[calls++]=state.id;ticks[state.id%2]=tick;expired=capture;
    check(@fault_is(windows::accept_next_frame(window.window_handle()!),gpui::BORROW_CONFLICT)||@fault_is(windows::accept_next_frame(window.window_handle()!),windows::WINDOW_BUSY),"Callback dispatch rejects reentry");
    if(state.chain){windows::NextFrameHandle next=frames::schedule{Payload}(window.frame_scheduler()!,{.id=state.id+1},&callback,0)!;next.detach()!;}
    if(state.remove)window.remove_window()!;
    if(state.fail)return TEST_FAILED~;
}
fn void? owned_callback(frames::View{Owned} capture,windows::Context window,gpui::FrameTick tick){
    Owned copy=capture.clone_owned()!;copy.dispose();Owned taken=capture.take_state()!;taken.dispose();
    Owned replacement={3};capture.adopt_state(&replacement)!;windows::NextFrameHandle handle=capture.handle()!;handle.cancel()!;
}
fn void? plain_callback(windows::Context window,gpui::FrameTick tick){plain_calls++;}
fn void? target_callback(entity::Context{Model} model,windows::Context window,gpui::FrameTick tick){target_calls++;model.set({77})!;window.refresh()!;}
fn void? captured_target(frames::View{Owned} capture,entity::Context{Model} model,windows::Context window,gpui::FrameTick tick){Owned state=capture.take_state()!;model.set({state.value})!;state.dispose();window.refresh()!;}
fn void run() @noinline
{
    now_ms=100;calls=0;drops=0;target_calls=0;plain_calls=0;order={};
    gpui::App* app=mem::new(gpui::App);defer mem::free(app);app.init(&clock)!!;
    entity::Store{Model} store;store.init(app)!!;entity::Entity{Model} first=store.new({10})!!;entity::Entity{Model} second=store.new({20})!!;
    views::Registry erased;erased.init(app)!!;host::Host desktop;DriverState native;host::init_driver(&desktop,app,ops(&native))!!;
    windows::AnyWindowHandle a=create(&desktop,&erased,first,app);windows::AnyWindowHandle b=create(&desktop,&erased,second,app);
    check(desktop.draw()!!==2,"Initial two-window presentation succeeds");
    windows::NextFrameHandle plain=a.on_next_frame(&plain_callback,0)!!;(void)app.flush()!!;check(desktop.draw()!!==0&&plain_calls==1,"Window on_next_frame runs without dirtying or presenting a clean Window");plain.dispose();
    windows::NextFrameScheduler sa=a.frame_scheduler()!!;windows::NextFrameScheduler sb=b.frame_scheduler()!!;
    windows::NextFrameHandle ha=frames::schedule{Payload}(sa,{.id=0},&callback)!!;windows::NextFrameHandle hb=frames::schedule{Payload}(sb,{.id=1},&callback)!!;
    check(app.wait_ms()!!==16&&!app.needs_work()!!,"Window request sleeps until its deadline without dirty paint");
    now_ms=115;(void)app.flush()!!;check(desktop.draw()!!==0&&!calls,"Early boundary never invokes waiting callbacks");
    b.set_bounds({0,0,0,0})!!;now_ms=116;(void)app.flush()!!;
    uint draws=native.targets[0].draws+native.targets[1].draws;
    check(desktop.draw()!!==0&&calls==1&&order[0]==0&&ha.status()!!.phase==gpui::FramePhase.COMPLETE&&hb.status()!!.phase==gpui::FramePhase.READY,"Only active Window accepts callback; noop callback needs no presentation");
    check(native.targets[0].draws+native.targets[1].draws==draws&&!app.needs_work()!!&&app.wait_ms()!!==uint::max,"Paused peer has no repeated timer or dirty spin");
    check(@fault_is(expired.read(),gpui::STALE_FRAME_SCOPE),"Captured view expires when once callback returns");
    (void)desktop.draw()!!;check(calls==1,"Other Window boundaries do not advance paused peer");
    b.set_bounds({0,0,100,80})!!;check(desktop.draw()!!==1&&calls==2&&order[1]==1&&ticks[1].number==1&&ticks[1].delta_ms==0,"Resumed Window accepts first callback with independent clock");
    windows::NextFrameHandle chained=frames::schedule{Payload}(sa,{.id=2,.chain=true},&callback,0)!!;(void)app.flush()!!;(void)desktop.draw()!!;
    check(calls==3,"Reentrant next-frame request is excluded from current snapshot");(void)app.flush()!!;(void)desktop.draw()!!;check(calls==4&&order[3]==3,"Chained request accepts once on a later turn");
    a.@update(app;windows::Context window){first.@update(app;entity::Context{Model} model){windows::NextFrameHandle frame=model.on_next_frame(window,&target_callback,0)!!;frame.detach()!!;}!!;}!!;
    (void)app.flush()!!;native.targets[0].fail=true;
    check(@fault_is(desktop.draw(),DRAW_FAILED)&&first.read(app)!!.height==77&&native.targets[0].last_height==77,"Typed callback updates before composition and GPU failure");
    native.targets[0].fail=false;uint before_calls=calls;check(desktop.draw()!!==1&&calls==before_calls&&target_calls==1,"GPU retry does not replay accepted callbacks");
    // A backend that declines presentation still accepts callbacks once.
    windows::NextFrameHandle skipped=frames::schedule{Payload}(sa,{.id=8},&callback,0)!!;
    a.refresh()!!;native.targets[0].skip=true;(void)app.flush()!!;uint before_skip=calls;
    check(desktop.draw()!!==0&&calls==before_skip+1&&skipped.status()!!.phase==gpui::FramePhase.COMPLETE,"Declined GPU presentation does not defer an accepted callback");
    native.targets[0].skip=false;check(desktop.draw()!!==1&&calls==before_skip+1,"Presentation retry never replays callback after backend false");skipped.dispose();
    a.@update(app;windows::Context window){first.@update(app;entity::Context{Model} model){windows::NextFrameHandle animation=model.request_animation_frame(window,0)!!;animation.detach()!!;}!!;}!!;
    (void)app.flush()!!;check(!a.info()!!.dirty,"Animation request waits without eagerly notifying target");
    check(desktop.draw()!!==1&&target_calls==1,"Typed animation request notifies its current entity on accepted frame and composes same turn");
    a.@update(app;windows::Context window){windows::NextFrameHandle animation=window.request_animation_frame(0)!!;animation.detach()!!;}!!;
    (void)app.flush()!!;check(desktop.draw()!!==1,"Window animation request refreshes Window at its next frame");
    Owned payload={7};windows::NextFrameHandle owned=frames::adopt{Owned}(sa,&payload,&owned_callback,0)!!;check(!payload.value,"Adoption clears source after successful admission");
    (void)app.flush()!!;(void)desktop.draw()!!;check(drops==3&&owned.status()!!.phase==gpui::FramePhase.CANCELLED,"Clone/take/self-cancel drops each explicit owner exactly once");
    windows::NextFrameHandle failed=frames::schedule{Payload}(sa,{.id=4,.fail=true},&callback,0)!!;windows::NextFrameHandle following=frames::schedule{Payload}(sa,{.id=5},&callback,0)!!;
    (void)app.flush()!!;check(@fault_is(desktop.draw(),TEST_FAILED)&&failed.status()!!.phase==gpui::FramePhase.FAILED&&following.status()!!.phase==gpui::FramePhase.COMPLETE,"Callback failure cleans batch and dispatches following requests once");
    windows::NextFrameHandle[windows::NEXT_FRAME_LIMIT] full;foreach(&entry:full)*entry=frames::schedule{Payload}(sa,{.id=6},&callback)!!;
    Owned retained={9};check(@fault_is(frames::adopt{Owned}(sa,&retained,&owned_callback),gpui::CAPACITY)&&retained.value==9,"Capacity rollback preserves caller capture");retained.dispose();sa.clear()!!;foreach(&entry:full)entry.dispose();
    uint thread=app.thread;app.thread++;check(@fault_is(sa.clear(),gpui::WRONG_THREAD),"Optimized Window frame guard checks owner thread");app.thread=thread;
    windows::NextFrameScheduler foreign=sa;foreign.origin.app_identity++;check(@fault_is(foreign.clear(),gpui::WRONG_APP),"Copied stale App identity rejects before Window queue access");
    entity::Entity{Model} ephemeral=store.new({2})!!;
    a.@update(app;windows::Context window){ephemeral.@update(app;entity::Context{Model} model){windows::NextFrameHandle frame=model.on_next_frame(window,&target_callback,0)!!;frame.detach()!!;}!!;}!!;
    ephemeral.release()!!;(void)app.flush()!!;(void)desktop.draw()!!;check(first.read(app)!!.height==77,"Dead weak target skips callback without touching Window or entity");
    a.@update(app;windows::Context window){first.@update(app;entity::Context{Model} model){Owned state={42};windows::NextFrameHandle frame=target_frames::adopt{Model,Owned}(model,window,&state,&captured_target,0)!!;check(!state.value,"Typed captured adoption transfers only on success");frame.detach()!!;}!!;}!!;
    (void)app.flush()!!;check(desktop.draw()!!==1&&first.read(app)!!.height==42,"Typed target and owned payload use same checked Window frame boundary");
    Owned rollback={19};now_ms=ulong::max-1;
    check(@fault_is(frames::adopt{Owned}(sa,&rollback,&owned_callback),gpui::TIMER_OVERFLOW)&&rollback.value==19,"Deadline overflow preserves adopted source and queue");now_ms=116;rollback.dispose();
    windows::Record* record=windows::access(a)!!;ulong order_before=record.next_frames.order;record.next_frames.order=ulong::max;Owned exhausted={20};
    check(@fault_is(frames::adopt{Owned}(sa,&exhausted,&owned_callback),gpui::GENERATION_EXHAUSTED)&&exhausted.value==20,"Order exhaustion preserves source before publication");record.next_frames.order=order_before;exhausted.dispose();
    windows::NextFrameHandle paused_clock=frames::schedule{Payload}(sa,{.id=10},&callback,0)!!;(void)app.flush()!!;now_ms=115;
    check(@fault_is(desktop.draw(),gpui::INVALID_FRAME_CLOCK)&&paused_clock.status()!!.phase==gpui::FramePhase.READY,"Reversed accepted clock fails before consuming callbacks");now_ms=116;(void)desktop.draw()!!;paused_clock.dispose();
    Owned pending={11};windows::NextFrameHandle cancelled=frames::adopt{Owned}(sb,&pending,&owned_callback)!!;windows::NextFrameHandle borrowed=cancelled;cancelled.cancel()!!;check(borrowed.status()!!.phase==gpui::FramePhase.CANCELLED,"Handle assignment shares cancellation authority");
    Owned cleanup={12};windows::NextFrameHandle removed=frames::adopt{Owned}(sa,&cleanup,&owned_callback)!!;uint previous=drops;
    windows::NextFrameHandle removing=frames::schedule{Payload}(sa,{.id=7,.remove=true},&callback,0)!!;(void)app.flush()!!;(void)desktop.draw()!!;
    check(native.targets[0].closed&&drops==previous+1&&@fault_is(removed.status(),windows::STALE_WINDOW),"Window removal cancels waiting captures before record retirement");
    removed.dispose();removing.dispose();ha.dispose();hb.dispose();chained.dispose();owned.dispose();failed.dispose();following.dispose();borrowed.dispose();
    check(@fault_is(sa.clear(),windows::STALE_WINDOW),"Retired Window identity never aliases a later queue");
    desktop.close()!!;check(@fault_is(sb.clear(),windows::STALE_WINDOW),"Closed Registry registration rejects without dereferencing saved registry storage");first.release()!!;second.release()!!;erased.close()!!;store.close()!!;app.close()!!;
    check(@fault_is(sb.clear(),gpui::APP_CLOSED),"Closed App rejects scheduler before saved registry access");
    io::printn("Window next-frame checks passed: per-window accepted frame, pre-compose callbacks, paused demand, typed weak targets, ownership and GPU retry isolation");
}
