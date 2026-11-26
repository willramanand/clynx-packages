module platform::windows::raw;
struct BackgroundPacket {uint abi,configured,requested,available,accepted;}
extern fn int background_set(NativeWindow* window,uint mode,BackgroundPacket* output) @cname("platform_window_background_set");
extern fn int background_query(NativeWindow* window,BackgroundPacket* output) @cname("platform_window_background_query");
extern fn uint background_fact(uint index) @cname("platform_window_background_fact");
fn bool verify_background_abi()
{uint[5] values={1,(uint)BackgroundPacket::size,(uint)$reflect(BackgroundPacket.requested).offset,(uint)$reflect(BackgroundPacket.accepted).offset,4};foreach(i,value:values)if(background_fact((uint)i)!=value)return false;return true;}

module platform::window;
import platform::windows::raw @public,platform::windowing;
fn windowing::BackgroundStatus? decode_background(raw::BackgroundPacket value) @private
{
    if(value.abi!=1||value.requested>4||value.configured>1||value.available>1||value.accepted>1)return windowing::INVALID_STATE~;
    windowing::BackgroundStatus result={.requested=(windowing::BackgroundAppearance)value.requested,.configured=(bool)value.configured,.available=(bool)value.available,.accepted=(bool)value.accepted};
    if(!result.valid())return windowing::INVALID_STATE~;return result;
}
fn windowing::BackgroundStatus? set_background_appearance(Window window,windowing::BackgroundAppearance appearance)
{
    control_window_ok(window)!;if((uint)appearance>4)return windowing::INVALID_OPTIONS~;if(!raw::verify_background_abi())return WINDOW_FAILED~;
    raw::BackgroundPacket packet;control_result(raw::background_set(window.state,(uint)appearance,&packet))!;return decode_background(packet);
}
fn windowing::BackgroundStatus? background_appearance(Window window)
{
    control_window_ok(window)!;if(!raw::verify_background_abi())return WINDOW_FAILED~;
    raw::BackgroundPacket packet;control_result(raw::background_query(window.state,&packet))!;return decode_background(packet);
}
