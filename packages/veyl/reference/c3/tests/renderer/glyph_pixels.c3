// Independent direct SDK masks and linear composition, never production atlas
// samples. SDK10.0.26100.0 declarations; selected GPUI raster concepts from
// Zed Industries, Apache-2.0. Original fixture source/CPAL data.
module glyph_pixel_check;
import text @public, text::backend @public, platform::windows::dwrite @public;
import gpu @public, ui, font_fixture, render::color, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
const W=96;
const H=80;
uint comparisons,mismatches,maximum_error,frames;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("GLYPH GPU V182 FAILED: %s",message); libc::exit(1); } }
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
fn void blend(Interval* target,color::Linear ink,float coverage)
{
    float a=coverage*ink.a;
    float lower=math::max(coverage-1.0f/510,0.0f)*ink.a;
    float upper=math::min(coverage+1.0f/510,1.0f)*ink.a;
    float[4] source={ink.r,ink.g,ink.b,1};
    float[4] ideal={target.ideal.r,target.ideal.g,target.ideal.b,target.ideal.a};
    float[4] low={target.low.r,target.low.g,target.low.b,target.low.a};
    float[4] high={target.high.r,target.high.g,target.high.b,target.high.a};
    for (uint i=0;i<4;i++)
    {
        ideal[i]=source[i]*a+ideal[i]*(1-a);
        float l=math::min(source[i]*lower+low[i]*(1-lower),source[i]*upper+low[i]*(1-upper));
        float h=math::max(source[i]*lower+high[i]*(1-lower),source[i]*upper+high[i]*(1-upper));
        low[i]=l; high[i]=h;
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
            int target=(int)math::round((c==3 ? ideal[c] : color::encode_channel(ideal[c]))*255);
            int lower=(int)math::round((c==3 ? low[c] : color::encode_channel(low[c]))*255)-(c==3 ? 1 : 2);
            int upper=(int)math::round((c==3 ? high[c] : color::encode_channel(high[c]))*255)+(c==3 ? 1 : 2);
            int byte=actual[pixel*4+c]; comparisons++; maximum_error=math::max(maximum_error,(uint)math::abs(byte-target));
            if (byte<lower || byte>upper)
            {
                if (mismatches<8) io::eprintfn("Glyph GPU sample%d phase%d scale%f pixel%d,%d channel%d: %d expected%d (%d..%d)",sample,phase,scale,pixel%W,pixel/W,c,byte,target,lower,upper);
                mismatches++;
            }
        }
    }
}
fn void? capture_case(gpu::Offscreen* device,uint sample,uint phase,float scale) @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!;
    text::FontFile colored=text::font_bytes(&fonts,font_fixture::COLOR[..])!;
    text::FontFile bearing; text::FontFile primary; text::FontFallbacks fallbacks;
    text::Font font=colored.select("GPUI-C3-ColorFont")!;
    String value=sample==2 || sample==4 ? "B" : sample==3 || sample==5 ? "AB" : sample==7 ? " " : "A";
    if (sample==4)
    {
        bearing=text::font_bytes(&fonts,font_fixture::BEARING[..])!;
        font=bearing.select("GPUI-C3-BearingFont")!;
    }
    if (sample==5)
    {
        primary=text::font_bytes(&fonts,font_fixture::ONLY_A[..])!;
        text::Font[1] targets={font}; fallbacks=text::font_fallback_sources(&fonts,targets[..])!;
        font=primary.select("GPUI-C3-OnlyA")!.with_fallbacks(fallbacks)!;
    }
    text::TextSystem system; system.init()!;
    text::TextLine line=system.layout_line(value,20,system.font_id(font)!)!;
    text::ShapedRun[2] runs; uint count=line.copy_shaped_runs(0,runs[..])!;
    check(count==(sample==5 ? 2 : 1),"Physical fixture run selection is independent of atlas storage");
    text::ShapedRun selected=runs[sample==5 ? 1 : 0];
    text::ShapedGlyph[1] glyphs; (void)line.copy_shaped_glyphs(selected.first,glyphs[..])!;
    ushort glyph=sample==6 ? 0 : (ushort)glyphs[0].id.value;
    check(glyph==(sample==2 || sample==4 || sample==5 ? 3 : sample==3 ? 4 : sample==6 ? 0 : sample==7 ? 1 : 2),"Original authored font glyph/ligature/fallback identity matches raw SDK oracle input");
    text::GlyphRasterOptions options=text::glyph_raster_options(17.5f,scale); options.phase.x=phase;
    options.mode=sample==8 ? text::GlyphRasterMode.OUTLINE : text::GlyphRasterMode.PREFER_COLR;
    options.palette=sample==1 || sample==3 ? 1 : 0;
    Oracle* expected=mem::new(Oracle); defer mem::free(expected);
    oracle(line,selected.font,glyph,options,expected);
    text::GlyphRasterRegistry snapshots; snapshots.init()!;
    text::GlyphRasterSnapshot snapshot=line.snapshot_shaped_glyph(&snapshots,selected.font,{glyph},options)!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    text::GlyphSprite sprite=scene.atlas.prepare_glyph(snapshot)!;
    // Retire every original text/snapshot/font/native owner before any paint.
    snapshot.release()!; snapshots.close()!; line.release()!; system.close()!;
    if (fallbacks.registry) fallbacks.release()!;
    if (primary.registry) primary.release()!;
    if (bearing.registry) bearing.release()!;
    colored.release()!; fonts.close()!;
    check(dw::live_objects==baseline,"All original source/native references close before glyph sprite paint or GPU upload");
    ui::GlyphPlacement first={sample==4 ? -1 : 18,34,{phase,0},scale};
    ui::GlyphPlacement second={50,49,{phase,0},scale};
    color::Linear fg={0.03f,0.07f,0.4f,0.6f}; color::Linear alternate={0.5f,0.02f,0.09f,0.8f};
    float opacity=sample%2 ? 0.5f : 1; bool clipped=sample%2!=0;
    if (clipped)
    {
        scene.@clip({12,13,72,49}) { scene.glyph_sprite(sprite,first,fg,opacity)!; scene.glyph_sprite(sprite,second,alternate,0.75f)!; }!;
    }
    else { scene.glyph_sprite(sprite,first,fg,opacity)!; scene.glyph_sprite(sprite,second,alternate,0.75f)!; }
    Interval[] pixels=mem::new_array(Interval,W*H); defer mem::free(pixels);
    reference(expected,pixels,first,fg,opacity,clipped); reference(expected,pixels,second,alternate,0.75f,clipped);
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    compare(bytes,pixels,sample,phase,scale); frames++;
}
fn void? run()
{
    float[3] scales={1,1.25f,1.5f};
    foreach (scale : scales)
    {
        gpu::Offscreen device; device.open(W,H)!; defer device.close()!!;
        for (uint phase=0;phase<4;phase++) for (uint sample=0;sample<9;sample++) capture_case(&device,sample,phase,scale)!;
    }
    io::printfn("Actual glyph sprite GPU: %d frames, %d channel comparisons, %d mismatches, maximum ideal error%d/255; independent native per-layer masks/linear colors; COLR palettes/foreground, mono, ligature, notdef/space, fallback/bearing,4phases/3scales, relocated/recolored/clipped after every source closes; no window",frames,comparisons,mismatches,maximum_error);
}
fn int main()
{
    if (catch err=run()) { io::eprintfn("Glyph sprite GPU failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}
