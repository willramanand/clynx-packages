// Private bridge pins one explicit renderer lease for this poll only. Native
// stores a borrowed stack invocation and clears it before every return/close.
module gpu;
import gpui::desktop,input,platform::desktop @public,platform::window @public,platform::windows::raw @public,platform::wake @public;
alias modal_desktop=module gpui::desktop;alias modal_backend=module platform::desktop;
alias modal_window=module platform::window;alias modal_raw=module platform::windows::raw;
struct ModalInvocation @private {State* state;modal_backend::ModalRepaintFn repaint;void* context;fault error;bool running;}
fn int modal_tick(void* value,modal_raw::ModalPacket* packet) @private
{
    ModalInvocation* invocation=value;
    if(invocation.running)return 0;
    if(!packet||packet.abi!=1||packet.width>16384||packet.height>16384||!packet.dpi||packet.dpi>9600||packet.flags>1||!packet.revision){invocation.error=INVALID_SCENE;return -1;}
    invocation.running=true;defer invocation.running=false;
    modal_desktop::ModalTick tick={{packet.width,packet.height},packet.dpi,packet.flags!=0};
    // Actual private draw performs its own fresh extent query before configure.
    invocation.state.input=tick.size;
    modal_backend::ModalPaint? result=invocation.repaint(invocation.context,tick);
    if(catch error=result){invocation.error=error;return -1;}
    modal_backend::ModalPaint paint=result;return paint.stop ? 3 : (paint.presented ? 1 : 0);
}
fn modal_desktop::ModalResult? poll_modal_signal(RendererOwner owner,input::Batch* output,bool wait,uint timeout,wake::Signal signal,modal_backend::ModalRepaintFn repaint,void* context) @private
{
    State* state=state_for(owner)!;if(!output||!repaint||!context)return INVALID_SCENE~;
    if(state.modal_polling)return modal_desktop::MODAL_BUSY~;
    RendererOwner pin=owner.clone()!;defer pin.release()!!;
    state.modal_polling=true;defer state.modal_polling=false;
    ModalInvocation invocation={.state=state,.repaint=repaint,.context=context};
    modal_desktop::ModalResult result=modal_window::poll_modal(state.window,output,wait,timeout,signal,&modal_tick,&invocation)!;
    if(invocation.error)result.repaint_error=invocation.error;
    if(result.captured){state.input=output.size;mark_preferences(state,output);}return result;
}
