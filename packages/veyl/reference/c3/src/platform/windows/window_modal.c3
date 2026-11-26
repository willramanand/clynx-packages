module platform::window;
import input,platform::wake @public,platform::windows::raw @public,gpui::desktop;
alias modal_raw=module platform::windows::raw;
// Native callbacks are revoked before this synchronous call returns, including
// close and error paths. A callback fault does not suppress the captured batch.
fn gpui::desktop::ModalResult? poll_modal(Window window,input::Batch* output,bool wait,uint timeout,wake::Signal signal,modal_raw::ModalCall call,void* context)
{
    control_window_ok(window)!;
    if(!output||!call||!context||!modal_raw::verify_modal_abi())return WINDOW_FAILED~;
    modal_raw::Input* packet=mem::new(modal_raw::Input);defer mem::free(packet);uint modal_error;
    int status=modal_raw::modal_native.poll(window.state,(int)wait,timeout,signal.state,packet,call,context,&modal_error);
    if(status==-5)return gpui::desktop::MODAL_BUSY~;
    if(status==-3)return input::KEY_PENDING~;if(status==-1)return input::OVERFLOW~;if(status<0)return input::PLATFORM_ERROR~;
    modal_raw::normalize(packet,output)!;
    fault error;if(modal_error==1){error=gpui::desktop::MODAL_TIMER_FAILED;}else if(modal_error){error=gpui::desktop::MODAL_REPAINT_FAILED;}
    return{status!=0,true,error};
}
