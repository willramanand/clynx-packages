// GPU readback for GPUI PatternSlash/Checkerboard backgrounds and bilinear
// image sampling. Oracles evaluate pinned shaders.hlsl formulas independently
// in f64 from authored coordinates; no production helper supplies expectations.
module pattern_pixel_check;
import ui @public,gpu @public,image,wgpu::raw @public,std::math,std::io,libc;
uint comparisons;
fn void check(bool ok,String message){if(!ok){io::eprintfn("PATTERN PIXELS FAILED: %s",message);libc::exit(1);}}
fn double encode(double x)=>x<=0.0031308 ? x*12.92 : 1.055*math::pow(x,1.0/2.4)-0.055;
fn double decode(double x)=>x<=0.04045 ? x/12.92 : math::pow((x+0.055)/1.055,2.4);
fn int actual(char[] output,uint x,uint y,uint channel)=>output[((sz)y*32+x)*4+channel];
fn void pixel(char[] output,uint x,uint y,double r,double g,double b,String message)
{
    double[3] channels={encode(r),encode(g),encode(b)};
    foreach(i,c:channels)
    {
        int ideal=(int)math::round(math::clamp(c,0.0,1.0)*255);int value=actual(output,x,y,(uint)i);comparisons++;
        if(math::abs(value-ideal)>2)io::eprintfn("pixel%d,%d channel%d actual%d expected%d",x,y,i,value,ideal);
        check(math::abs(value-ideal)<=2,message);
    }
}
// Pinned case 3: (floor(x/size)+floor(y/size)) % 2 selects colored cells.
fn double checker_alpha(double x,double y,double size)
{
    double index=math::floor(x/size)+math::floor(y/size);
    return index % 2.0;
}
// Pinned case 2: 45-degree stripes, period height*sin(pi/4), half-pixel AA.
fn double slash_alpha(double x,double y,double width,double interval)
{
    double height=width+interval;double angle=math::PI/4;double period=height*math::sin(angle);
    double rotated=x*math::cos(angle)+y*math::sin(angle);
    double pattern=rotated % period;
    double distance=math::min(pattern,period-pattern)-period*(width/height)/2;
    return math::clamp(0.5-distance,0.0,1.0);
}
fn void patterns(gpu::Offscreen* device)
{
    ui::Scene* scene=mem::new(ui::Scene);defer {scene.images.close()!!;mem::free(scene);}
    scene.reset_text()!!;scene.images.reset()!!;
    char[32*32*4] output;
    // Checkerboard: hard cell edges, phase from the unclipped bounds origin.
    ui::Rect board={2,3,24,20};
    scene.@clip({4,5,30,30}){scene.pattern(board,ui::checkerboard({1,0,0,1},4)!!)!!;}!!;
    check(scene.count==1 && scene.quads[0].paint_mode==7 && scene.quads[0].x==4 && scene.quads[0].shape_x==2,"Clipped checkerboard keeps original phase origin");
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    uint colored,empty;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)
    {
        double a=0;
        if(x>=4 && x<26 && y>=5 && y<23)a=checker_alpha(x+0.5-2,y+0.5-3,4);
        if(x>=4 && x<26 && y>=5 && y<23){if(a>0){colored++;}else{empty++;}}
        pixel(output[..],x,y,a,0,0,"Checkerboard cells follow pinned floor parity");
    }
    check(colored>100 && empty>100,"Checkerboard shows both cell kinds");
    // Slash: width 2, interval 4 device pixels.
    scene.reset();
    ui::PatternBackground slash=ui::pattern_slash({0,1,0,1},2,4)!!;
    scene.pattern({1,1,30,30},slash)!!;
    check(scene.quads[0].paint_mode==6 && scene.quads[0].gradient_x==2 && scene.quads[0].gradient_y==4,"Slash packet carries decoded width/interval");
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    uint on,off;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)
    {
        double a=0;
        if(x>=1 && x<31 && y>=1 && y<31){a=slash_alpha(x+0.5-1,y+0.5-1,2,4);if(a>=0.99)on++;if(a<=0.01)off++;}
        pixel(output[..],x,y,0,a,0,"Slash stripes follow pinned 45-degree distance");
    }
    check(on>50 && off>50,"Slash shows solid stripes and gaps");
    // Rounded pattern keeps quad corner coverage; opacity scales color alpha.
    scene.reset();
    scene.@opacity(0.5f){scene.pattern({0,0,32,32},ui::checkerboard({0,0,1,1},8)!!,16)!!;}!!;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!)!!;
    pixel(output[..],0,0,0,0,0,"Rounded corner masks pattern");
    pixel(output[..],12,4,0,0,0.5,"Opacity halves colored checker cell");
    pixel(output[..],4,12,0,0,0.5,"Opacity halves colored checker cell");
    pixel(output[..],12,12,0,0,0,"Empty checker cell stays transparent");
}
fn image::Owner two_columns(image::Registry* registry,char[4] left,char[4] right)
{
    char[16] bytes;
    for(uint i=0;i<4;i++){bytes[i]=left[i];bytes[4+i]=right[i];bytes[8+i]=left[i];bytes[12+i]=right[i];}
    return image::rgba(registry,2,2,bytes[..])!!;
}
fn void filtering(gpu::Offscreen* device)
{
    ui::Scene* scene=mem::new(ui::Scene);defer {scene.images.close()!!;mem::free(scene);}
    scene.reset_text()!!;scene.images.reset()!!;
    image::Registry images;images.init()!!;defer images.close()!!;
    char[32*32*4] output;
    // 8x upscale of a red|blue 2x2 image. Interior columns 4..11 lie between
    // the two texel centers, so bilinear weights are independent of atlas
    // neighbors; nearest sampling would return pure red/blue there.
    image::Owner pair=two_columns(&images,{255,0,0,255},{0,0,255,255});
    scene.sprite(pair,{0,0,16,16})!!;pair.release()!!;
    check(scene.count==1 && scene.quads[0].image_mode==1 && scene.quads[0].uw==2,"Two-texel source run");
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!,{0,0,0,1},scene.images.pages()!!)!!;
    for(uint y=4;y<12;y++)for(uint x=4;x<12;x++)
    {
        double f=(x+0.5)/8-0.5;
        pixel(output[..],x,y,1-f,0,f,"Linear upscale blends decoded texels");
    }
    check(actual(output[..],7,8,0)<250 && actual(output[..],7,8,2)>5,"Upscale differs from nearest sampling");
    // Outer half-texel bands clamp to the run: no atlas neighbour bleed.
    for(uint y=0;y<16;y++)for(uint x=0;x<4;x++)
    {
        pixel(output[..],x,y,1,0,0,"Left edge clamps to source run");
        pixel(output[..],15-x,y,0,0,1,"Right edge clamps to source run");
    }
    // 1:1 placement samples texel centers: byte-identical source colors.
    scene.reset();
    image::Owner exact=two_columns(&images,{200,100,50,255},{20,140,230,255});
    scene.sprite(exact,{20,20,2,2})!!;exact.release()!!;
    device.capture(scene.paint(),output[..],scene.atlas.data(),scene.images.data()!!,{0,0,0,1},scene.images.pages()!!)!!;
    for(uint y=20;y<22;y++)
    {
        check(actual(output[..],20,y,0)==200 && actual(output[..],20,y,1)==100 && actual(output[..],20,y,2)==50,"1:1 left texel exact");
        check(actual(output[..],21,y,0)==20 && actual(output[..],21,y,1)==140 && actual(output[..],21,y,2)==230,"1:1 right texel exact");
        comparisons+=6;
    }
}
fn void run(gpu::PixelBackend backend)
{
    gpu::Offscreen device;gpu::open_offscreen_backend(&device,32,32,backend)!!;defer device.close()!!;
    patterns(&device);filtering(&device);
    io::printfn("PATTERN_GPU_RESULT frames=%d channel_comparisons=%d mismatches=0",device.captures,comparisons);
}
fn int main(String[] args)
{
    gpu::PixelBackend backend;
    if(args.len==2){if(args[1]=="DX12"){backend.backend=wgpu::raw::BACKEND_TYPE_D3_D12;}else if(args[1]=="Vulkan"){backend.backend=wgpu::raw::BACKEND_TYPE_VULKAN;}else if(args[1]!="Auto"){return 2;}}
    run(backend);return 0;
}
