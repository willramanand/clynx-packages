module platform::window;
import platform::windows::raw @public,platform::windowing;
alias drop_raw=module platform::windows::raw;
fn windowing::FileDropStatus? decode_file_drop(drop_raw::FileDropStatus value) @private
{
    if(value.abi!=1||value.enabled>1||!value.window||value.error>4||value.reserved)return windowing::INVALID_STATE~;
    return{(bool)value.enabled,value.window,value.session,(windowing::FileDropError)value.error};
}
fn void? file_drop_result(int result) @private
{if(result==-2)return windowing::DROP_APARTMENT_MISMATCH~;if(result<0)return windowing::DROP_FAILED~;if(!result)return windowing::WINDOW_CLOSED~;}
fn windowing::FileDropStatus? enable_file_drops(Window window,bool enabled)
{
    control_window_ok(window)!;if(!drop_raw::verify_file_drop_abi())return WINDOW_FAILED~;
    drop_raw::FileDropStatus native;file_drop_result(drop_raw::file_drop_api.enable(window.state,(uint)enabled,&native))!;return decode_file_drop(native);
}
fn windowing::FileDropStatus? file_drop_status(Window window)
{
    control_window_ok(window)!;if(!drop_raw::verify_file_drop_abi())return WINDOW_FAILED~;
    drop_raw::FileDropStatus native;file_drop_result(drop_raw::file_drop_api.query(window.state,&native))!;return decode_file_drop(native);
}
