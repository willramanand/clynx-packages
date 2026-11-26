// Private Windows App facade seam over native/app_facade.h (pinned GPUI
// Windows platform.rs, f0d896f2c18a543335eb155f729d36b624695591, Zed
// Industries, Apache-2.0). C3 validates every string before it crosses here.
module platform::application;
extern fn int native_restart(char* path,uint path_length,char* arguments,uint arguments_length) @cname("platform_app_restart") @private;
extern fn int native_layout_query(RawLayout* output) @cname("platform_keyboard_layout_query") @private;
extern fn ulong native_layout_serial() @cname("platform_keyboard_layout_serial") @private;
extern fn int native_auto_hide() @cname("platform_auto_hide_scrollbars") @private;
extern fn int native_packaged() @cname("platform_has_package_identity") @private;
extern fn int native_identity(char* identifier,uint length) @cname("platform_set_app_user_model_id") @private;
extern fn void* native_idle_open(char* reason,uint length) @cname("platform_idle_sleep_open") @private;
extern fn void native_idle_close(void* request) @cname("platform_idle_sleep_close") @private;
extern fn void native_beep() @cname("platform_message_beep") @private;
extern fn int native_toast_open(int packaged,char* identifier,uint identifier_length,char* name,uint name_length) @cname("platform_toast_open") @private;
extern fn void* native_toast_show(char* xml,uint length,char* tag) @cname("platform_toast_show") @private;
extern fn int native_toast_hide(void* toast) @cname("platform_toast_hide") @private;
extern fn void native_toast_release(void* toast) @cname("platform_toast_release") @private;
extern fn int native_response_count() @cname("platform_toast_response_count") @private;
extern fn int native_response_next(RawResponse* output) @cname("platform_toast_response_next") @private;
extern fn void* native_jump_begin(RawRemoved* output) @cname("platform_jump_list_begin") @private;
extern fn int native_jump_commit(void* list,JumpLink* recent,uint recent_count,JumpLink* tasks,uint task_count) @cname("platform_jump_list_commit") @private;
extern fn void native_jump_abort(void* list) @cname("platform_jump_list_abort") @private;
extern fn void native_facade_shutdown() @cname("platform_app_facade_shutdown") @private;
extern fn uint native_facade_fact(uint field) @cname("platform_app_facade_fact") @private;
extern fn int native_power_mode(void* source) @cname("platform_power_mode") @private;

fn void? win_restart(String path,String arguments) @private
{
    int result=native_restart(path.ptr,(uint)path.len,arguments.ptr,(uint)arguments.len);
    if (result==0) return INVALID_ARGUMENT~;
    if (result<0) return PLATFORM_FAILED~;
}
fn bool win_packaged() @private => native_packaged()==1;
fn void? win_identity(String identifier) @private
{
    int result=native_identity(identifier.ptr,(uint)identifier.len);
    if (result==0) return INVALID_ARGUMENT~;
    if (result<0) return PLATFORM_FAILED~;
}
fn void*? win_idle_open(String reason) @private
{
    void* request=native_idle_open(reason.ptr,(uint)reason.len);
    if (!request) return PLATFORM_FAILED~;
    return request;
}
fn void? win_toast_open(bool packaged,String identifier,String name) @private
{
    int result=native_toast_open(packaged?1:0,identifier.ptr,(uint)identifier.len,name.ptr,(uint)name.len);
    if (result==0) return INVALID_ARGUMENT~;
    if (result<0) return PLATFORM_FAILED~;
}
fn void*? win_toast_show(String xml,String tag) @private
{
    if (tag.len!=16) return INVALID_ARGUMENT~;
    void* toast=native_toast_show(xml.ptr,(uint)xml.len,tag.ptr);
    if (!toast) return PLATFORM_FAILED~;
    return toast;
}
fn void? win_toast_hide(void* toast) @private { if (native_toast_hide(toast)<0) return PLATFORM_FAILED~; }
fn uint? win_response_count() @private
{
    int count=native_response_count();
    if (count==-1) return EVENT_QUEUE_FULL~;
    if (count<0) return UNAVAILABLE~;
    return (uint)count;
}
fn void? win_response_next(RawResponse* output) @private { if (native_response_next(output)!=1) return UNAVAILABLE~; }
fn void*? win_jump_begin(RawRemoved* output) @private
{
    void* list=native_jump_begin(output);
    if (!list) return PLATFORM_FAILED~;
    return list;
}
fn void? win_jump_commit(void* list,JumpLink[] recent,JumpLink[] tasks) @private
{
    if (native_jump_commit(list,recent.ptr,(uint)recent.len,tasks.ptr,(uint)tasks.len)!=1) return PLATFORM_FAILED~;
}
fn PowerMode? win_power_mode(void* source) @private
{
    int mode=native_power_mode(source);
    if (mode<0) return UNAVAILABLE~;
    return mode?PowerMode.LOW_POWER:PowerMode.HIGH_POWER;
}
fn FacadeDriver system_facade_driver() @private => {
    &win_restart,&native_layout_query,&native_layout_serial,&native_auto_hide,
    &win_packaged,&win_identity,&win_idle_open,&native_idle_close,&native_beep,
    &win_toast_open,&win_toast_show,&win_toast_hide,&native_toast_release,
    &win_response_count,&win_response_next,
    &win_jump_begin,&win_jump_commit,&native_jump_abort,&native_facade_shutdown,&win_power_mode };
// Private packet layout must match native/app_facade.h exactly.
fn bool facade_abi_ok() @private
{
    uint[15] expected={1,(uint)RawLayout::size,(uint)$reflect(RawLayout.id_length).offset,(uint)$reflect(RawLayout.name).offset,(uint)$reflect(RawLayout.name_length).offset,
        (uint)RawResponse::size,(uint)$reflect(RawResponse.length).offset,(uint)$reflect(RawResponse.units).offset,
        (uint)JumpLink::size,(uint)$reflect(JumpLink.description).offset,(uint)$reflect(JumpLink.title).offset,(uint)$reflect(JumpLink.folder_icon).offset,
        (uint)RawRemoved::size,(uint)$reflect(RawRemoved.lengths).offset,(uint)$reflect(RawRemoved.units).offset};
    foreach (i,value : expected) if (native_facade_fact((uint)i)!=value) return false;
    return native_facade_fact((uint)expected.len)==uint::max;
}
