// Independent SDK glyph masks plus authored advances/styles, never production
// atlas samples or retained geometry. Font face acquisition uses the existing
// checked backend; analysis declarations/slots and composition are separate.
module window_text_pixel_check;
import gpu @public, text @public, text::backend @public, platform::windows::dwrite @public;
import ui, render::color, font_fixture, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
const W=96;
const H=80;
uint frames,comparisons,mismatches,maximum_error,maximum_span;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("WINDOW TEXT GPU V189 FAILED: %s",message); libc::exit(1); } }
fn float linear(float value)
{ return value<=0.04045f ? value/12.92f : math::pow((value+0.055f)/1.055f,2.4f); }
struct SdkOffset { float advance,ascender; }
struct SdkRun { dw::Object* face; float em; uint count; ushort* glyphs; float* advances; SdkOffset* offsets; int sideways; uint bidi; }
struct SdkRect { int left,top,right,bottom; }
alias SdkAnalyse=fn int(dw::Object*,SdkRun*,float,void*,uint,uint,float,float,dw::Object**);
alias SdkBounds=fn int(dw::Object*,uint,SdkRect*);
alias SdkTexture=fn int(dw::Object*,uint,SdkRect*,char*,uint);
dw::Guid sdk_factory={0xb859ee5a,0xd838,0x4b5b,{0xa2,0xe8,0x1a,0xdc,0x7d,0x93,0xdb,0x48}};
struct Interval { color::Linear ideal,low,high; }
fn float srgb_encode(float value)
{ return value<=0.0031308f ? 12.92f*value : 1.055f*math::pow(value,1.0f/2.4f)-0.055f; }
// Exact b/255 native A8 coverage. Microsoft D3D11.3 functional spec §17.5
// (inherited baseline for D3D12) permits fixed-target blending at output-format
// precision. Bound incoming color components and correlated source-alpha /
// one-minus-alpha factors by adjacent UNORM8 values (not independent weights).
// Each draw blends in linear
// space into RGBA8-sRGB: retain floor/ceil encoded-byte endpoints after EVERY
// layer (alpha is UNORM8), then decode RGB for the next draw. No final padding.
// https://microsoft.github.io/DirectX-Specs/d3d/archive/D3D11_3_FunctionalSpec.htm
// The separately reported ideal intentionally omits intermediate quantization.
fn void blend(Interval* target,color::Linear ink,float coverage)
{
    float a=coverage*ink.a;
    float alpha_low=math::floor(a*255)/255; float alpha_high=math::ceil(a*255)/255;
    float[4] source={ink.r,ink.g,ink.b,1};
    float[4] ideal={target.ideal.r,target.ideal.g,target.ideal.b,target.ideal.a};
    float[4] low={target.low.r,target.low.g,target.low.b,target.low.a};
    float[4] high={target.high.r,target.high.g,target.high.b,target.high.a};
    for (uint i=0;i<4;i++)
    {
        ideal[i]=source[i]*a+ideal[i]*(1-a);
        float source_low=math::floor(source[i]*255)/255; float source_high=math::ceil(source[i]*255)/255;
        float l=math::min(source_low*alpha_low+low[i]*(1-alpha_low),source_low*alpha_high+low[i]*(1-alpha_high));
        float h=math::max(source_high*alpha_low+high[i]*(1-alpha_low),source_high*alpha_high+high[i]*(1-alpha_high));
        float encoded_low=i==3 ? l : srgb_encode(l); float encoded_high=i==3 ? h : srgb_encode(h);
        float qlow=math::clamp(math::floor(encoded_low*255),0.0f,255.0f)/255;
        float qhigh=math::clamp(math::ceil(encoded_high*255),0.0f,255.0f)/255;
        low[i]=i==3 ? qlow : linear(qlow); high[i]=i==3 ? qhigh : linear(qhigh);
    }
    target.ideal={ideal[0],ideal[1],ideal[2],ideal[3]};
    target.low={low[0],low[1],low[2],low[3]}; target.high={high[0],high[1],high[2],high[3]};
}
fn void sdk_mask(dw::Object* factory,dw::Object* face,ushort glyph,float em,float origin_x,float baseline,char[] bitmap)
{
    float advance=em*0.6f; SdkOffset offset;
    SdkRun run={face,em,1,&glyph,&advance,&offset,0,0};
    dw::Object* analysis; defer dw::release(&analysis);
    int status=((SdkAnalyse)factory.table[23])(factory,&run,1,null,5,0,origin_x,baseline,&analysis);
    check(dw::acquired(status,analysis),"Independent SDK glyph analysis succeeds");
    for (uint kind=0;kind<2;kind++)
    {
        SdkRect bounds;
        check(((SdkBounds)analysis.table[3])(analysis,kind,&bounds)>=0,"Independent SDK texture bounds succeed");
        bounds.left=math::max(bounds.left,0); bounds.top=math::max(bounds.top,0);
        bounds.right=math::min(bounds.right,W); bounds.bottom=math::min(bounds.bottom,H);
        if (bounds.right<=bounds.left || bounds.bottom<=bounds.top) continue;
        uint width=(uint)(bounds.right-bounds.left); uint height=(uint)(bounds.bottom-bounds.top); uint channels=kind ? 3 : 1;
        char[] bytes=mem::new_array(char,(sz)(width*height*channels)); defer mem::free(bytes);
        check(((SdkTexture)analysis.table[4])(analysis,kind,&bounds,bytes.ptr,(uint)bytes.len)>=0,"Independent SDK mask extraction succeeds");
        for (uint y=0;y<height;y++) for (uint x=0;x<width;x++)
        {
            uint index=(y*width+x)*channels; uint coverage=bytes[index];
            if (kind) coverage=(coverage+bytes[index+1]+bytes[index+2]+1)/3;
            uint target=((uint)bounds.top+y)*W+(uint)bounds.left+x;
            bitmap[target]=(char)(coverage+(uint)bitmap[target]*(255-coverage)/255);
        }
    }
}
fn float snap(float value) => math::copysign(math::ceil(math::abs(value)-0.5f),value);
fn bool inside(float x,float y,float left,float top,float width,float height)
    => x>=left && x<left+width && y>=top && y<top+height;
fn float wave(float x,float y,float left,float top,float width)
{
    if (!inside(x,y,left,top,width,3)) return 0;
    float frequency=3.14159265358979323846f*2/3;
    float phase=(x-left)/3*frequency; float amplitude=0.8f/3;
    float slope=math::cos(phase)*amplitude*frequency;
    float distance=((y-top)/3-0.5f-math::sin(phase)*amplitude)*3/math::sqrt(1+slope*slope);
    return math::clamp(1-math::abs(distance),0.0f,1.0f);
}
fn void compare(char[] bytes,Interval[] expected)
{
    foreach (pixel,value : expected)
    {
        float[4] ideal={value.ideal.r,value.ideal.g,value.ideal.b,value.ideal.a};
        float[4] low={value.low.r,value.low.g,value.low.b,value.low.a};
        float[4] high={value.high.r,value.high.g,value.high.b,value.high.a};
        for (uint channel=0;channel<4;channel++)
        {
            int wanted=(int)math::round((channel==3 ? ideal[channel] : srgb_encode(ideal[channel]))*255);
            int first=(int)math::round((channel==3 ? low[channel] : srgb_encode(low[channel]))*255);
            int last=(int)math::round((channel==3 ? high[channel] : srgb_encode(high[channel]))*255);
            int actual=bytes[pixel*4+channel]; comparisons++;
            maximum_error=math::max(maximum_error,(uint)math::abs(actual-wanted));
            maximum_span=math::max(maximum_span,(uint)(last-first));
            if (actual<first || actual>last)
            {
                if (mismatches<8) io::eprintfn("Window text pixel%d channel%d actual%d outside[%d,%d] ideal%d",pixel,channel,actual,first,last,wanted);
                mismatches++;
            }
        }
    }
}
fn void? capture(gpu::Offscreen* device,float size,bool backgrounds,bool decorations,bool clipped) @noinline
{
    uint baseline_objects=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!; text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!;
    text::Font font=file.select("GPUI-C3-TestFont")!;
    text::TextSystem system; system.init()!; text::WindowTextSystem service; service.init(&system)!;
    color::Linear red={0.6f,0.04f,0.02f,0.75f}; color::Linear blue={0.03f,0.07f,0.4f,0.6f};
    color::Linear bg_a={0.1f,0.02f,0.04f,0.3f}; color::Linear bg_b={0.02f,0.12f,0.04f,0.35f};
    text::TextRun[2] styles={{.length=1,.font=font,.color=red,.has_background=backgrounds,.background=bg_a},
        {.length=1,.font=font,.color=blue,.has_background=backgrounds,.background=bg_b}};
    if (decorations) { styles[0].underline=text::decoration()!; styles[1].underline=text::decoration(1,true)!; }
    text::StyledTextLine line=service.shape_line("AB",size,styles[..],text::line_options(size)!)!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    text::StyledLine paint=scene.atlas.prepare_styled_line(line)!;
    char[] a=mem::new_array(char,W*H); defer mem::free(a);
    char[] b=mem::new_array(char,W*H); defer mem::free(b);
    text::backend::FaceData face;
    check(face.open(font),"Independent reference acquires the authored original face");
    dw::NativeFace* native=face.state; dw::Object* factory;
    int status=dw::create_factory(0,&sdk_factory,&factory);
    check(dw::acquired(status,factory),"Independent SDK factory succeeds");
    float advance=size*0.6f;
    // Layout.Draw has pixel snapping enabled; at identity/1x the authored
    // vertical baseline snaps before the renderer receives the glyph run.
    float baseline=10+math::floor(size*0.8f+0.5f);
    sdk_mask(factory,native.face,2,size,12,baseline,a);
    sdk_mask(factory,native.face,3,size.nexthigher(),12+advance,baseline,b);
    face.close(); dw::release(&factory);
    line.release()!; service.close()!; system.close()!; file.release()!; fonts.close()!;
    check(dw::live_objects==baseline_objects,"All source/service/reference owners close before retained packet paint");
    if (clipped) { scene.@clip({15,12,17,20}) { scene.styled_run(paint,12,10)!; }!; }
    else { scene.styled_run(paint,12,10)!; }
    Interval[] expected=mem::new_array(Interval,W*H); defer mem::free(expected);
    float underline_y=snap(10+size*0.8f+size*0.2f*0.618f);
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float px=(float)x+0.5f; float py=(float)y+0.5f; uint index=y*W+x;
        if (clipped && !inside(px,py,15,12,17,20)) continue;
        if (backgrounds)
        {
            if (inside(px,py,12,10,advance,size)) blend(&expected[index],bg_a,1);
            if (inside(px,py,12+advance,10,size.nexthigher()*0.6f,size)) blend(&expected[index],bg_b,1);
        }
        if (a[index]) blend(&expected[index],red,(float)a[index]/255);
        if (b[index]) blend(&expected[index],blue,(float)b[index]/255);
        if (decorations)
        {
            if (inside(px,py,12,underline_y,math::max(1.0f,snap(advance)),1)) blend(&expected[index],red,1);
            float coverage=wave(px,py,snap(12+advance),underline_y,math::max(1.0f,snap(size.nexthigher()*0.6f)));
            if (coverage) blend(&expected[index],blue,coverage);
        }
    }
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    uint before=mismatches; compare(bytes,expected); frames++;
    if (mismatches!=before) io::eprintfn("Window text case size%.3f backgrounds%d decorations%d clipped%d added%d mismatches",size,backgrounds,decorations,clipped,mismatches-before);
}
fn void? run()
{
    gpu::Offscreen device; device.open(W,H)!; defer device.close()!!;
    float[2] sizes={20,15.5f};
    foreach (size : sizes) for (uint mask=0;mask<8;mask++) capture(&device,size,(mask&1)!=0,(mask&2)!=0,(mask&4)!=0)!;
    io::printfn("Actual retained styled GPU: %d frames, %d channel comparisons, %d mismatches, max ideal error%d/255, max propagated interval span%d; authored advances/direct SDK masks, foreground/background/solid/wavy, clipped/fractional, after all source owners close; no window",frames,comparisons,mismatches,maximum_error,maximum_span);
}
fn int main()
{
    if (catch error=run()) { io::eprintfn("Retained styled GPU failed: %s",error); return 1; }
    return mismatches ? 1 : 0;
}
