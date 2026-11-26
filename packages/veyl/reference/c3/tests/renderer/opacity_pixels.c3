// Authored source-over pixels test scoped draw opacity through actual GPU upload.
// No window/surface/presentation; RGBA8 sRGB source/attachment precision explicit.
module gpu;
import ui,std::math,std::io,libc;
fn uint expected_srgb(double linear)
{
    double encoded=linear<=0.0031308 ? 12.92*linear:1.055*math::pow(linear,1.0/2.4)-0.055;
    return (uint)math::round(math::clamp(encoded,0.0,1.0)*255);
}
fn int main()
{
    ui::Scene* scene=mem::new(ui::Scene);defer mem::free(scene);scene.reset_text()!!;
    scene.@opacity(0.5)
    {
        scene.@opacity(0.5){scene.quad({0,0,20,20},{1,0,0,1})!!;}!!;
        scene.quad({8,8,20,20},{0,0,1,1})!!;
    }!!;
    Offscreen device;device.open(32,32)!!;defer device.close()!!;
    char[32*32*4] pixels;device.capture(scene.paint(),pixels[..],scene.atlas.data(),{},{0,0,0,0})!!;
    uint compared=0;uint maximum=0;
    for(uint y=0;y<32;y++)for(uint x=0;x<32;x++)
    {
        bool red=x<20 && y<20;bool blue=x>=8 && x<28 && y>=8 && y<28;
        // Independent authored shape/alpha constants, never read scene packets.
        double r=red ? (blue ? 0.125:0.25):0;
        double b=blue ? 0.5:0;
        double alpha=blue ? (red ? 0.625:0.5):(red ? 0.25:0);
        uint[4] expected={expected_srgb(r),0,expected_srgb(b),(uint)math::round(alpha*255)};
        for(uint c=0;c<4;c++)
        {
            uint difference=(uint)math::abs((int)pixels[(y*32+x)*4+c]-(int)expected[c]);
            // One source-alpha/attachment conversion at each of two RGBA8 draws.
            uint budget=c==3 ? 1:2;
            if(difference>budget){io::eprintfn("OPACITY GPU mismatch %d,%d channel%d got%d expected%d",x,y,c,pixels[(y*32+x)*4+c],expected[c]);return 1;}
            maximum=math::max(maximum,difference);compared++;
        }
    }
    io::printfn("Opacity GPU V226 passed: %d authored nested/source-over RGBA comparisons, maximum ideal-byte error%d, no window",compared,maximum);
    return 0;
}
