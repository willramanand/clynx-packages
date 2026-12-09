// Independent direct SDK masks and linear composition, never production atlas
// samples. SDK10.0.26100.0 declarations; selected GPUI raster concepts from
// Zed Industries, Apache-2.0. Original fixture source/CPAL data.
module force_width_pixel_check;
import text @public, text::backend @public, platform::windows::dwrite @public;
import gpu @public, ui, font_fixture, render::color, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
const W=96;
const H=80;
uint comparisons,mismatches,maximum_error,maximum_interval_span,frames;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("FORCE WIDTH GPU V185 FAILED: %s",message); libc::exit(1); } }
// Deliberately separate SDK declarations and literal SDK slots from the driver.
struct OracleOffset { float advance,ascender; }
struct OracleRun { dw::Object* face; float em; uint count; ushort* glyphs; float* advances; OracleOffset* offsets; int sideways; uint bidi; }
struct OraclePoint { float x,y; }
struct OracleColorRun { OracleRun run; void* description; float x,y; color::Linear color; ushort palette; }
struct OracleColorRun1 { OracleColorRun base; uint format,measuring; }
alias SdkRecommend=fn int(dw::Object*,float,float,float,dw::Matrix*,int,uint,uint,dw::Object*,uint*,uint*);
alias SdkAnalyse=fn int(dw::Object*,OracleRun*,dw::Matrix*,uint,uint,uint,uint,float,float,dw::Object**);
alias SdkTranslate=fn int(dw::Object*,OraclePoint,OracleRun*,void*,uint,uint,dw::Matrix*,uint,dw::Object**);
alias SdkCurrent=fn int(dw::Object*,OracleColorRun1**);
dw::Guid sdk_factory3={0x9a1b41c3,0xd3bb,0x466a,{0x87,0xfc,0xfe,0x67,0x55,0x6a,0x3b,0x65}};
dw::Guid sdk_factory4={0x4b0b5bd3,0x0797,0x4549,{0x8a,0xc5,0xfe,0x91,0x5c,0xc5,0x38,0x56}};
struct Oracle
{
    text::GlyphRasterInfo info;
    text::GlyphRasterLayer[64] layers;
    char[65536] masks; // Fixture oracle only; all authored sample sizes fit.
}
fn float linear(float value)
{ return value<=0.04045f ? value/12.92f : math::pow((value+0.055f)/1.055f,2.4f); }
fn bool close(float a,float b) => math::abs(a-b)<0.000002f;
fn bool bounds_equal(text::GlyphRasterBounds a,text::GlyphRasterBounds b)
{ return a.x==b.x && a.y==b.y && a.width==b.width && a.height==b.height; }
fn bool info_equal(text::GlyphRasterInfo a,text::GlyphRasterInfo b)
{ return bounds_equal(a.bounds,b.bounds) && a.layers==b.layers && a.mask_bytes==b.mask_bytes && a.kind==b.kind; }
fn bool color_equal(color::Linear a,color::Linear b)
{ return close(a.r,b.r) && close(a.g,b.g) && close(a.b,b.b) && close(a.a,b.a); }
fn void oracle_layer(Oracle* result,dw::Object* factory,OracleRun* run,float x,float y,uint mode,uint fit,color::Linear ink,bool foreground)
{
    dw::Object* analysis; defer dw::release(&analysis);
    int status=((SdkAnalyse)factory.table[31])(factory,run,null,mode,0,fit,1,x,y,&analysis);
    check(dw::acquired(status,analysis),"Independent Factory3 SDK grayscale analysis opens on the retained physical glyph");
    dw::Rect rect;
    check(((dw::AlphaBounds)analysis.table[3])(analysis,0,&rect)>=0 && rect.right>=rect.left && rect.bottom>=rect.top,"Independent SDK A8 bounds are ordered signed device coordinates");
    if (rect.right==rect.left || rect.bottom==rect.top) return;
    uint width=(uint)(rect.right-rect.left); uint height=(uint)(rect.bottom-rect.top);
    uint length=width*height; uint offset=result.info.mask_bytes;
    check(result.info.layers<64 && length<=result.masks.len-offset,"Independent authored-fixture masks fit the oracle's explicit bound");
    check(((dw::Alpha)analysis.table[4])(analysis,0,&rect,&result.masks[offset],length)>=0,"Independent SDK supplies raw single-channel grayscale coverage");
    text::GlyphRasterBounds bounds={rect.left,rect.top,width,height};
    result.layers[result.info.layers++]={bounds,offset,length,ink,foreground}; result.info.mask_bytes+=length;
    // Compute the union from all signed native rectangles independently.
    int left=rect.left; int top=rect.top; int right=rect.right; int bottom=rect.bottom;
    foreach (layer : result.layers[:result.info.layers])
    {
        left=math::min(left,layer.bounds.x); top=math::min(top,layer.bounds.y);
        right=math::max(right,layer.bounds.x+(int)layer.bounds.width); bottom=math::max(bottom,layer.bounds.y+(int)layer.bounds.height);
    }
    result.info.bounds={left,top,(uint)(right-left),(uint)(bottom-top)};
}
fn void oracle(text::TextLine line,text::ShapedFontId font,ushort glyph,text::GlyphRasterOptions options,Oracle* result)
{
    *result={}; dw::Layout* source=text::line_resource(line)!!.layout.state;
    dw::Object* factory; dw::Object* colors; dw::Object* enumerator;
    defer { dw::release(&enumerator); dw::release(&colors); dw::release(&factory); }
    dw::Object* face=source.shaped.faces[font.index].face;
    int status=((dw::QueryObject)source.factory.table[0])(source.factory,&sdk_factory3,&factory);
    check(dw::acquired(status,factory),"Independent SDK oracle obtains a temporary Factory3 interface");
    float em=(float)((double)options.font_size*(double)options.scale);
    uint mode=uint::max; uint fit=uint::max;
    check(((SdkRecommend)face.table[44])(face,em,96,96,null,0,0,0,null,&mode,&fit)>=0,"Independent actual Face3 selects rendering/grid-fit mode at device em");
    if (mode==6) mode=5; // Chosen raster policy: outline recommendation -> symmetric natural bitmap.
    float advance=0; OracleOffset offset;
    OracleRun run={face,em,1,&glyph,&advance,&offset,0,0}; float phase=(float)options.phase.x*0.25f;
    if (options.mode==text::GlyphRasterMode.OUTLINE)
    {
        result.info.kind=text::GlyphRasterKind.OUTLINE;
        oracle_layer(result,factory,&run,phase,0,mode,fit,{1,1,1,1},true);
    }
    else
    {
        status=((dw::QueryObject)source.factory.table[0])(source.factory,&sdk_factory4,&colors);
        check(dw::acquired(status,colors),"Independent SDK oracle obtains a temporary Factory4 color interface");
        status=((SdkTranslate)colors.table[40])(colors,{phase,0},&run,null,7,0,null,options.palette,&enumerator);
        bool opened=dw::acquired(status,enumerator);
        if (status==-2003283956)
        {
            check(!enumerator,"Independent SDK reports explicit NOCOLOR without a returned enumerator");
            result.info.kind=text::GlyphRasterKind.OUTLINE;
            oracle_layer(result,factory,&run,phase,0,mode,fit,{1,1,1,1},true);
        }
        else
        {
            check(opened,"Independent SDK singleton color translation succeeds for authored COLR glyphs");
            bool colr=false;
            while (true)
            {
                int next=0; check(((dw::MoveColor)enumerator.table[3])(enumerator,&next)>=0,"Independent color enumerator advances");
                if (!next) break;
                OracleColorRun1* layer;
                check(((SdkCurrent)enumerator.table[5])(enumerator,&layer)>=0 && layer,"Independent color enumerator returns an ordered native layer");
                bool palette=(layer.format&4)!=0 && layer.base.palette!=65535;
                color::Linear ink={1,1,1,1};
                if (palette) { ink={linear(layer.base.color.r),linear(layer.base.color.g),linear(layer.base.color.b),layer.base.color.a}; }
                oracle_layer(result,factory,&layer.base.run,layer.base.x,layer.base.y,mode,fit,ink,!palette);
                colr=colr || (layer.format&4)!=0;
            }
            result.info.kind=colr ? text::GlyphRasterKind.COLR : text::GlyphRasterKind.OUTLINE;
        }
    }
    if (!result.info.layers) result.info={};
}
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
fn void reference(Oracle* source,Interval[] expected,ui::GlyphPlacement placement,color::Linear foreground,float opacity,bool clipped)
{
    ui::Rect clip={12,13,72,49};
    foreach (layer : source.layers[:source.info.layers])
    {
        color::Linear ink=layer.foreground ? foreground : layer.color; ink.a*=opacity;
        int left=placement.device_x+layer.bounds.x; int top=placement.device_y+layer.bounds.y;
        for (uint row=0;row<layer.bounds.height;row++) for (uint col=0;col<layer.bounds.width;col++)
        {
            int x=left+(int)col; int y=top+(int)row;
            if (x<0 || y<0 || x>=W || y>=H || (clipped && !clip.contains((float)x+0.5f,(float)y+0.5f))) continue;
            char mask=source.masks[layer.offset+row*layer.bounds.width+col];
            if (mask) blend(&expected[y*W+x],ink,(float)mask/255);
        }
    }
}
fn void compare(char[] actual,Interval[] expected,uint sample,uint phase,float scale)
{
    for (uint pixel=0;pixel<W*H;pixel++)
    {
        Interval value=expected[pixel];
        float[4] ideal={value.ideal.r,value.ideal.g,value.ideal.b,value.ideal.a};
        float[4] low={value.low.r,value.low.g,value.low.b,value.low.a};
        float[4] high={value.high.r,value.high.g,value.high.b,value.high.a};
        for (uint c=0;c<4;c++)
        {
            int target=(int)math::round((c==3 ? ideal[c] : srgb_encode(ideal[c]))*255);
            int lower=(int)math::round((c==3 ? low[c] : srgb_encode(low[c]))*255);
            int upper=(int)math::round((c==3 ? high[c] : srgb_encode(high[c]))*255);
            maximum_interval_span=math::max(maximum_interval_span,(uint)(upper-lower));
            int byte=actual[pixel*4+c]; comparisons++; maximum_error=math::max(maximum_error,(uint)math::abs(byte-target));
            if (byte<lower || byte>upper)
            {
                if (mismatches<8) io::eprintfn("Force-width GPU sample%d phase%d scale%f pixel%d,%d channel%d: %d expected%d (%d..%d)",sample,phase,scale,pixel%W,pixel/W,c,byte,target,lower,upper);
                mismatches++;
            }
        }
    }
}
// Independent original Draw origin collector, with literal SDK slots. No
// effective glyph copy, production force helper, or placement helper is used
// to compute reference positions. The raw callback's run order is preserved.
struct SdkFaceMetrics { ushort units,ascent,descent; short gap; ushort cap,xheight; short underline; ushort underline_size; short strike; ushort strike_size; }
struct SdkGlyphMetrics { int left; uint advance_width; int right,top; uint advance_height; int bottom,vertical; }
alias ReadSdkMetrics=fn void(dw::Object*,SdkFaceMetrics*);
alias ReadSdkGlyph=fn int(dw::Object*,ushort*,uint,SdkGlyphMetrics*,int);
struct SourceGlyph { ushort id; float x,y,em; uint run; }
struct Source { SourceGlyph[64] glyphs; uint count,runs; float baseline; }
fn int raw_glyphs(dw::Callback* ignored,void* context,float x,float y,uint measuring,dw::GlyphRun* native,void* description,dw::Object* effect)
{
    Source* source=context; OracleRun* run=(OracleRun*)native;
    check(run && !run.sideways && run.count<=64-source.count,"Independent original SDK Draw collector receives bounded horizontal glyphs");
    SdkFaceMetrics metrics; ((ReadSdkMetrics)run.face.table[8])(run.face,&metrics); check(metrics.units>0,"Independent raw face supplies design units");
    float pen=0;
    for (uint i=0;i<run.count;i++)
    {
        OracleOffset offset; if (run.offsets) offset=run.offsets[i];
        float origin=x+pen+offset.advance;
        if (run.bidi&1)
        {
            SdkGlyphMetrics glyph;
            check(((ReadSdkGlyph)run.face.table[10])(run.face,&run.glyphs[i],1,&glyph,0)>=0,"Independent raw RTL origin uses the physical glyph design advance");
            origin=x-pen-offset.advance-(float)glyph.advance_width*run.em/(float)metrics.units;
        }
        source.glyphs[source.count++]={run.glyphs[i],origin,y-source.baseline-offset.ascender,run.em,source.runs};
        pen+=run.advances[i];
    }
    source.runs++; return 0;
}
fn void original_positions(text::TextLine line,Source* result)
{
    dw::Layout* original=text::line_resource(line)!!.layout.state;
    result.baseline=original.baseline;
    dw::CallbackTable table=dw::callback_table; table.glyphs=&raw_glyphs;
    dw::Callback callback={.table=&table,.refs=1,.active=true};
    check(((dw::Draw)original.layout.table[58])(original.layout,result,&callback,0,0)>=0 && !callback.draw_error,"Independent SDK draws the original layout only for reference origin capture"); callback.active=false;
}
fn void independently_force(Source* source,float cell)
{
    float previous=0; float adjusted=0; uint ordinal=0;
    foreach (i,&glyph : source.glyphs[:source.count])
    {
        float original=glyph.x;
        if (!i || original>previous+cell/2)
        {
            float target=(float)ordinal*cell;
            if (math::abs(original-target)>1) glyph.x=target;
            previous=original; adjusted=glyph.x; ordinal++;
        }
        else { glyph.x=adjusted+(original-previous); }
    }
}
fn ui::GlyphPlacement independently_place(float x,float y,float scale)
{
    double sx=(double)x*(double)scale; double sy=(double)y*(double)scale;
    double q=math::ceil(math::abs(sx*4)-0.5); if (sx<0) q=-q;
    double row=math::ceil(math::abs(sy)-0.5); if (sy<0) row=-row;
    double column=math::floor(q/4);
    return {(int)column,(int)row,{(uint)(q-column*4),0},scale};
}
fn void? capture_case(gpu::Offscreen* device,uint sample,uint phase,float scale,float font_size=20) @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!;
    text::FontFile file; text::FontFile primary; text::FontFile target; text::FontFallbacks fallback;
    text::Font font;
    String value=sample==1 ? "ABAB" : sample==2 ? "ABA" : sample==3 ? "BBBB" : sample==5 ? "אבגד" : sample==6 ? "a\u0301b" : sample==7 ? "กีกี" : sample==8 ? " A B " : "ABAB";
    if (sample>=5 && sample<=7) { font=text::font("Segoe UI")!; }
    else
    {
        file=text::font_bytes(&fonts,sample==3 ? font_fixture::BEARING[..] : sample==1 || sample==2 || sample==8 ? font_fixture::COLOR[..] : font_fixture::NARROW[..])!;
        font=file.select(sample==3 ? "GPUI-C3-BearingFont" : sample==1 || sample==2 || sample==8 ? "GPUI-C3-ColorFont" : "GPUI-C3-TestFont")!;
        if (sample==2 || sample==8) font=font.with_features(text::disable_ligatures())!;
    }
    if (sample==4)
    {
        primary=text::font_bytes(&fonts,font_fixture::ONLY_A[..])!;
        target=text::font_bytes(&fonts,font_fixture::ONLY_B[..])!;
        text::Font[1] targets={target.select("GPUI-C3-OnlyB")!}; fallback=text::font_fallback_sources(&fonts,targets[..])!;
        font=primary.select("GPUI-C3-OnlyA")!.with_fallbacks(fallback)!;
    }
    text::TextSystem system; system.init()!; float cell=sample==3 ? 6 : 8;
    text::TextLine line=system.layout_line(value,font_size,system.font_id(font)!,{},text::line_force_width(cell)!)!;
    Source* positions=mem::new(Source); defer mem::free(positions); original_positions(line,positions); independently_force(positions,cell);
    text::ShapedRun[16] runs; uint run_count=line.copy_shaped_runs(0,runs[..])!;
    if (font_size!=20)
    { foreach (run : runs[:run_count]) check(run.font_size==font_size,"Fractional original SDK em survives line creation without rounding"); }
    check(run_count==positions.runs && line.shaped_counts()!.glyphs==positions.count,"Independent original callback order matches retained physical runs and count");
    float x=((sample==5 ? 52.0f : 12.0f)+(float)phase*0.25f)/scale; float y=12/scale;
    float second_x=x+20/scale; float second_y=y+22/scale;
    text::GlyphRasterMode mode=sample==1 || sample==2 || sample==8 ? text::GlyphRasterMode.PREFER_COLR : text::GlyphRasterMode.OUTLINE;
    uint palette=sample%2; bool clipped=sample%2!=0;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    ui::GlyphInstance[64] first; ui::GlyphInstance[64] second;
    check(scene.prepare_line_glyphs(line,first[..],x,y,scale,mode,palette)!.instances==positions.count,"Actual line batch prepares every forced physical glyph");
    (void)scene.prepare_line_glyphs(line,second[..],second_x,second_y,scale,mode,palette)!;
    Interval[] pixels=mem::new_array(Interval,W*H); defer mem::free(pixels);
    color::Linear fg={0.03f,0.07f,0.4f,0.6f}; color::Linear alternate={0.5f,0.02f,0.09f,0.8f};
    float opacity=sample%2 ? 0.5f : 1;
    Oracle* mask=mem::new(Oracle); defer mem::free(mask);
    for (uint pass=0;pass<2;pass++) foreach (i,glyph : positions.glyphs[:positions.count])
    {
        ui::GlyphPlacement placement=independently_place((pass ? second_x : x)+glyph.x,(pass ? second_y : y)+positions.baseline+glyph.y,scale);
        ui::GlyphInstance prepared=pass ? second[i] : first[i];
        check(prepared.placement.device_x==placement.device_x && prepared.placement.device_y==placement.device_y && prepared.placement.phase.x==placement.phase.x,"Prepared positions exactly match independently forced and quantized original SDK origins");
        text::GlyphRasterOptions options=text::glyph_raster_options(glyph.em,scale); options.phase=placement.phase; options.mode=mode; options.palette=palette;
        oracle(line,runs[glyph.run].font,glyph.id,options,mask);
        reference(mask,pixels,placement,pass ? alternate : fg,pass ? 0.75f : opacity,clipped);
    }
    line.release()!; system.close()!;
    if (fallback.registry) fallback.release()!;
    if (primary.registry) primary.release()!;
    if (target.registry) target.release()!;
    if (file.registry) file.release()!;
    fonts.close()!;
    check(dw::live_objects==baseline,"All line raster/source/native owners retire before actual batch paint and GPU upload");
    if (clipped)
    {
        scene.@clip({12,13,72,49}) { scene.glyph_line(first[:positions.count],fg,opacity)!; scene.glyph_line(second[:positions.count],alternate,0.75f)!; }!;
    }
    else { scene.glyph_line(first[:positions.count],fg,opacity)!; scene.glyph_line(second[:positions.count],alternate,0.75f)!; }
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    compare(bytes,pixels,sample,phase,scale); frames++;
}
// Authored scalar-alpha pixels isolate blend-factor precision from all native
// masks, glyph positioning and atlas UVs. 0.3*32/255 gives alpha9.6/255; an
// 8-bit blend factor may use10/255, explaining blue34 rather than ideal33.
fn void? precision_probe(gpu::Offscreen* device)
{
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    Interval[] expected=mem::new_array(Interval,W*H); defer mem::free(expected);
    float[6] alphas={0.3f*32/255,10.0f/255,0.6f*128/255,0.37f,29.0f/255,29.0f/255};
    foreach (i,alpha : alphas)
    {
        color::Linear ink=i<4 ? (color::Linear){0.03f,0.07f,0.4f,alpha} : (color::Linear){i==4 ? 0.5f : 128.0f/255,0.02f,0.09f,alpha};
        scene.quad({(float)i,0,1,1},ink)!; blend(&expected[i],ink,1);
    }
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    compare(bytes,expected,100,0,1); frames++;
    io::printfn("Authored blend precision probes: alpha9.6/255 blue%d vs alpha10/255 blue%d; red127.5/255 code%d vs red128/255 code%d at alpha29/255; independent UNORM8 input/factor/attachment endpoints, no fixed comparison padding",bytes[2],bytes[6],bytes[16],bytes[20]);
}
fn void? run()
{
    float[3] scales={1,1.25f,1.5f};
    foreach (scale : scales)
    {
        gpu::Offscreen device; device.open(W,H)!; defer device.close()!!;
        if (scale==1) precision_probe(&device)!;
        for (uint phase=0;phase<4;phase++)
        {
            for (uint sample=0;sample<9;sample++) capture_case(&device,sample,phase,scale)!;
            capture_case(&device,0,phase,scale,15.5f)!;
            capture_case(&device,1,phase,scale,15.5f)!;
        }
    }
    io::printfn("Actual forced-line GPU: %d frames, %d channel comparisons, %d mismatches, max ideal error%d/255, max propagated interval span%d; independent raw SDK origins, strict forced transform, placement and per-layer masks/linear colors; mono/COLR/ligatures/fallback/bearing/combining/RTL,4phases/3scales, recolored/clipped after source closure; no window",frames,comparisons,mismatches,maximum_error,maximum_interval_span);
}
fn int main()
{
    if (catch err=run()) { io::eprintfn("Forced-line GPU failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}
