// Actual own WM_CLOSE -> normal Host.next -> checked typed should-close callback.
// Private fixture SDK handles never enter the public API. No actual OS shutdown.
module native_close_callback_focused;
import gpui @public,gpui::entity,gpui::desktop @public;
import ui,ui::windows @public,ui::view,ui::views,ui::elements @public;
import ui::window::should_close,ui::window::close_capture;
import platform::desktop @public,platform::windowing,platform::windows::raw @public;
import gpu @public,std::io,libc;
alias host=module gpui::desktop;alias windows=module ui::windows;alias entity=module gpui::entity;
alias controls=module platform::windowing;alias backend=module platform::desktop;alias raw=module platform::windows::raw;
alias el=module ui::elements;
extern fn void* probe_start(void* first,void* second) @cname("gpui_host_close_probe_start");
extern fn int probe_post(void* probe,uint index,uint count) @cname("gpui_host_close_probe_post");
extern fn uint probe_observed(void* probe,uint index) @cname("gpui_host_close_probe_observed");
extern fn int probe_callback(void* probe,uint index) @cname("gpui_host_close_probe_callback");
extern fn int probe_live(void* probe,uint index) @cname("gpui_host_close_probe_live");
extern fn int probe_finish(void* probe) @cname("gpui_host_close_probe_finish");
struct Model {uint tag,calls;bool accept;}
struct Payload {uint tag;uint* drops;}
fn void Payload.dispose(&self){if(self.drops)(*self.drops)++;*self={};}
fn Payload? Payload.clone(self){Payload copy=self;copy.drops=null;return copy;}
struct Fixture {
    host::Host desktop;void* probe;
    windows::AnyWindowHandle[2] windows;
    controls::CloseRequest[2][2] requests;
    windows::Context saved_window;close_capture::View{Payload} saved_capture;
}
Fixture* current;
fn void check(bool ok,String message){if(!ok){io::eprintfn("NATIVE HOST CLOSE CALLBACK FAILED: %s",message);libc::exit(1);}}
macro bool @fault_is(#expression,fault expected){if(catch error=#expression)return error==expected;return false;}
fn void? render(entity::Context{Model} model,el::ComposeContext compose)
{(void)model;(void)compose.add(el::box((el::Key)3,24).width(el::px(96)).bg(ui::rgb(0x284058)))!;}
fn bool? close_callback(close_capture::View{Payload} capture,entity::Context{Model} context,windows::Context window)
{
    Fixture* f=current;Payload value=capture.clone_owned()!;defer value.dispose();Model model=context.read()!;
    check(model.tag==value.tag&&window.info()!.id.equals(f.windows[model.tag].id),"Typed callback binds the original Window and its own model/capture");
    check(probe_callback(f.probe,model.tag)!=0,"User callback runs after native WndProc unwinds on its hidden inactive owner thread");
    windows::Record* record=windows::access(f.windows[model.tag])!;
    controls::State native=f.desktop.state.services.query(f.desktop.state.driver.user,record.desktop.target)!;
    controls::CloseRequest request=native.close_request;
    check(request.present()&&model.calls<2&&record.close_state.pending.window==request.window&&record.close_state.pending.sequence==request.sequence,"Callback sees the exact copied actual native request identity");
    f.requests[model.tag][model.calls]=request;
    check(@fault_is(f.windows[model.tag].remove(),windows::WINDOW_BUSY),"Native owner stays borrowed throughout checked callback");
    f.saved_window=window;f.saved_capture=capture;model.calls++;context.set(model)!;window.refresh()!;
    return model.accept;
}
fn void* handle(windows::AnyWindowHandle window)
{
    backend::Target* target=windows::access(window)!!.desktop.target;gpu::State* renderer=gpu::state_for(target.renderer)!!;raw::WindowHandles handles;
    check(raw::handles(renderer.window.state,&handles)==1&&handles.window!=null,"Fixture extracts only its own actual native HWND");return handles.window;
}
fn void pump(Fixture* f,host::RoutedBatch* batch)
{
    host::Step step=f.desktop.next(batch,false)!!;
    check(step==host::Step.INPUT||step==host::Step.IDLE||step==host::Step.CLOSED||step==host::Step.EMPTY,"Ordinary bounded Host pump handles native close without foreign input");
    if(step==host::Step.INPUT)foreach(i,event:batch.input.events()!!){check(!event.key_ticket.present(),"Probe posts no user input");(void)f.desktop.dispatch_batch_event(batch.window,&batch.input,(uint)i)!!;}
}
fn void exercise(uint first_close) @noinline
{
    gpui::App app;app.init()!!;entity::Store{Model} models;models.init(&app)!!;ui::views::Registry views;views.init(&app)!!;
    Fixture* f=mem::new(Fixture);defer mem::free(f);current=f;
    entity::Entity{Model}[2] model;ui::views::AnyView[2] roots;uint[2] drops;
    for(uint i=0;i<2;i++){model[i]=models.new({.tag=i})!!;ui::view::View{Model} root=ui::view::clone_entity{Model}(&app,model[i],&render)!!;roots[i]=ui::view::erase{Model}(&views,&root)!!;}
    f.desktop.init(&app,gpu::BackendPreference.WINDOWS_D3D12_FIRST)!!;
    for(uint i=0;i<2;i++){
        controls::Options options=controls::options(i==0?"GPUI native close callback probe zero":"GPUI native close callback probe one",192,144)!!;
        options.show=false;options.focus=false;options.close_requests=true;f.windows[i]=f.desktop.open_options(&roots[i],options)!!;
        Payload payload={i,&drops[i]};(void)should_close::adopt{Model,Payload}(f.windows[i],model[i],&payload,&close_callback)!!;
        check(!payload.drops,"Explicit capture adoption clears the disposable source");
    }
    f.probe=probe_start(handle(f.windows[0]),handle(f.windows[1]));check(f.probe!=null,"SDK helper validates distinct exact titles, process, thread and hidden inactive fixture HWNDs");
    host::RoutedBatch* batch=mem::new(host::RoutedBatch);defer mem::free(batch);
    for(uint n=0;n<4;n++)pump(f,batch);
    for(uint i=0;i<2;i++){
        check(probe_post(f.probe,i,2)!=0,"Only two fixture-owned WM_CLOSE messages are queued");
        for(uint n=0;n<8;n++)pump(f,batch);
        check(probe_observed(f.probe,i)==2&&model[i].read(&app)!!.calls==1,"Duplicate actual WM_CLOSE coalesces to exactly one denied native request/callback");
        controls::State state=f.desktop.window_state(f.windows[i])!!;
        check(!state.close_request.present()&&!state.visible&&!state.active&&probe_live(f.probe,i)!=0&&!drops[i],"Refusal clears native request while keeping hidden inactive HWND and live capture");
        check(@fault_is(f.saved_window.app(),windows::STALE_WINDOW_SCOPE)&&@fault_is(f.saved_capture.clone_owned(),windows::STALE_WINDOW_SCOPE),"Saved checked Window and capture authority expire after callback scope");
    }
    check(f.requests[0][0].window!=f.requests[1][0].window&&model[0].read(&app)!!.calls==1&&model[1].read(&app)!!.calls==1,"Native peer request identity and typed model counters remain independent");
    uint survivor=1-first_close;
    for(uint order=0;order<2;order++){
        uint index=order==0?first_close:survivor;
        model[index].@update(&app;entity::Context{Model} context){Model value=context.read()!!;value.accept=true;context.set(value)!!;}!!;
        check(probe_post(f.probe,index,2)!=0,"A fresh actual owned native close request is queued after refusal");
        for(uint n=0;n<8;n++)pump(f,batch);
        check(model[index].read(&app)!!.calls==2&&probe_observed(f.probe,index)==4&&!probe_live(f.probe,index)&&drops[index]==1,"Acceptance retires only the selected HWND and drops its live capture exactly once");
        check(f.requests[index][1].window==f.requests[index][0].window&&f.requests[index][1].sequence==f.requests[index][0].sequence+1,"Fresh request preserves native identity and advances exact request sequence once");
        if(order==0){check(probe_live(f.probe,survivor)!=0&&!drops[survivor]&&model[survivor].read(&app)!!.calls==1&&f.desktop.windows.count==1,"Either peer survives with its live callback and untouched model");(void)f.desktop.draw()!!;}
    }
    check(!f.desktop.windows.count&&!gpu::device_contexts&&drops[0]==1&&drops[1]==1,"Both accepted closes retire native Host/GPU/capture owners exactly once");
    check(probe_finish(f.probe)!=0,"SDK observer retires only after both fixture HWNDs are destroyed");f.desktop.close()!!;views.close()!!;
    foreach(value:model)value.release()!!;models.close()!!;app.close()!!;current=null;
    io::printfn("NATIVE_HOST_CLOSE_CALLBACK order=%s: actual owned WM_CLOSE, hidden inactive HWNDs, typed denied/accepted callbacks outside WndProc, duplicate coalescing, exact request identities, peer survival, expired scopes and capture/GPU cleanup",first_close);
}
fn int main(){exercise(0);exercise(1);io::printn("NATIVE_HOST_CLOSE_CALLBACK passed: no foreign-window actions, user input, foreground activation or actual OS shutdown; no broad platform qualification");return 0;}
