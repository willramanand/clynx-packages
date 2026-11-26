module platform::cursor;
import platform::windows::cursor @public,platform;
alias native_cursor=module platform::windows::cursor;
fn void? hide_native() @private
{if(!native_cursor::verify())return INVALID_STATE~;if(native_cursor::api.hide()!=1)return PLATFORM_FAILED~;}
fn bool? visible_native() @private
{if(!native_cursor::verify())return INVALID_STATE~;uint value;int status=native_cursor::api.visible(&value);if(status!=1)return PLATFORM_FAILED~;if(value>1)return INVALID_STATE~;return(bool)value;}
fn Service system()=>{&hide_native,&visible_native,platform::thread_id()};
