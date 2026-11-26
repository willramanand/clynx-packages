// Native value-codec/service checks only: all hide/read operations intercepted.
module native_cursor_visibility_checks;
import platform::cursor,platform::windows::cursor @public,element_cursor_checks,platform,std::io;
alias cur=module platform::cursor;alias native=module platform::windows::cursor;alias checks=module element_cursor_checks;
uint hides,reads;uint visible=1;int status=1;bool bad_abi;
fn int hide(){hides++;visible=0;return status;}
fn int read(uint* output){reads++;*output=visible;return status;}
fn uint fact(uint index)=>bad_abi&&index==0?2:native::fact(index);
fn void run()
{
    native::Api original=native::api;defer native::api=original;native::api={&hide,&read,&fact};cur::Service service=cur::system();
    checks::check(service.is_visible()!!,"Actual private ABI facts validate native visibility value codec");service.hide_until_mouse_moves()!!;checks::check(!service.is_visible()!!&&hides==1,"Copied native service uses requested flag without project window ownership");
    visible=2;checks::check(checks::@fault_is(service.is_visible(),cur::INVALID_STATE),"Malformed native bool rejects before copied return");visible=1;bad_abi=true;uint calls=reads;checks::check(checks::@fault_is(service.is_visible(),cur::INVALID_STATE)&&reads==calls,"Wrong ABI rejects before native read");bad_abi=false;
    status=0;checks::check(checks::@fault_is(service.is_visible(),cur::PLATFORM_FAILED)&&checks::@fault_is(service.hide_until_mouse_moves(),cur::PLATFORM_FAILED),"Native callback failure stays checked");status=1;service.thread++;calls=hides;checks::check(checks::@fault_is(service.hide_until_mouse_moves(),cur::WRONG_THREAD)&&hides==calls,"Native service creation-thread guard remains optimized runtime policy");
    io::printn("Native cursor service passed: private ABI/bool/failure admission and copied thread-checked service; fake callbacks, no cursor/window/input operation");
}
