module platform::windows::raw @private;
struct ModalPacket {uint abi,width,height,dpi,flags;ulong revision;}
alias ModalCall=fn int(void* context,ModalPacket* packet);
alias ModalPollFn=fn int(NativeWindow* window,int wait,uint timeout,void* signal,Input* output,ModalCall call,void* context,uint* modal_error);
alias ModalFactFn=fn uint(uint field);
extern fn int poll_modal(NativeWindow* window,int wait,uint timeout,void* signal,Input* output,ModalCall call,void* context,uint* modal_error) @cname("platform_window_poll_modal");
extern fn uint modal_fact(uint field) @cname("platform_window_modal_fact");
struct ModalNativeApi {ModalPollFn poll;ModalFactFn fact;}
ModalNativeApi modal_native={&poll_modal,&modal_fact};
fn bool verify_modal_abi()
{
    uint[4] expected={1,(uint)ModalPacket::size,(uint)$reflect(ModalPacket.revision).offset,16};
    if(!modal_native.poll||!modal_native.fact)return false;
    foreach(i,value:expected)if(modal_native.fact((uint)i)!=value)return false;return true;
}
