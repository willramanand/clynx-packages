module background_pixels;
import gpu @public,platform::windowing,render::color,std::io,libc;
fn void check(bool value,String message){if(!value){io::eprintfn("BACKGROUND PIXELS FAILED: %s",message);libc::exit(1);}}
fn void? run(gpu::PixelBackend selected={})
{
    gpu::Offscreen device;gpu::open_offscreen_backend(&device,4,4,selected)!;defer device.close()!!;char[64] bytes;
    windowing::BackgroundAppearance[5] modes={windowing::BackgroundAppearance.OPAQUE,windowing::BackgroundAppearance.TRANSPARENT,windowing::BackgroundAppearance.BLURRED,windowing::BackgroundAppearance.MICA,windowing::BackgroundAppearance.MICA_ALT};
    foreach(mode:modes)
    {
        device.capture_background(mode,{},bytes[..])!;char expected=mode==windowing::BackgroundAppearance.OPAQUE?255:0;
        foreach(value:bytes)check(value==expected,"All RGBA channels follow actual native background clear policy");
    }
    gpu::Quad[1] quads={{.x=0,.y=0,.width=4,.height=4,.r=1,.a=0.5f,.shape_width=4,.shape_height=4}};
    device.capture_background(windowing::BackgroundAppearance.TRANSPARENT,quads[..],bytes[..])!;
    for(uint pixel=0;pixel<16;pixel++)
    {check(bytes[pixel*4]>=187&&bytes[pixel*4]<=189&&bytes[pixel*4+1]==0&&bytes[pixel*4+2]==0&&bytes[pixel*4+3]>=127&&bytes[pixel*4+3]<=129,"Transparent target stores premultiplied color/alpha through production blend path");}
    io::printn("Background GPU pixels passed: five clear modes and premultiplied RGBA blend, six offscreen frames; no window or compositor");
}
fn int main() @if(!$defined(gpu::BACKEND_PIXEL_MATRIX)){if(catch error=run()){io::eprintfn("Background pixels fault: %s",error);return 1;}return 0;}
