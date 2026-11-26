// Independent synthetic unequal-channel oracle; no native glyph/atlas dependency.
// Correction equation/table adapted from GPUI (Zed Industries, Apache-2.0)
// and Microsoft Terminal (Copyright Microsoft Corporation, MIT).
module subpixel_pixel_check;
import gpu @public, wgpu::raw @public, image, text, render::color, std::math, std::io, libc;
wgpu::raw::WGPUBackendType selected_backend;
fn void check(bool value,String message)
{if (!value) {io::eprintfn("SUBPIXEL V280 FAILED: %s",message);libc::exit(1);}}
fn float decode(float encoded)
{return encoded<=0.04045f ? encoded/12.92f : math::pow((encoded+0.055f)/1.055f,2.4f);}
fn float encode(float linear)
{return linear<=0.0031308f ? linear*12.92f : 1.055f*math::pow(linear,1.0f/2.4f)-0.055f;}
fn void pixel(char[] bytes,color::Linear expected)
{
    float[4] channels={encode(expected.r),encode(expected.g),encode(expected.b),expected.a};
    foreach (i,value:channels)
    {
        int expected_byte=(int)math::round(math::clamp(value,0.0f,1.0f)*255);
        if (math::abs((int)bytes[i]-expected_byte)>2) io::eprintfn("Channel %d actual %d expected %d",i,bytes[i],expected_byte);
        check(math::abs((int)bytes[i]-expected_byte)<=2,"Independent per-channel blend matches attachment bytes");
    }
}
fn color::Linear oracle(color::Linear background,color::Linear ink,char[3] source,text::SubpixelSettings settings)
{
    // Independent scalar expansion of pinned HLSL; no production shader helpers.
    float[3] encoded={encode(ink.r),encode(ink.g),encode(ink.b)};
    float luminance=0.30f*encoded[0]+0.59f*encoded[1]+0.11f*encoded[2];
    float k=settings.contrast*math::clamp(3-4*luminance,0.0f,1.0f);
    float[3] foreground={ink.r,ink.g,ink.b};float[3] dest={background.r,background.g,background.b};
    foreach (i,c:foreground)
    {
        uint j=settings.bgr ? 2-(uint)i : (uint)i;
        float a=source[j]/255.0f;
        a=a*(1+k)/(1+a*k);
        float g=((settings.gamma_ratios[0]*encoded[i]+settings.gamma_ratios[1])*a+settings.gamma_ratios[2]*encoded[i]+settings.gamma_ratios[3]);
        float coverage=ink.a*(a+a*(1-a)*g);
        dest[i]=c*coverage+dest[i]*(1-coverage);
    }
    return {dest[0],dest[1],dest[2],background.a};
}
fn gpu::Quad quad(color::Linear ink,text::SubpixelSettings settings)
{return {.width=1,.height=1,.r=ink.r,.g=ink.g,.b=ink.b,.a=ink.a,.uw=1,.vh=1,.image_mode=7,.color1_r=settings.gamma_ratios[0],.color1_g=settings.gamma_ratios[1],.color1_b=settings.gamma_ratios[2],.color1_a=settings.gamma_ratios[3],.gradient_x=settings.contrast,.gradient_y=settings.bgr ? 1 : 0};}
fn void? run()
{
    char[] atlas=mem::new_array(char,image::WIDTH*image::HEIGHT*image::CHANNELS);defer mem::free(atlas);
    char[3] coverage={32,117,221};atlas[0]=coverage[0];atlas[1]=coverage[1];atlas[2]=coverage[2];atlas[3]=0;
    char[4] bytes;
    gpu::Offscreen unavailable;gpu::open_offscreen_backend(&unavailable,1,1,{.backend=selected_backend,.disable_subpixel=true})!;
    defer unavailable.close()!!;
    check(!unavailable.supports_subpixel()!,"Forced feature-disabled device exposes checked fallback policy");
    gpu::Quad[1] quads={quad({0.2f,0.7f,0.4f,1},text::subpixel_settings())};
    if (try unavailable.capture(quads[..],bytes[..],{},atlas)) check(false,"Unsupported mode7 is rejected");
    quads[0]={.width=1,.height=1,.r=0.4f,.g=0.4f,.b=0.4f,.a=0.5f};
    unavailable.capture(quads[..],bytes[..])!;pixel(bytes[..],{0.2f,0.2f,0.2f,1});
    gpu::Offscreen device;gpu::open_offscreen_backend(&device,1,1,{.backend=selected_backend})!;defer device.close()!!;
    if (!device.supports_subpixel()!) {io::printn("Subpixel adapter unavailable: forced-disabled policy passed; hardware checks skipped");return;}
    color::Linear background={0.14f,0.35f,0.62f,0.43f};
    color::Linear ink={0.16f,0.71f,0.33f,0.58f};
    text::SubpixelSettings settings=text::subpixel_settings(1,0);
    quads[0]=quad(ink,settings);device.capture(quads[..],bytes[..],{},atlas,background)!;
    pixel(bytes[..],oracle(background,ink,coverage,settings));
    check(bytes[3]==110,"Subpixel RGB-only writes preserve target alpha");
    // Literal pinned gamma1.8 coefficients; independent from production settings.
    settings={.gamma_ratios={0.1469f*(65536.0f/65025),-0.8911f*(256.0f/255),1.4644f*(65536.0f/65025),-0.3234f*(256.0f/255)},.contrast=1.7f,.bgr=true};
    quads[0]=quad(ink,settings);device.capture(quads[..],bytes[..],{},atlas,background)!;
    pixel(bytes[..],oracle(background,ink,coverage,settings));
    // V293 literal encoded-domain anchors. Former all-linear helper gives
    // midtone G188 and saturated B196; brightness-only encoding gives B196.
    // Existing two-code GPU tolerance remains unchanged.
    check(math::abs((int)bytes[1]-185)<=2,"V293 midtone nonidentity gamma/contrast encoded anchor");
    io::printfn("V293 midtone encoded correction RGBA=%d,%d,%d,%d ideal=108,185,201,110",bytes[0],bytes[1],bytes[2],bytes[3]);
    color::Linear saturated={0.82f,0.025f,0.12f,0.67f};
    quads[0]=quad(saturated,settings);device.capture(quads[..],bytes[..],{},atlas,background)!;
    pixel(bytes[..],oracle(background,saturated,coverage,settings));
    check(math::abs((int)bytes[0]-200)<=2 && math::abs((int)bytes[1]-132)<=2 && math::abs((int)bytes[2]-192)<=2 && bytes[3]==110,"V293 saturated encoded gamma anchor and preserved alpha");
    io::printfn("V293 saturated encoded correction RGBA=%d,%d,%d,%d ideal=200,132,192,110",bytes[0],bytes[1],bytes[2],bytes[3]);
    // Every switch shares the same pixel so regrouping modes changes the result.
    color::Linear middle={0.8f,0.1f,0.25f,0.36f};
    gpu::Quad[3] ordered={quad(ink,settings),{.width=1,.height=1,.r=middle.r,.g=middle.g,.b=middle.b,.a=middle.a},quad({0.9f,0.2f,0.5f,0.75f},text::subpixel_settings(1,0))};
    color::Linear result=oracle(background,ink,coverage,settings);
    result={middle.r*middle.a+result.r*(1-middle.a),middle.g*middle.a+result.g*(1-middle.a),middle.b*middle.a+result.b*(1-middle.a),middle.a+result.a*(1-middle.a)};
    result=oracle(result,{0.9f,0.2f,0.5f,0.75f},coverage,text::subpixel_settings(1,0));
    device.capture(ordered[..],bytes[..],{},atlas,background)!;pixel(bytes[..],result);
    // The same uploaded allocation still exposes the ordinary sRGB image view.
    atlas[4]=32;atlas[5]=117;atlas[6]=221;atlas[7]=255;
    gpu::Quad[1] image_quad={{.width=1,.height=1,.r=1,.g=1,.b=1,.a=1,.u=1,.uw=1,.vh=1,.image_mode=1}};
    device.capture(image_quad[..],bytes[..],{},atlas,background)!;
    pixel(bytes[..],{decode(32.0f/255),decode(117.0f/255),decode(221.0f/255),1});
    // Mode7 requires the image atlas and canonical finite settings/payload.
    if (try gpu::validate_scene(quads[..])) check(false,"Mode7 cannot omit RGBA coverage pixels");
    quads[0].gradient_y=2;if (try gpu::validate_scene(quads[..],{},atlas)) check(false,"Mode7 rejects unknown channel order");
    io::printn("Subpixel V280: actual unequal RGB, BGR, opacity, contrast/gamma, ordered pipeline switches, preserved alpha, forced feature-disabled admission passed");
}
fn int main(String[] args)
{
    if(args.len>2)return 2;
    if(args.len==2)
    {
        switch(args[1])
        {
            case "Auto": selected_backend=wgpu::raw::BACKEND_TYPE_UNDEFINED;
            case "DX12": selected_backend=wgpu::raw::BACKEND_TYPE_D3_D12;
            case "Vulkan": selected_backend=wgpu::raw::BACKEND_TYPE_VULKAN;
            default: return 2;
        }
    }
    if(catch err=run()){io::eprintfn("Subpixel GPU check failed: %s",err);return 1;}
    return 0;
}
