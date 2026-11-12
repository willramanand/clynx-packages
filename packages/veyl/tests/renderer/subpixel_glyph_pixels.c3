// Independent Windows SDK alpha-texture oracle. Selected GPUI raster/blend
// concepts: Zed Industries, Apache-2.0; gamma polynomial adapted upstream from
// Microsoft Terminal dwrite.cpp, MIT, Copyright (c) Microsoft Corporation.
// Authored font fixture; no production raster/atlas samples feed the reference.
module subpixel_glyph_pixel_check;
import text @public, text::backend @public, platform::windows::dwrite @public;
import gpu @public, ui, ui::elements @public, gpui, font_fixture, render::color, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
const W=80; const H=64;
uint frames,comparisons,mismatches,maximum_error,unequal;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("SUBPIXEL GLYPH FAILED: %s",message); libc::exit(1); } }
// These declarations and literal COM slots are intentionally separate from the
// platform implementation, following SDK dwrite_3.h 10.0.26100.0.
struct SdkOffset { float advance,ascender; }
struct SdkRun { dw::Object* face; float em; uint count; ushort* glyphs; float* advances; SdkOffset* offsets; int sideways; uint bidi; }
alias SdkRecommend=fn int(dw::Object*,float,float,float,dw::Matrix*,int,uint,uint,dw::Object*,uint*,uint*);
alias SdkAnalyse=fn int(dw::Object*,SdkRun*,dw::Matrix*,uint,uint,uint,uint,float,float,dw::Object**);
dw::Guid factory3={0x9a1b41c3,0xd3bb,0x466a,{0x87,0xfc,0xfe,0x67,0x55,0x6a,0x3b,0x65}};
struct Oracle { dw::Rect bounds; char[8192] bytes; uint width,height,channels; }
fn void oracle(text::TextLine line,text::ShapedFontId font,ushort glyph,text::GlyphRasterOptions options,Oracle* result)
{
    *result={}; dw::Layout* source=text::line_resource(line)!!.layout.state;
    dw::Object* factory; dw::Object* analysis;
    defer { dw::release(&analysis); dw::release(&factory); }
    dw::Object* face=source.shaped.faces[font.index].face;
    check(dw::acquired(((dw::QueryObject)source.factory.table[0])(source.factory,&factory3,&factory),factory),"Independent SDK Factory3 interface opens");
    float em=(float)((double)options.font_size*(double)options.scale); uint mode=uint::max; uint fit=uint::max;
    check(((SdkRecommend)face.table[44])(face,em,96,96,null,0,0,0,null,&mode,&fit)>=0,"Independent Face3 recommends device-em raster mode");
    if (mode==6) mode=5;
    float advance=0; SdkOffset offset; SdkRun run={face,em,1,&glyph,&advance,&offset,0,0};
    bool rgb=options.mode==text::GlyphRasterMode.SUBPIXEL; uint texture=rgb ? 1 : 0;
    check(dw::acquired(((SdkAnalyse)factory.table[31])(factory,&run,null,mode,0,fit,rgb ? 0 : 1,(float)options.phase.x*0.25f,0,&analysis),analysis),"Independent SDK analysis selects RGB or true A8");
    check(((dw::AlphaBounds)analysis.table[3])(analysis,texture,&result.bounds)>=0,"Independent SDK texture bounds resolve");
    check(result.bounds.right>result.bounds.left && result.bounds.bottom>result.bounds.top,"Authored A/B glyph has nonempty ordered bounds");
    result.width=(uint)(result.bounds.right-result.bounds.left); result.height=(uint)(result.bounds.bottom-result.bounds.top); result.channels=rgb ? 3 : 1;
    uint size=result.width*result.height*result.channels; check(size<=result.bytes.len,"Authored SDK texture fits fixture bound");
    check(((dw::Alpha)analysis.table[4])(analysis,texture,&result.bounds,&result.bytes[0],size)>=0,"Independent SDK provides raw per-channel coverage");
    if (rgb)
    {
        uint different=0;
        for (uint i=0;i<size;i+=3) if (result.bytes[i]!=result.bytes[i+1] || result.bytes[i+1]!=result.bytes[i+2]) different++;
        check(different>0,"Actual native glyph carries unequal RGB coverage"); unequal+=different;
    }
}
fn double round_origin(double value)
{ double magnitude=math::ceil(math::abs(value)-0.5); return value<0 ? -magnitude : magnitude; }
fn ui::GlyphPlacement placement(float x,float y,float scale)
{
    double quarter=round_origin((double)x*(double)scale*4); double anchor=math::floor(quarter/4);
    return {(int)anchor,(int)round_origin((double)y*(double)scale),{(uint)(quarter-anchor*4),0},scale};
}
fn float encode(float value)
{ return value<=0.0031308f ? value*12.92f : 1.055f*math::pow(value,1.0f/2.4f)-0.055f; }
fn color::Linear blend(color::Linear dest,color::Linear ink,char[] masks,text::SubpixelSettings settings)
{
    float[3] fg={ink.r,ink.g,ink.b}; float[3] background={dest.r,dest.g,dest.b};
    // Pinned HLSL correction consumes encoded ink; blending below stays linear.
    float[3] encoded={encode(ink.r),encode(ink.g),encode(ink.b)};
    float k=settings.contrast*math::clamp(3-4*(0.30f*encoded[0]+0.59f*encoded[1]+0.11f*encoded[2]),0.0f,1.0f);
    for (uint c=0;c<3;c++)
    {
        uint source=masks.len==1 ? 0 : settings.bgr ? 2-c : c;
        float a=masks[source]/255.0f;
        if (masks.len==3)
        {
            a=a*(1+k)/(1+a*k);
            float correction=(settings.gamma_ratios[0]*encoded[c]+settings.gamma_ratios[1])*a+settings.gamma_ratios[2]*encoded[c]+settings.gamma_ratios[3];
            a+=a*(1-a)*correction;
        }
        float coverage=ink.a*a; background[c]=fg[c]*coverage+background[c]*(1-coverage);
    }
    float alpha=masks.len==1 ? ink.a*(masks[0]/255.0f)+dest.a*(1-ink.a*(masks[0]/255.0f)) : dest.a;
    return {background[0],background[1],background[2],alpha};
}
fn void reference(Oracle* source,color::Linear[] expected,ui::GlyphPlacement at,color::Linear ink,text::SubpixelSettings settings,bool clipped)
{
    for (uint row=0;row<source.height;row++) for (uint col=0;col<source.width;col++)
    {
        int x=at.device_x+source.bounds.left+(int)col; int y=at.device_y+source.bounds.top+(int)row;
        if (x<0 || y<0 || x>=W || y>=H || (clipped && (x<20 || x>=62 || y<12 || y>=49))) continue;
        uint index=(row*source.width+col)*source.channels;
        expected[y*W+x]=blend(expected[y*W+x],ink,source.bytes[index:source.channels],settings);
    }
}
fn void compare(char[] actual,color::Linear[] expected,uint sample,uint phase,float scale)
{
    for (uint p=0;p<W*H;p++)
    {
        float[4] value={encode(expected[p].r),encode(expected[p].g),encode(expected[p].b),expected[p].a};
        foreach (c,v:value)
        {
            sz index=(sz)p*4+c;
            int target=(int)math::round(math::clamp(v,0.0f,1.0f)*255); int error=math::abs((int)actual[index]-target);
            comparisons++; maximum_error=math::max(maximum_error,(uint)error);
            // One normalized blend-factor rounding step and sRGB attachment
            // encoding each permit one output code; alpha only rounds once.
            if (error>(c==3 ? 1 : 2))
            {
                if (mismatches<8) io::eprintfn("Actual glyph sample%d phase%d scale%f pixel%d,%d channel%d=%d expected%d",sample,phase,scale,p%W,p/W,c,actual[index],target);
                mismatches++;
            }
        }
    }
}
fn void? frame(gpu::Offscreen* device,uint sample,uint phase,float scale) @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!; text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!;
    text::Font font=file.select("GPUI-C3-TestFont")!; text::TextSystem system; system.init()!;
    text::TextLine line=system.layout_line(sample%2 ? "B" : "A",17.5f,system.font_id(font)!)!;
    text::ShapedRun[1] runs; text::ShapedGlyph[1] glyphs;
    check(line.copy_shaped_runs(0,runs[..])! ==1 && line.copy_shaped_glyphs(0,glyphs[..])! ==1,"Authored fixture shapes a single physical glyph");
    check(glyphs[0].id.value==(sample%2 ? 3 : 2),"Authored A/B glyph identity matches SDK input");
    float x=(18+(float)phase*0.25f)/scale; float y=14/scale;
    ui::GlyphPlacement at=placement(x+glyphs[0].position.x,y+line.measurements()!.baseline+glyphs[0].position.y,scale);
    check(at.phase.x==phase,"Independent physical origin selects every requested quarter phase");
    bool rgb=sample<2; text::GlyphRasterOptions options=text::glyph_raster_options(17.5f,scale); options.phase=at.phase;
    options.mode=rgb ? text::GlyphRasterMode.SUBPIXEL : text::GlyphRasterMode.OUTLINE;
    Oracle* source=mem::new(Oracle); defer mem::free(source); oracle(line,runs[0].font,(ushort)glyphs[0].id.value,options,source);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    ui::GlyphInstance[1] instances; text::GlyphRasterRegistry snapshots; snapshots.init()!;
    if (!sample)
    {
        text::GlyphRasterSnapshot snapshot=line.snapshot_shaped_glyph(&snapshots,runs[0].font,glyphs[0].id,options)!;
        instances[0]={scene.atlas.prepare_glyph(snapshot,&scene.images)!,at,ui::GlyphPaintPolicy.FOREGROUND}; snapshot.release()!;
    }
    else
    {
        ui::GlyphRenderContext context={true,true,ui::GlyphTextRenderingMode.SUBPIXEL,false,true};
        check(scene.prepare_line_glyphs_for_renderer(context,line,instances[..],x,y,scale)!.instances==1,"Context prepares retained physical glyph line");
        if (!rgb)
        {
            text::GlyphSprite previous=instances[0].sprite;
            context.supported=sample!=2; context.opaque=sample!=3;
            (void)scene.prepare_line_glyphs_for_renderer(context,line,instances[..],x,y,scale)!;
            check(instances[0].sprite.index!=previous.index,"Unsupported/transparent context rerasterizes into distinct grayscale cache identity");
        }
    }
    text::GlyphSpriteInfo info=scene.atlas.glyph_sprite_info(instances[0].sprite)!;
    check(info.options.mode==options.mode && info.raster.kind==(rgb ? text::GlyphRasterKind.SUBPIXEL : text::GlyphRasterKind.OUTLINE),"Selected cache stores real RGB or real grayscale source kind");
    check(info.raster.bounds.x==source.bounds.left && info.raster.bounds.y==source.bounds.top && info.raster.bounds.width==source.width && info.raster.bounds.height==source.height,"Copied sprite bounds match independent SDK source");
    check(instances[0].placement.device_x==at.device_x && instances[0].placement.device_y==at.device_y && instances[0].placement.phase.x==at.phase.x,"Retained line quantization matches independent placement");
    snapshots.close()!; line.release()!; system.close()!; file.release()!; fonts.close()!;
    check(dw::live_objects==baseline,"Snapshot, line, font and all native source owners close before Scene paint/upload");
    // Literal source gamma1.8 table entry with independent normalization;
    // Microsoft Terminal MIT / GPUI Apache-2.0 attribution above applies.
    text::SubpixelSettings settings=sample==1 ? (text::SubpixelSettings){.gamma_ratios={0.1469f*(65536.0f/65025),-0.8911f*(256.0f/255),1.4644f*(65536.0f/65025),-0.3234f*(256.0f/255)},.contrast=1.7f,.bgr=true} : (text::SubpixelSettings){.contrast=0};
    color::Linear ink={0.16f,0.71f,0.33f,0.58f}; float opacity=sample%2 ? 0.55f : 1; ink.a*=opacity;
    bool clipped=sample%2!=0;
    if (clipped) { scene.@clip({20,12,42,37}) { scene.glyph_line(instances[..],{ink.r,ink.g,ink.b,0.58f},opacity,settings)!; }!; }
    else { scene.glyph_line(instances[..],ink,1,settings)!; }
    check(scene.count==1 && scene.quads[0].image_mode==(rgb ? 7 : 0),"Scene emits renderer-specific RGB or ordinary grayscale quad");
    color::Linear background={0.14f,0.35f,0.62f,sample==3 ? 0.43f : 1};
    color::Linear[] expected=mem::new_array(color::Linear,W*H); defer mem::free(expected); foreach (&pixel:expected) *pixel=background;
    reference(source,expected,at,ink,settings,clipped);
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),scene.images.data()!,background)!;
    compare(bytes,expected,sample,phase,scale); frames++;
}
// Close the complete built-in composition path against the same SDK oracle.
// Only copied value arrays survive the Tree and its bound text/font owners.
fn void? tree_frame(gpu::Offscreen* device,bool grayscale,float scale) @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!;
    text::Font font=file.select("GPUI-C3-TestFont")!;
    text::TextSystem system; system.init()!;
    gpui::App app; app.init()!; app.bind_text_system(&system)!;
    el::Tree tree; tree.init(&app)!; tree.set_scale(scale)!;
    bool rgb=!grayscale && device.supports_subpixel()!;
    ui::GlyphRenderContext context={device.supports_subpixel()!,true,ui::GlyphTextRenderingMode.PLATFORM_DEFAULT,false,true};
    text::SubpixelSettings settings={.contrast=0};
    tree.set_glyph_render_context(context,settings)!;
    String value=grayscale ? "B" : "A";
    color::Linear ink={0.16f,0.71f,0.33f,0.58f};
    text::TextRun[1] styles={{.length=1,.font=font,.color=ink}};
    // Authored font: units/em1000, ascent800, descent200. Explicit 24px
    // height gives baseline17.25; native Draw snaps that baseline to17,
    // represented by the retained glyph's exact -0.25 vertical offset.
    // Integer logical origins also avoid Taffy's logical layout rounding;
    // density1.25 still exercises native quarter-phase2 (18*1.25=22.5).
    float x=18; float y=10;
    ui::GlyphPlacement at=placement(x,y+17,scale);
    text::TextLine line=system.layout_line(value,17.5f,system.font_id(font)!,text::line_options(24)!)!;
    text::ShapedRun[1] runs; text::ShapedGlyph[1] glyphs;
    check(line.copy_shaped_runs(0,runs[..])! ==1 && line.copy_shaped_glyphs(0,glyphs[..])! ==1,
        "Independent Tree reference shapes one authored glyph");
    check(line.measurements()!.baseline==17.25f && glyphs[0].position.x==0 && glyphs[0].position.y==-0.25f && glyphs[0].id.value==(grayscale ? 3 : 2),
        "Tree reference uses authored metrics, baseline and A/B identity");
    text::GlyphRasterOptions options=text::glyph_raster_options(17.5f,scale);
    options.phase=at.phase; options.mode=rgb ? text::GlyphRasterMode.SUBPIXEL : text::GlyphRasterMode.OUTLINE;
    Oracle* source=mem::new(Oracle); defer mem::free(source);
    oracle(line,runs[0].font,(ushort)glyphs[0].id.value,options,source);
    tree.@frame({0,0,W/scale,H/scale},el::box((el::Key)1,0).column(0,0);el::Frame scope)
    {
        (void)scope.add(scope.root()!,el::box((el::Key)2,0).absolute().left(el::px(x)).top(el::px(y)).width(el::px(50/scale)).height(el::content())
            .styled_label(value,17.5f,styles[..]).line_height(24)
            .text_rendering(grayscale ? ui::GlyphTextRenderingMode.GRAYSCALE : ui::GlyphTextRenderingMode.SUBPIXEL))!;
        scope.finish()!;
    }!;
    gpu::Quad[] quads; char[] a8; char[] rgba;
    {
        gpu::Quad[] borrowed=tree.quads()!;
        check(borrowed.len==1 && borrowed[0].image_mode==(rgb ? 7 : 0),
            "Bound built-in styled label emits actual mode7 or explicitly grayscale mode0");
        check(borrowed[0].x==(float)(at.device_x+source.bounds.left) && borrowed[0].y==(float)(at.device_y+source.bounds.top) && borrowed[0].width==(float)source.width && borrowed[0].height==(float)source.height,
            "Built-in Tree placement matches authored baseline, device phase and independent SDK bounds");
        quads=mem::new_array(gpu::Quad,borrowed.len);
        foreach(i,q:borrowed)quads[i]=q;
        char[] text_pixels=tree.text_pixels()!; a8=mem::new_array(char,text_pixels.len);
        foreach(i,byte:text_pixels)a8[i]=byte;
        char[] image_pixels=tree.image_pixels()!; rgba=mem::new_array(char,image_pixels.len);
        foreach(i,byte:image_pixels)rgba[i]=byte;
    }
    defer {mem::free(quads);mem::free(a8);mem::free(rgba);}
    tree.close()!; line.release()!; app.unbind_text_system()!; app.close()!;
    system.close()!; file.release()!; fonts.close()!;
    check(dw::live_objects==baseline,"Complete Tree/App/text/font source owners close before copied GPU upload");
    color::Linear background={0.14f,0.35f,0.62f,1};
    color::Linear[] expected=mem::new_array(color::Linear,W*H); defer mem::free(expected);
    foreach(&pixel:expected)*pixel=background;
    reference(source,expected,at,ink,settings,false);
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(quads,bytes,a8,rgba,background)!;
    compare(bytes,expected,grayscale ? 5 : 4,at.phase.x,scale); frames++;
}
// A real monochrome font deliberately marked as emoji closes the no-COLR
// renderer path against an independent phase-zero DirectWrite mask.
fn void? emoji_frame(gpu::Offscreen* device,bool styled,float scale) @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!;
    text::Font font=file.select("GPUI-C3-TestFont")!;
    text::TextSystem system; system.init()!;
    text::WindowTextSystem service; service.init(&system)!;
    text::TextRun[1] styles={{.length=1,.font=font,.color={1,0.2f,0.4f,0.1f}}};
    text::StyledTextLine decorated=service.shape_line("A",17.5f,styles[..])!;
    text::TextLine line=decorated.layout()!;
    text::ShapedRun[1] runs; text::ShapedGlyph[1] glyphs;
    check(line.copy_shaped_runs(0,runs[..])! ==1 && line.copy_shaped_glyphs(0,glyphs[..])! ==1,"Emoji oracle shapes one authored glyph");
    dw::Layout* native=text::line_resource(line)!.layout.state;
    native.shaped.glyphs[0].is_emoji=true;
    text::LineMeasurements metrics=line.measurements()!;
    float x=18.75f/scale; float y=14/scale;
    float logical_baseline=styled ? (24-metrics.ascent-metrics.descent)/2+metrics.ascent : metrics.baseline;
    ui::GlyphPlacement at={(int)round_origin((double)(x+glyphs[0].position.x)*(double)scale),
        (int)round_origin((double)(y+logical_baseline+glyphs[0].position.y)*(double)scale),{},scale};
    text::GlyphRasterOptions options=text::glyph_raster_options(17.5f,scale);
    Oracle* source=mem::new(Oracle); defer mem::free(source);
    oracle(line,runs[0].font,(ushort)glyphs[0].id.value,options,source);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    ui::GlyphRenderContext context={false,true,ui::GlyphTextRenderingMode.GRAYSCALE,false,true};
    ui::GlyphInstance[1] plain; ui::StyledGlyphInstance[1] instances; ui::StyledGlyphOp[1] operations;
    if(styled){
        ui::StyledGlyphLineInfo info=scene.prepare_styled_line_glyphs_for_renderer(context,decorated,instances[..],operations[..],x,y,24,scale)!;
        check(info.instances==1 && info.operations==1,"Styled emoji publishes one copied glyph operation");
        plain[0]=instances[0].instance;
    }else{(void)scene.prepare_line_glyphs_for_renderer(context,line,plain[..],x,y,scale)!;}
    text::GlyphSpriteInfo sprite=scene.atlas.glyph_sprite_info(plain[0].sprite)!;
    check(plain[0].paint==ui::GlyphPaintPolicy.EMOJI && !plain[0].placement.phase.x &&
        plain[0].placement.device_x==at.device_x && plain[0].placement.device_y==at.device_y &&
        sprite.options.mode==text::GlyphRasterMode.EMOJI && sprite.raster.kind==text::GlyphRasterKind.OUTLINE,
        "Actual NOCOLOR fallback uses copied emoji policy, whole device origin and phase-zero A8");
    decorated.release()!; line.release()!; service.close()!; system.close()!; file.release()!; fonts.close()!;
    check(dw::live_objects==baseline,"All emoji native/font/layout owners close before copied paint/upload");
    float opacity=0.55f;
    if(styled){scene.styled_glyph_line(instances[..],operations[..],opacity)!;}
    else{scene.glyph_line(plain[..],{1,0.2f,0.4f,0.1f},opacity)!;}
    check(scene.count==1 && scene.quads[0].a==opacity && !scene.quads[0].r && !scene.quads[0].g && !scene.quads[0].b,
        "Emoji black ink ignores colored text alpha and retains element opacity");
    color::Linear background={0.14f,0.35f,0.62f,0.43f};
    color::Linear[] expected=mem::new_array(color::Linear,W*H); defer mem::free(expected);
    foreach(&pixel:expected)*pixel=background;
    reference(source,expected,at,{0,0,0,opacity},{.contrast=0},false);
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},background)!;
    compare(bytes,expected,styled ? 7 : 6,0,scale); frames++;
}
fn void? run()
{
    gpu::Offscreen device; device.open(W,H)!; defer device.close()!!;
    gpu::Offscreen disabled; gpu::open_offscreen_backend(&disabled,W,H,{.disable_subpixel=true})!; defer disabled.close()!!;
    check(!disabled.supports_subpixel()!,"Forced-disabled renderer exposes unavailable dual-source feature");
    bool supported=device.supports_subpixel()!;
    float[2] scales={1,1.25f};
    foreach (scale:scales) for (uint phase=0;phase<4;phase++)
    {
        if (supported) { frame(&device,0,phase,scale)!; frame(&device,1,phase,scale)!; }
        frame(&disabled,2,phase,scale)!; frame(&device,3,phase,scale)!;
    }
    foreach(scale:scales) { tree_frame(&device,false,scale)!; tree_frame(&device,true,scale)!; }
    foreach(scale:scales) { emoji_frame(&device,false,scale)!; emoji_frame(&device,true,scale)!; }
    io::printfn("Actual Windows subpixel glyph GPU: %d frames, %d channel comparisons, %d mismatches, maximum ideal error%d/255, %d unequal RGB texels; independent SDK RGB/A8, snapshot/retained line,4phases/2scales, RGB/BGR gamma/contrast/opacity/clipping, copied source lifetime, disabled/transparent grayscale reraster; bound Tree styled labels and actual no-COLR emoji plain/styled phase0 black fallback at2scales, all owners closed before copied upload; no window; hardwareRGB=%s",frames,comparisons,mismatches,maximum_error,unequal,supported ? "passed" : "unavailable/skipped");
}
fn int main()
{ if (catch err=run()) { io::eprintfn("Subpixel glyph GPU check failed: %s",err); return 1; } return mismatches ? 1 : 0; }
