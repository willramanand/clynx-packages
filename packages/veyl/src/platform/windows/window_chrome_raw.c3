// Private native packet facts. Public callers use copied windowing values.
module platform::windows::raw @private;
struct ChromeRegionPacket { float x,y,width,height;uint hit; }
struct ChromeLayoutPacket { uint abi,width,height,dpi,count;ChromeRegionPacket[32] regions; }
struct ChromeStatusPacket { uint abi,mode,hover,pressed,ready,width,height,dpi,count; }
struct FramePacket { uint abi,dark,corners,border_mode,border_rgb,caption_mode,caption_rgb,text_mode,text_rgb; }
struct FrameStatusPacket { uint abi,configured;FramePacket requested;uint accepted; }
extern fn int chrome_set(NativeWindow* window,ChromeLayoutPacket* layout) @cname("platform_window_chrome_set");
extern fn int chrome_query(NativeWindow* window,ChromeStatusPacket* output) @cname("platform_window_chrome_query");
extern fn int frame_set(NativeWindow* window,FramePacket* appearance,uint* accepted) @cname("platform_window_frame_set");
extern fn int frame_query(NativeWindow* window,FrameStatusPacket* output) @cname("platform_window_frame_query");
extern fn uint chrome_fact(uint field) @cname("platform_window_chrome_fact");
fn bool verify_chrome_abi()
{
    uint[10] expected={1,(uint)ChromeRegionPacket::size,(uint)ChromeLayoutPacket::size,(uint)ChromeStatusPacket::size,
        (uint)FramePacket::size,(uint)FrameStatusPacket::size,(uint)$reflect(ChromeRegionPacket.hit).offset,
        (uint)$reflect(ChromeLayoutPacket.regions).offset,(uint)$reflect(FrameStatusPacket.accepted).offset,32};
    foreach(i,value:expected)if(chrome_fact((uint)i)!=value)return false;return true;
}
