// Native modal callbacks borrow an outer poll. Host/target retirement stays
// blocked; a checked private permit enables only update/read and CPU painting.
module gpui::desktop;
import gpui @public,ui::windows @public,platform::desktop @public,input,platform::wake @public;
alias modal_windows=module ui::windows;alias modal_driver=module platform::desktop;
struct HostModalInvocation @private {State* state;modal_windows::AnyWindowHandle window;bool active,running;}
fn bool modal_app_busy(gpui::App* app) @private=>app.active_scopes||app.reserved_creations||app.flushing||app.global_mutating||app.capture.active||
    (app.frames&&app.frames.delivering)||(app.current_windows&&app.current_windows.depth);
fn modal_driver::ModalPaint? host_modal_repaint(void* value,ModalTick tick) @private
{
    HostModalInvocation* invocation=value;State* state=invocation.state;gpui::App* app=state.windows.app;
    gpui::validate_app(app)!;
    if(!invocation.active||invocation.running||!state.busy||state.pending_poll||modal_app_busy(app))return{};
    modal_windows::Record* active=target(state,invocation.window)!;
    if(!active.desktop_busy||active.access!=modal_windows::Access.NONE||state.windows.mutating)return{};
    foreach(slot:state.windows.slots)if(slot.record&&slot.record.desktop.pending.present())return{};
    if(!tick.size.width||!tick.size.height)return{};
    bool due=app.needs_work()!||app.wait_ms(uint::max)! == 0;
    if(!due&&!tick.native_dirty&&!active.dirty&&!active.desktop.needs_present)return{};
    invocation.running=true;defer invocation.running=false;
    modal_windows::ModalAccess permit=modal_windows::begin_modal_access(invocation.window)!;defer modal_windows::end_modal_access(permit);
    modal_windows::modal_updates(permit,true)!;
    (void)app.flush()!;
    modal_windows::modal_updates(permit,false)!;
    if(active.remove_requested)return{.stop=true};
    (void)app.take_redraw()!;defer catch app.dirty=true;
    uint presented=0;bool active_presented=false;
    for(uint index=0;index<64;index++){
        modal_windows::Record* record=state.windows.slots[index].record;if(!record||!record.desktop.target)continue;
        modal_windows::AnyWindowHandle handle=handle_for(state,index);bool current=handle.id.equals(invocation.window.id);
        if(record.desktop_busy&&!current)continue;
        DpiSnapshot geometry=current_dpi(state,handle,current ? tick.size : record.desktop_size)!;
        (void)apply_dpi(state,handle,geometry)!;
        if(!geometry.device.width||!geometry.device.height)continue;
        // A cached positive native extent must not resume an explicit logical
        // pause. Match ordinary Host.draw: retain scene/callbacks until an
        // explicit resume or actual extent/density change updates the bounds.
        if(!record.bounds.width||!record.bounds.height)continue;
        if(current)modal_windows::modal_updates(permit,true)!;
        (void)modal_windows::accept_next_frame(handle)!;
        if(current)modal_windows::modal_updates(permit,false)!;
        if(record.remove_requested){if(current)return{.stop=true};handle.remove()!;continue;}
        if(current&&tick.native_dirty)record.desktop.needs_present=true;
        bool rendered=current ? modal_windows::render_modal(permit)! : handle.render()!;
        if(record.remove_requested){if(current)return{.stop=true};handle.remove()!;continue;}
        if(rendered)record.desktop.needs_present=true;
        if(record.desktop.needs_present){
            bool busy=record.desktop_busy;record.desktop_busy=true;defer record.desktop_busy=busy;
            if(record.desktop.driver.draw_scene(record.desktop.target,handle.quads()!,handle.text_pixels()!,handle.image_pixels()!,handle.image_pages()!)!){record.desktop.needs_present=false;presented++;if(current)active_presented=true;}
        }
        if(record.dirty||record.desktop.needs_present)app.dirty=true;
    }
    if(presented){
        modal_windows::modal_updates(permit,true)!;(void)gpui::deliver_frame_callbacks(app)!;modal_windows::modal_updates(permit,false)!;
    }
    return{active_presented,active.remove_requested};
}
fn ModalResult? poll_with_modal(State* state,modal_windows::AnyWindowHandle handle,input::Batch* output,bool wait,uint timeout,wake::Signal signal) @private
{
    modal_windows::Record* record=target(state,handle)!;
    if(!record.desktop_busy||!state.busy)return HOST_BUSY~;
    if(!record.desktop.driver.poll_repaint){bool alive=record.desktop.driver.poll(record.desktop.driver.user,record.desktop.target,output,wait,timeout,signal)!;return{.alive=alive,.captured=true};}
    HostModalInvocation invocation={.state=state,.window=handle,.active=true};defer invocation.active=false;
    return record.desktop.driver.poll_repaint(record.desktop.driver.user,record.desktop.target,output,wait,timeout,signal,&host_modal_repaint,&invocation);
}
