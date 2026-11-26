// Independent authored component glyphs and palette bytes, never atlas output,
// provide the oracle for the existing offscreen grayscale-mask shader.
module color_pixel_check;
import gpu @public, text, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, ui, ui::elements @public, gpui, render::color, font_fixture, std::io, std::math;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
const W=96;
const H=80;
uint comparisons,mismatches,maximum_error,frames;
color::Linear foreground={0.03f,0.07f,0.4f,0.6f};
color::Linear background={0.1f,0.04f,0.02f,0.3f};
struct Interval { color::Linear ideal,low,high; }
struct Reference { dw::GlyphRun run; uint calls; }
struct Fixture
{
    String source; String[4] rows; uint count,palette,limit;
    float width,height,opacity;
    text::TextAlignment alignment;
    bool wrap,rich,tree,overflow,clipped,spans;
}
fn int component(dw::Callback* callback,void* context,float x,float y,uint measuring,dw::GlyphRun* ignored,void* description,dw::Object* effect)
{
    Reference* reference=context; reference.calls++;
    return dw::draw_fault(callback,dw::analyse_glyphs(callback,x,y,measuring,&reference.run));
}
fn void blend(Interval* target,color::Linear ink,float coverage,bool uncertain)
{
    float a=coverage*ink.a;
    float lower=math::max(coverage-(uncertain ? 1.0f/510 : 0),0.0f)*ink.a;
    float upper=math::min(coverage+(uncertain ? 1.0f/510 : 0),1.0f)*ink.a;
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
fn color::Linear palette_color(uint palette,uint layer)
{
    if (layer==2) return foreground;
    uint[4] bytes=palette ? (layer ? (uint[4]){160,60,190,255} : (uint[4]){200,180,30,192}) : (layer ? (uint[4]){20,210,80,128} : (uint[4]){80,40,220,255});
    return {color::decode_channel((float)bytes[0]/255),color::decode_channel((float)bytes[1]/255),color::decode_channel((float)bytes[2]/255),(float)bytes[3]/255};
}
fn float authored_width(String value,bool wide=false)
{
    float result=0;
    for (sz i=0;i<value.len;i++)
    {
        if (value[i]=='A' && i+1<value.len && value[i+1]=='B') { result+=18; i++; }
        else { result+=wide && value[i]=='B' ? 18 : 12; }
    }
    return result;
}
fn float shift(Fixture fixture,float width)
{
    return fixture.alignment==text::TextAlignment.END ? fixture.width-width : fixture.alignment==text::TextAlignment.CENTER ? (fixture.width-width)/2 : 0;
}
fn void? reference_pixels(Interval[] expected,Fixture fixture,text::Font font,text::Font ordinary) @noinline
{
    text::backend::Layout layout; defer layout.close();
    if (!layout.open_font("AB",20,font) || !layout.configure("AB",text::line_options(fixture.height)!)) return text::TEXT_FAILED~;
    dw::Layout* native=layout.state; dw::Object* face; defer dw::release(&face);
    if (!native.face(&face)) return text::TEXT_FAILED~;
    text::backend::Layout wide_layout; defer wide_layout.close();
    if (!wide_layout.open_font("B",20,ordinary) || !wide_layout.configure("B",text::line_options(fixture.height)!)) return text::TEXT_FAILED~;
    dw::Layout* wide_native=wide_layout.state; dw::Object* wide_face; defer dw::release(&wide_face);
    if (!wide_native.face(&wide_face)) return text::TEXT_FAILED~;
    char[] mask=mem::new_array(char,W*H); defer mem::free(mask);
    if (fixture.rich) for (uint row=0;row<fixture.count;row++)
    {
        float width=authored_width(fixture.rows[row],fixture.spans);
        ui::Rect rect={12+shift(fixture,width),10+(float)row*fixture.height,width,fixture.height};
        color::Linear ink=background; ink.a*=fixture.opacity;
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++) if (rect.contains(x+0.5f,y+0.5f)) blend(&expected[y*W+x],ink,1,false);
    }
    for (uint row=0;row<fixture.count;row++)
    {
        String value=fixture.rows[row]; float ox=12+shift(fixture,authored_width(value,fixture.spans));
        for (sz i=0;i<value.len;i++)
        {
            bool ligature=value[i]=='A' && i+1<value.len && value[i+1]=='B';
            bool colored=value[i]=='A'; uint pieces=colored ? 3 : 1;
            for (uint part=0;part<pieces;part++)
            {
                foreach (&byte : mask) *byte=0;
                ushort glyph=(ushort)(colored ? (ligature ? 8 : 5)+part : 3);
                bool wide=fixture.spans && !colored;
                float advance=ligature || wide ? 18 : 12;
                dw::Layout* chosen=wide ? wide_native : native;
                Reference authored={.run={wide ? wide_face : face,20,1,&glyph,&advance,null,0,0}};
                dw::CallbackTable table=dw::callback_table; table.glyphs=&component;
                dw::Callback callback={.table=&table,.factory=chosen.factory,.bitmap=mask.ptr,.width=W,.height=H,.refs=1,.active=true};
                int drawn=((dw::Draw)chosen.layout.table[slots::IDWRITETEXTLAYOUT_DRAW])(chosen.layout,&authored,&callback,ox,10+(float)row*fixture.height);
                callback.active=false;
                if (drawn<0 || callback.draw_error || authored.calls!=1) return text::TEXT_FAILED~;
                color::Linear ink=colored ? palette_color(fixture.palette,part) : foreground; ink.a*=fixture.opacity;
                foreach (pixel,byte : mask) if (byte) blend(&expected[pixel],ink,(float)byte/255,true);
            }
            ox+=ligature || (fixture.spans && !colored) ? 18 : 12;
            if (ligature) i++;
        }
    }
    if (fixture.rich) for (uint row=0;row<fixture.count;row++)
    {
        float width=authored_width(fixture.rows[row],fixture.spans); float ox=12+shift(fixture,width); float oy=10+(float)row*fixture.height;
        ui::Rect underline={ox,oy+18,width,1}; ui::Rect strike={ox,oy+12,width,1};
        color::Linear ink=foreground; ink.a*=fixture.opacity;
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
        {
            if (underline.contains(x+0.5f,y+0.5f)) blend(&expected[y*W+x],ink,1,false);
            if (strike.contains(x+0.5f,y+0.5f)) blend(&expected[y*W+x],ink,1,false);
        }
    }
}
fn Fixture fixture(uint index)
{
    Fixture result={.source="AB",.rows={"AB","","",""},.count=1,.width=19,.height=20,.opacity=1};
    switch (index)
    {
        case 1: result.palette=1; result.opacity=0.5f;
        case 2: result.source="ABB"; result.rows[0]="ABB"; result.width=31;
        case 3: result.source="ABAB"; result.rows={"AB","AB","",""}; result.count=2; result.wrap=true;
        case 4: result.source="ABAB"; result.rows={"AB","AB","",""}; result.count=2; result.wrap=true; result.width=10; result.alignment=text::TextAlignment.END; result.clipped=true;
        case 5: result.source="AB\nAB"; result.rows={"AB","AB","",""}; result.count=2; result.height=20.5f; result.width=22; result.alignment=text::TextAlignment.CENTER;
        case 6: result.source="AB\n\nAB"; result.rows={"AB","","AB",""}; result.count=3; result.height=20.5f; result.palette=1;
        case 7: result.source="AB\nAB\nAB"; result.rows={"AB","AB","",""}; result.count=2; result.limit=2; result.tree=true;
        case 8: result.source="ABAB"; result.rows[0]="ABAB"; result.wrap=true; result.limit=1; result.clipped=true;
        case 9: result.source="ABABAB"; result.rows={"A","A","",""}; result.count=2; result.wrap=true; result.limit=2; result.tree=true; result.overflow=true;
        case 10: result.source="ABAB"; result.rows={"AB","AB","",""}; result.count=2; result.wrap=true; result.rich=true; result.tree=true; result.palette=1;
        case 11: result.source="ABB"; result.rows[0]="ABB"; result.width=37; result.tree=true; result.spans=true;
        case 12: result.source="AB\nAB"; result.rows={"AB","AB","",""}; result.count=2; result.height=21;
        case 13: result.source="ABAB"; result.rows={"AB","AB","",""}; result.count=2; result.height=21; result.wrap=true;
        default:
    }
    return result;
}
fn void compare(char[] bytes,Interval[] expected,Fixture fixture,uint index)
{
    ui::Rect clip={12,10,fixture.width,(float)fixture.count*fixture.height};
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        Interval value=expected[y*W+x];
        if ((fixture.clipped || fixture.tree) && !clip.contains(x+0.5f,y+0.5f)) value={};
        float[4] ideal={value.ideal.r,value.ideal.g,value.ideal.b,value.ideal.a};
        float[4] low={value.low.r,value.low.g,value.low.b,value.low.a};
        float[4] high={value.high.r,value.high.g,value.high.b,value.high.a};
        for (uint c=0;c<4;c++)
        {
            int target=(int)math::round((c==3 ? ideal[c] : color::encode_channel(ideal[c]))*255);
            int lower=(int)math::round((c==3 ? low[c] : color::encode_channel(low[c]))*255)-(c==3 ? 1 : 2);
            int upper=(int)math::round((c==3 ? high[c] : color::encode_channel(high[c]))*255)+(c==3 ? 1 : 2);
            int actual=bytes[(y*W+x)*4+c]; comparisons++; maximum_error=math::max(maximum_error,(uint)math::abs(actual-target));
            if (actual<lower || actual>upper)
            {
                if (mismatches<8) io::eprintfn("Color GPU case %d pixel %d,%d channel %d: %d vs %d (%d..%d)",index,x,y,c,actual,target,lower,upper);
                mismatches++;
            }
        }
    }
}
fn void? capture_case(gpu::Offscreen* device,text::Font font,text::Font ordinary,uint index) @noinline
{
    Fixture selected=fixture(index);
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene); scene.reset_text()!;
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    Interval[] expected=mem::new_array(Interval,W*H); defer mem::free(expected);
    text::TextRun[1] styles={{.length=(uint)selected.source.len,.font=font,.color=foreground}};
    if (selected.rich) { styles[0].has_background=true; styles[0].background=background; styles[0].underline=text::decoration()!; styles[0].strikethrough=text::decoration()!; }
    if (selected.tree)
    {
        gpui::App app; app.init()!; defer app.close()!!;
        el::Tree tree; tree.init(&app)!; defer tree.close()!!;
        tree.@frame({12,10,selected.width,65},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
        {
            el::Element description=el::box((el::Key)2,0).height(el::content()).shaped_label(selected.source,20,foreground).font(font).line_height(selected.height).color_glyphs(true,selected.palette);
            if (selected.rich) description=description.styled_label(selected.source,20,styles[..]);
            if (selected.spans) { text::FontRun[2] fonts={{2,font},{1,ordinary}}; description=description.font_runs(fonts[..]); }
            description=description.text_wrap(selected.wrap).line_clamp(selected.limit);
            if (selected.overflow) description=description.text_overflow(text::text_overflow(text::TruncateFrom.END,"A")!);
            (void)frame.add(frame.root()!,description)!; frame.finish()!;
        }!;
        if (selected.overflow && (String)tree.state.scene.atlas.strings[:tree.state.scene.atlas.string_count]!="AA") return text::TEXT_FAILED~;
        device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    }
    else
    {
        text::ColorRun run=scene.atlas.prepare_colored(selected.source,20,selected.width,styles[..],text::line_options(selected.height)!,selected.wrap,selected.alignment,selected.limit,selected.palette)!;
        if (selected.clipped) { scene.@clip({12,10,selected.width,(float)selected.count*selected.height}) { scene.color_run(run,12,10,selected.opacity)!; }!; }
        else { scene.color_run(run,12,10,selected.opacity)!; }
        device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!;
    }
    reference_pixels(expected,selected,font,ordinary)!; compare(bytes,expected,selected,index); frames++;
}
fn void? run(gpu::PixelBackend selected={})
{
    comparisons=0;mismatches=0;maximum_error=0;frames=0;
    gpu::Offscreen device; gpu::open_offscreen_backend(&device,W,H,selected)!; defer device.close()!!;
    text::FontRegistry registry; registry.init()!; defer registry.close()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::COLOR[..])!; defer file.release()!!;
    text::Font font=file.select("GPUI-C3-ColorFont")!;
    text::FontFile wide=text::font_bytes(&registry,font_fixture::WIDE[..])!; defer wide.release()!!;
    text::Font ordinary=wide.select("GPUI-C3-TestFont")!;
    uint baseline=dw::live_objects;
    for (uint i=0;i<14;i++) capture_case(&device,font,ordinary,i)!;
    if (dw::live_objects!=baseline) return text::TEXT_FAILED~;
    io::printfn("Actual color GPU: %d frames, %d channel comparisons, %d mismatches, max ideal error %d/255; independent authored components/palettes, current foreground, mixed monochrome, clipping/alignment/wrap/LF/clamp/overflow/rich paint/opacity; no window",frames,comparisons,mismatches,maximum_error);
}
fn int main() @if(!$defined(gpu::BACKEND_PIXEL_MATRIX))
{
    if (catch err=run()) { io::eprintfn("Color GPU failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}
