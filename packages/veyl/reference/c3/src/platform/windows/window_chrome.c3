module platform::window;
import platform::windowing,platform::windows::raw @public;
alias ch=module platform::windowing;
alias chrome_raw=module platform::windows::raw;
fn void? chrome_result(int status) @private
{if(status==-2)return ch::STALE_CHROME~;if(status==-3)return ch::UNAVAILABLE~;control_result(status)!;}
fn void? set_chrome(Window window,ch::ChromeLayout layout)
{
    control_window_ok(window)!;layout=layout.canonical()!;if(!chrome_raw::verify_chrome_abi())return WINDOW_FAILED~;
    chrome_raw::ChromeLayoutPacket packet={.abi=1,.width=layout.width,.height=layout.height,.dpi=layout.dpi,.count=layout.count};
    for(uint i=0;i<layout.count;i++)
    {ch::ChromeRegion region=layout.regions[i];packet.regions[i]={region.bounds.x,region.bounds.y,region.bounds.width,region.bounds.height,(uint)region.hit};}
    chrome_result(chrome_raw::chrome_set(window.state,&packet))!;
}
fn ch::ChromeStatus? decode_chrome(chrome_raw::ChromeStatusPacket packet) @private
{
    if(packet.abi!=1||packet.mode>1||packet.hover>4||packet.pressed>4||packet.ready>1)return ch::INVALID_STATE~;
    ch::ChromeStatus result={(ch::ChromeMode)packet.mode,(ch::ChromeHit)packet.hover,(ch::ChromeHit)packet.pressed,(bool)packet.ready,packet.width,packet.height,packet.dpi,packet.count};
    if(!result.valid())return ch::INVALID_STATE~;return result;
}
fn ch::ChromeStatus? chrome_status(Window window)
{
    control_window_ok(window)!;if(!chrome_raw::verify_chrome_abi())return WINDOW_FAILED~;
    chrome_raw::ChromeStatusPacket packet;chrome_result(chrome_raw::chrome_query(window.state,&packet))!;return decode_chrome(packet);
}
fn ch::FrameAccepted? decode_frame_accepted(uint bits) @private
{if(bits&~31U)return ch::INVALID_STATE~;return {(bits&1)!=0,(bits&2)!=0,(bits&4)!=0,(bits&8)!=0,(bits&16)!=0};}
fn chrome_raw::FramePacket frame_packet(ch::FrameAppearance value) @private
{return {1,(uint)value.dark,(uint)value.corners,(uint)value.border.mode,value.border.rgb,(uint)value.caption.mode,value.caption.rgb,(uint)value.text.mode,value.text.rgb};}
fn ch::FrameAccepted? set_frame_appearance(Window window,ch::FrameAppearance appearance)
{
    control_window_ok(window)!;appearance=appearance.canonical()!;if(!chrome_raw::verify_chrome_abi())return WINDOW_FAILED~;
    chrome_raw::FramePacket packet=frame_packet(appearance);uint accepted;
    chrome_result(chrome_raw::frame_set(window.state,&packet,&accepted))!;return decode_frame_accepted(accepted);
}
fn ch::FrameAppearanceStatus? decode_frame(chrome_raw::FrameStatusPacket packet) @private
{
    chrome_raw::FramePacket value=packet.requested;
    if(packet.abi!=1||packet.configured>1||value.abi!=1||value.dark>1||value.corners>3||value.border_mode>2||value.caption_mode>2||value.text_mode>2)return ch::INVALID_STATE~;
    ch::FrameAppearanceStatus result={.requested={(bool)value.dark,(ch::CornerStyle)value.corners,
        {(ch::FrameColorMode)value.border_mode,value.border_rgb},{(ch::FrameColorMode)value.caption_mode,value.caption_rgb},{(ch::FrameColorMode)value.text_mode,value.text_rgb}},
        .accepted=decode_frame_accepted(packet.accepted)!, .configured=(bool)packet.configured};
    if(!result.valid())return ch::INVALID_STATE~;return result;
}
fn ch::FrameAppearanceStatus? frame_appearance(Window window)
{
    control_window_ok(window)!;if(!chrome_raw::verify_chrome_abi())return WINDOW_FAILED~;
    chrome_raw::FrameStatusPacket packet;chrome_result(chrome_raw::frame_query(window.state,&packet))!;return decode_frame(packet);
}
