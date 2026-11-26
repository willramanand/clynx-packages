// Independent SDK whole-layout identity capture and singleton masks; expected
// row/paint geometry authored from original-600.ttf's 600-unit glyph advances.
// SDK10.0.26100.0 declarations. Interval composition adapted from
// tests/renderer/styled_line_pixels.c3; selected GPUI raster/paint concepts from
// Zed Industries, Apache-2.0. Original C3 fixture and row oracle.
module styled_wrapped_pixel_check;
import text @public, text::backend @public, platform::windows::dwrite @public;
import gpu @public, ui, font_fixture, render::color, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
const W=96;
const H=80;
uint comparisons,mismatches,maximum_error,maximum_interval_span,frames;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("STYLED WRAPPED GPU FAILED: %s",message); libc::exit(1); } }
struct SdkOffset { float advance,ascender; }
struct SdkRun { dw::Object* face; float em; uint count; ushort* glyphs; float* advances; SdkOffset* offsets; int sideways; uint bidi; }
struct SdkDescription { ushort* locale; ushort* string; uint length; ushort* clusters; uint position; }
struct SdkLineMetrics { uint length,trailing,newline; float height,baseline; int trimmed; }
alias SdkLine=fn int(dw::Object*,SdkLineMetrics*,uint,uint*);
alias SdkAnalysis=fn int(dw::Object*,SdkRun*,float,dw::Matrix*,uint,uint,float,float,dw::Object**);
alias SdkBounds=fn int(dw::Object*,uint,dw::Rect*);
alias SdkAlpha=fn int(dw::Object*,uint,dw::Rect*,char*,uint);
struct Identity { dw::Object* face; ushort glyph; uint byte_index; }
struct Source { Identity[8] glyphs; uint count; float baseline,height; }
// Literal SDK Draw slot and original UTF16 cluster map identify the glyphs.
// No production cluster positions, WrapPlan geometry, Atlas samples, raster
// helper, or decoration helper computes any reference pixel.
fn int raw_glyphs(dw::Callback* ignored,void* context,float x,float y,uint measuring,dw::GlyphRun* native,void* description,dw::Object* effect)
{
    Source* source=context; SdkRun* run=(SdkRun*)native; SdkDescription* desc=description;
    check(run && desc && desc.clusters && !run.sideways && !(run.bidi&1) && run.count<=8-source.count,"Independent SDK Draw supplies bounded LTR fixture identities");
    for (uint i=0;i<run.count;i++)
    {
        uint index=uint::max;
        for (uint unit=0;unit<desc.length;unit++) if (desc.clusters[unit]==i) index=math::min(index,desc.position+unit);
        check(index<5,"Independent SDK ASCII cluster byte index is in fixture");
        source.glyphs[source.count++]={run.face,run.glyphs[i],index};
    }
    return 0;
}
fn void original_identities(text::TextLine line,Source* result)
{
    dw::Layout* original=text::line_resource(line)!!.layout.state;
    SdkLineMetrics metrics; uint lines;
    check(((SdkLine)original.layout.table[59])(original.layout,&metrics,1,&lines)>=0 && lines==1,"Independent SDK reads original unwrapped baseline and row height");
    result.baseline=metrics.baseline; result.height=metrics.height;
    dw::CallbackTable table=dw::callback_table; table.glyphs=&raw_glyphs;
    dw::Callback callback={.table=&table,.refs=1,.active=true};
    check(((dw::Draw)original.layout.table[58])(original.layout,result,&callback,0,0)>=0 && !callback.draw_error,"Independent SDK Draw captures only original physical glyph identities"); callback.active=false;
    check(result.count==5 && math::abs(result.height-20)<0.0001f && math::abs(result.baseline-16)<0.0001f,"Authored five ASCII glyphs retain 1em row height and 0.8em baseline");
}
fn float linear(float value)
{ return value<=0.04045f ? value/12.92f : math::pow((value+0.055f)/1.055f,2.4f); }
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

fn void compare(char[] actual,Interval[] expected,uint sample,uint alignment,float scale)
{
    uint prior_mismatches=mismatches;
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
                if (mismatches<8) io::eprintfn("Styled-wrapped GPU width-mode%d alignment%d scale%f pixel%d,%d channel%d: %d expected%d (%d..%d)",sample,alignment,scale,pixel%W,pixel/W,c,byte,target,lower,upper);
                mismatches++;
            }
        }
    }
    io::printfn("Diagnostic width-mode%d alignment%d scale%f mismatches%d",sample,alignment,scale,mismatches-prior_mismatches);
}

fn bool inside(float x,float y,ui::Rect rect) => x>=rect.x && y>=rect.y && x<rect.x+rect.width && y<rect.y+rect.height;
fn float snap(float value) => math::copysign(math::ceil(math::abs(value)-0.5f),value);
fn void rectangle(Interval[] expected,ui::Rect rect,color::Linear ink)
{
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    { if (inside((float)x+0.5f,(float)y+0.5f,rect)) blend(&expected[y*W+x],ink,1); }
}
// Independent Factory::CreateGlyphRunAnalysis SDK slot 23, symmetric natural
// rendering mode 5 and NATURAL measuring mode 0. Unlike Factory3's grayscale
// raster API, legacy wrapped text uses RGB A8 texture kind1 and integer channel
// averaging. Preserve that documented byte policy directly from raw SDK data.
fn void glyph_mask(Interval[] expected,text::TextLine line,Identity glyph,float x,float y,float scale,color::Linear ink)
{
    dw::Layout* original=text::line_resource(line)!!.layout.state;
    float advance=0; SdkOffset offset; ushort id=glyph.glyph;
    SdkRun run={glyph.face,20,1,&id,&advance,&offset,0,0};
    dw::Object* analysis; defer dw::release(&analysis);
    check(dw::acquired(((SdkAnalysis)original.factory.table[23])(original.factory,&run,scale,null,5,0,x,y,&analysis),analysis),"Independent SDK singleton analysis opens at authored row position and scale");
    for (uint kind=0;kind<2;kind++)
    {
        dw::Rect bounds;
        check(((SdkBounds)analysis.table[3])(analysis,kind,&bounds)>=0 && bounds.right>=bounds.left && bounds.bottom>=bounds.top,"Independent SDK texture bounds are signed and ordered");
        uint width=(uint)(bounds.right-bounds.left); uint height=(uint)(bounds.bottom-bounds.top);
        if (!width || !height) continue;
        uint channels=kind ? 3 : 1; uint length=width*height*channels;
        char[] masks=mem::new_array(char,length); defer mem::free(masks);
        check(((SdkAlpha)analysis.table[4])(analysis,kind,&bounds,masks.ptr,length)>=0,"Independent SDK returns native alpha texture bytes");
        for (uint row=0;row<height;row++) for (uint col=0;col<width;col++)
        {
            int px=bounds.left+(int)col; int py=bounds.top+(int)row;
            if (px<0 || py<0 || px>=W || py>=H) continue;
            uint at=(row*width+col)*channels; uint coverage=masks[at];
            if (kind) coverage=(coverage+masks[at+1]+masks[at+2]+1)/3;
            if (coverage) blend(&expected[py*W+px],ink,(float)coverage/255);
        }
    }
}
fn float row_offset(uint row,uint alignment,float width)
{
    float row_width=row==2 ? 12 : 24;
    return alignment==0 ? 0 : (width-row_width)/(alignment==1 ? 2.0f : 1.0f);
}
fn void reference(Interval[] expected,text::TextLine line,Source* source,text::TextRun[] styles,float x,float y,float scale,uint alignment,float width)
{
    // ABABA, 12px advances, 26px wrap: authored rows AB / AB / A.
    // Every source byte has a distinct style so backgrounds cross both row
    // boundaries; the short final row gets its own width-dependent alignment.
    for (uint i=0;i<5;i++)
    {
        uint row=i/2; float left=x+row_offset(row,alignment,width)+12*(float)(i%2);
        rectangle(expected,{left*scale,(y+20*(float)row)*scale,12*scale,20*scale},styles[i].background);
    }
    foreach (glyph : source.glyphs[:source.count])
    {
        uint i=glyph.byte_index; uint row=i/2;
        glyph_mask(expected,line,glyph,x+row_offset(row,alignment,width)+12*(float)(i%2),y+20*(float)row+16,scale,styles[i].color);
    }
    for (uint i=0;i<5;i++)
    {
        uint row=i/2; float left=x+row_offset(row,alignment,width)+12*(float)(i%2);
        // wrapped styled Scene snaps decorations in logical units before the
        // ordinary scene-to-device transform. These are authored formulas,
        // including baseline+descent*0.618 and ascent/4+baseline/2.
        float top=y+20*(float)row;
        rectangle(expected,{snap(left)*scale,snap(top+16+4*0.618f)*scale,12*scale,scale},styles[i].color);
        rectangle(expected,{snap(left)*scale,snap(top+12)*scale,12*scale,scale},styles[i].color);
    }
}
fn void? capture_case(gpu::Offscreen* device,uint alignment,uint width_mode,uint variant) @noinline
{
    uint baseline=dw::live_objects; float scale=variant ? 1.25f : 1;
    float x=30/scale; float y=4/scale;
    text::FontRegistry fonts; fonts.init()!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!;
    text::Font font=file.select("GPUI-C3-TestFont")!;
    text::TextRun[5] styles;
    foreach (i,&style : styles)
    {
        *style={.length=1,.font=font,.color=i%2 ? (color::Linear){0.04f,0.5f,0.12f,0.65f} : (color::Linear){0.6f,0.03f,0.02f,0.7f},
            .has_background=true,.background=i%2 ? (color::Linear){0.02f,0.03f,0.12f,0.35f} : (color::Linear){0.1f,0.02f,0.04f,0.3f},
            .underline=text::decoration()!,.strikethrough=text::decoration()!};
    }
    text::TextSystem system; system.init()!; text::WindowTextSystem service; service.init(&system)!;
    text::StyledWrappedLines wrapped=service.shape_text("ABABA",20,styles[..],text::paragraph_lines(text::line_wrap(26)!)!)!;
    check(wrapped.count==1,"One retained physical line supplies three authored soft rows");
    text::StyledWrappedLine retained=wrapped.lines[0].clone()!;
    text::WrappedLine layout=retained.layout()!; text::TextLine original=layout.unwrapped()!;
    Source source; original_identities(original,&source);
    text::WrapPlan plan=retained.plan()!;
    check(plan.count==3 && plan.rows[0].width==24 && plan.rows[1].width==24 && plan.rows[2].width==12,"Retained row plan matches independently authored two/two/one glyph rows");
    text::LinePaintWidth paint_width=width_mode ? text::line_paint_width(width_mode==1 ? 40 : 0)! : (text::LinePaintWidth){};
    float width=width_mode==0 ? 26 : width_mode==1 ? 40 : 0;
    Interval[] expected=mem::new_array(Interval,W*H); defer mem::free(expected);
    reference(expected,original,&source,styles[..],x,y,scale,alignment,width);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    scene.atlas.set_raster_scale(scale)!;
    text::WrappedStyledLine packet=scene.atlas.prepare_styled_wrapped_line(retained,bitcast(alignment,text::TextAlignment),0,paint_width)!;
    check(packet.plan.count==3 && packet.line.width==26 && math::abs(packet.line.height-60)<0.0001f,"Paint width preserves retained row plan and measured width/height");
    original.release()!; layout.release()!; retained.release()!; wrapped.dispose();
    service.close()!; system.close()!; file.release()!; fonts.close()!;
    check(dw::live_objects==baseline,"Every retained/native text owner retires before Scene composition and GPU readback");
    scene.styled_run(packet.line,x,y)!; scene.scale_output(scale)!;
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    compare(bytes,expected,width_mode,alignment,scale); frames++;
}
fn void? run(gpu::PixelBackend selected={})
{
    comparisons=0;mismatches=0;maximum_error=0;frames=0;maximum_interval_span=0;
    gpu::Offscreen device; gpu::open_offscreen_backend(&device,W,H,selected)!; defer device.close()!!;
    for (uint alignment=0;alignment<3;alignment++) for (uint width_mode=0;width_mode<3;width_mode++) for (uint variant=0;variant<2;variant++)
    { capture_case(&device,alignment,width_mode,variant)!; }
    io::printfn("Actual retained styled-wrapped GPU: %d frames, %d channel comparisons, %d mismatches, max ideal error%d/255, max propagated interval span%d; independent SDK glyph identities/alpha textures, authored AB/AB/A positions and background/underline/strike boxes; START/CENTER/END, fallback26 vs paint40/0, density1/1.25, source closure before Scene/GPU; phase_y0, no window. Other fonts/COLR/bidi/clipping/phase/platform qualification deferred",frames,comparisons,mismatches,maximum_error,maximum_interval_span);
}
fn int main() @if(!$defined(gpu::BACKEND_PIXEL_MATRIX))
{
    if (catch err=run()) { io::eprintfn("Styled-wrapped GPU failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}
