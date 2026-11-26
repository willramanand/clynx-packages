// All Win32 pointer/callback ABI remains in this private platform boundary.
module platform::window;
import platform::services @public,platform::desktop @public,platform::windows::services @public;
alias svc=module platform::services;alias native=module platform::windows::services;
alias OpenPromptOwner=fn void*(void* window);
alias PromptOwnerCall=fn void(void* owner);
extern fn void* prompt_owner(void* window,OpenPromptOwner create,PromptOwnerCall cancel,PromptOwnerCall close) @cname("platform_window_prompt_owner");
extern fn void* create_prompt_owner(void* window) @cname("platform_services_prompt_owner");
extern fn void cancel_prompt_owner(void* owner) @cname("platform_services_prompt_owner_cancel");
extern fn void close_prompt_owner(void* owner) @cname("platform_services_prompt_owner_close");
extern fn void* start_prompt(void* owner,native::NativePrompt* request) @cname("platform_services_prompt_start");
extern fn int poll_native_prompt(void* request,int* selected) @cname("platform_services_prompt_poll");
extern fn void release_native_prompt(void* request) @cname("platform_services_prompt_release");
struct PendingPrompt @private {void* request;svc::PromptButton[svc::BUTTON_LIMIT] buttons;uint count;}
fn void release_prompt(void* value) @private
{PendingPrompt* pending=value;release_native_prompt(pending.request);mem::free(pending);}
fn bool? poll_prompt(void* value,svc::PromptSelection* output) @private
{
    PendingPrompt* pending=value;int selected;int status=poll_native_prompt(pending.request,&selected);
    if(!status)return false;
    if(status==2){*output={svc::DialogState.CANCELLED,0};return true;}
    if(status<0)return svc::NATIVE_FAILED~;
    foreach(i,button:pending.buttons[:pending.count]){
        int id=button.kind==svc::ButtonKind.OK?1:button.kind==svc::ButtonKind.CANCEL?2:-(int)i-1;
        if(id==selected){*output={svc::DialogState.ACCEPTED,(uint)i};return true;}
    }
    return svc::NATIVE_FAILED~;
}
fn platform::desktop::Prompt? prompt_async(Window window,svc::PromptOptions options,svc::PromptButton[] buttons)
{
    control_window_ok(window)!;
    void* owner=prompt_owner(window.state,&create_prompt_owner,&cancel_prompt_owner,&close_prompt_owner);
    if(!owner)return svc::NATIVE_FAILED~;
    ushort[svc::MESSAGE_LIMIT+1] message,detail;ushort[svc::BUTTON_LIMIT][svc::LABEL_LIMIT+1] labels;
    native::NativeButton[svc::BUTTON_LIMIT] entries;
    native::wide(options.message.value()!,message[..])!;native::wide(options.detail.value()!,detail[..])!;
    foreach(i,button:buttons){native::wide(button.label.value()!,labels[i][..])!;entries[i]={(uint)button.kind,&labels[i][0]};}
    native::NativePrompt request={(uint)options.level,(uint)buttons.len,&message[0],options.detail.length?&detail[0]:null,&entries[0],null};
    PendingPrompt* pending=mem::new(PendingPrompt);defer catch mem::free(pending);
    pending.request=start_prompt(owner,&request);if(!pending.request)return svc::NATIVE_FAILED~;
    pending.count=(uint)buttons.len;foreach(i,button:buttons)pending.buttons[i]=button;
    return{pending,&poll_prompt,&release_prompt};
}
