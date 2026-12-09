module platform::window;
import accessibility, platform::a11y_native @public, platform, gpui, libc;
alias native=module platform::a11y_native;
fn void? a11y_window(Window window) @private
{if(window.thread!=platform::thread_id())return gpui::WRONG_THREAD~;if(!window.state)return accessibility::CLOSED~;if(!native::verify_abi())return accessibility::PROVIDER_FAILED~;}
fn accessibility::ProviderStatus? accessibility_status(Window window)
{
    a11y_window(window)!;void* provider;native::Target target;ulong serial;
    int code=native::api.get(window.state,&provider,&target,&serial,0);if(code<=0)return accessibility::CLOSED~;
    if(!provider)return {.generation=target.generation,.demand_serial=serial};
    native::Status status;native::result(native::api.query(provider,&status))!;return native::decode_status(status);
}
fn accessibility::ProviderStatus? install_accessibility(Window window)
{
    a11y_window(window)!;void* provider;native::Target target;ulong serial;
    int code=native::api.get(window.state,&provider,&target,&serial,1);if(code<=0)return accessibility::CLOSED~;
    if(!provider){
        native::result(native::api.create(&target,null,&provider))!;if(!provider)return accessibility::PROVIDER_FAILED~;
        if(!native::api.attach(window.state,target.generation,provider,native::api.message,native::api.release)){
            (void)native::api.release(provider);return accessibility::PROVIDER_FAILED~;
        }
    }
    // Constructor/message/event work can retire the native provider. Reacquire
    // window authority instead of reusing a pointer across that work.
    return accessibility_status(window);
}
fn accessibility::ProviderStatus? publish_accessibility(Window window,accessibility::Snapshot* snapshot)
{
    a11y_window(window)!;native::Snapshot* packet=libc::malloc(native::Snapshot::size);if(!packet)return accessibility::CAPACITY~;defer libc::free(packet);
    native::encode(snapshot,packet)!;void* provider;native::Target target;ulong serial;
    int code=native::api.get(window.state,&provider,&target,&serial,1);if(code<=0)return accessibility::CLOSED~;
    if(provider){native::result(native::api.publish(provider,packet))!;}
    else{
        native::result(native::api.create(&target,packet,&provider))!;if(!provider)return accessibility::PROVIDER_FAILED~;
        if(!native::api.attach(window.state,target.generation,provider,native::api.message,native::api.release)){
            (void)native::api.release(provider);return accessibility::PROVIDER_FAILED~;
        }
    }
    // QueuedEvents.raise can synchronously pump NCDESTROY. The Rust call owns a
    // temporary reference only for that call; its old pointer must not be used
    // afterward. Reacquire the current checked window/provider (or closed state).
    return accessibility_status(window);
}
fn void? clear_accessibility(Window window)
{a11y_window(window)!;if(native::api.clear(window.state)<=0)return accessibility::CLOSED~;}
struct A11yDrain @private { native::Request[128] wire; accessibility::ActionRequest[128] copied; }
fn uint? drain_accessibility_actions(Window window,accessibility::ActionRequest[] output)
{
    a11y_window(window)!;void* provider;native::Target target;ulong serial;
    if(native::api.get(window.state,&provider,&target,&serial,0)<=0)return accessibility::CLOSED~;if(!provider)return 0;
    A11yDrain* staged=libc::malloc(A11yDrain::size);if(!staged)return accessibility::CAPACITY~;defer libc::free(staged);
    uint count=0;uint capacity=(uint)(output.len<128 ? output.len:128);
    native::result(native::api.drain(provider,&staged.wire[0],capacity,&count))!;if(count>capacity)return accessibility::PROVIDER_FAILED~;
    for(uint i=0;i<count;i++)staged.copied[i]=native::decode_request(&staged.wire[i])!;
    for(uint i=0;i<count;i++)output[i]=staged.copied[i];return count;
}
