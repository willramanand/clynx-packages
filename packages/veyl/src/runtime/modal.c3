// Standalone Renderer integration, separate from retained Host's automatic path.
// The payload borrows the synchronous poll duration; callback slices borrow the
// immediate draw. Only a successful actual present delivers frame callbacks.
module gpui::desktop::modal <Payload>;
import gpui @public,gpui::desktop @public,gpu @public,platform::desktop @public,platform::windowing,input,platform::wake @public;
alias parent=module gpui::desktop;alias driver=module platform::desktop;
alias PrepareFn=fn parent::ModalScene?(Payload* payload,gpui::App* app,windowing::State window,bool native_dirty);
struct Invocation @private {Payload* payload;gpui::App* app;gpu::RendererOwner renderer;PrepareFn prepare;bool running;}
fn driver::ModalPaint? repaint(void* value,parent::ModalTick tick) @private
{
    Invocation* invocation=value;gpui::App* app=invocation.app;
    gpui::validate_app(app)!;
    if(invocation.running||parent::modal_app_busy(app))return{};
    if(!tick.native_dirty&&!app.needs_work()!&&app.wait_ms(uint::max)! != 0)return{};
    invocation.running=true;defer invocation.running=false;
    (void)app.flush()!;
    windowing::State window=gpu::window_state(invocation.renderer)!;
    if(!window.visible||window.minimized||!window.bounds.width||!window.bounds.height)return{};
    parent::ModalScene scene=invocation.prepare(invocation.payload,app,window,tick.native_dirty)!;
    if(!scene.ready)return{};
    bool presented=gpu::draw(invocation.renderer,scene.quads,scene.text,scene.images,scene.image_pages)!;
    if(presented)(void)gpui::deliver_frame_callbacks(app)!;
    return{presented,false};
}
fn parent::ModalResult? poll(gpui::App* app,gpu::RendererOwner renderer,input::Batch* output,Payload* payload,PrepareFn prepare,bool wait=true,uint timeout_ms=uint::max)
{
    gpui::validate_app(app)!;
    if(!output||!payload||!prepare)return gpui::INVALID_CALLBACK~;
    if(parent::modal_app_busy(app))return parent::MODAL_BUSY~;
    gpu::RendererOwner pin=renderer.clone()!;defer pin.release()!!;
    Invocation invocation={.payload=payload,.app=app,.renderer=pin,.prepare=prepare};wake::Signal signal;
    if(app.background)signal=app.background.signal;
    return gpu::poll_modal_signal(pin,output,wait,timeout_ms,signal,&repaint,&invocation);
}
