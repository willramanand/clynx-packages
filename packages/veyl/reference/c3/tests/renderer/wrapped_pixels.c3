module wrapped_pixel_check;
import gpu @public, text, text::backend @public, ui, ui::elements @public, gpui, render::color, font_fixture, std::io, std::math;
alias el=module ui::elements;
const W=96;
const H=80;
uint comparisons,mismatches,maximum_error,frames;
fn float mask(text::Atlas* atlas,text::Run run,int x,int y)
{
    int px=x+(int)run.offset_x; int py=y+(int)run.offset_y;
    if (px<0 || py<0 || (uint)px>=run.pixel_width || (uint)py>=run.pixel_height) return 0;
    return atlas.pixels[(run.y+(uint)py)*text::WIDTH+run.x+(uint)px]/255.0f;
}
fn void compare(char[] bytes,uint x,uint y,float alpha,color::Linear ink)
{
    float a=ink.a*alpha;
    compare_value(bytes,x,y,{ink.r*a,ink.g*a,ink.b*a,a},ink);
}
fn void compare_value(char[] bytes,uint x,uint y,color::Linear expected_value,color::Linear sensitivity)
{
    float[4] linear={expected_value.r,expected_value.g,expected_value.b,expected_value.a};
    float[4] slope={sensitivity.r,sensitivity.g,sensitivity.b,0};
    foreach (i,value : linear)
    {
        int expected=(int)math::round((i==3 ? value : color::encode_channel(value))*255);
        int actual=bytes[(sz)((y*W+x)*4)+i];
        maximum_error=math::max(maximum_error,(uint)math::abs(actual-expected)); comparisons++;
        int low=(int)math::round(color::encode_channel(math::max(value-slope[i]/510,0.0f))*255);
        int high=(int)math::round(color::encode_channel(math::min(value+slope[i]/510,1.0f))*255);
        int allowance=i==3 ? 1 : 2;
        if (i==3) { low=expected; high=expected; }
        if (actual<low-allowance || actual>high+allowance)
        {
            if (mismatches<8) io::eprintfn("Wrapped GPU pixel %d,%d channel %d: %d vs %d (%d..%d)",x,y,i,actual,expected,low-allowance,high+allowance);
            mismatches++;
        }
    }
}
fn color::Linear over(color::Linear source,color::Linear target,float coverage=1)
{
    float a=source.a*coverage;
    return {source.r*a+target.r*(1-a),source.g*a+target.g*(1-a),source.b*a+target.b*(1-a),a+target.a*(1-a)};
}
fn float reference_wave(float ox,float oy,float width,float x,float y)
{
    if (x<ox || x>=ox+width || y<oy || y>=oy+3) return 0;
    float frequency=3.14159265358979323846f*2/3;
    float phase=(x-ox)/3*frequency; float amplitude=0.8f/3;
    float derivative=math::cos(phase)*amplitude*frequency;
    float distance=((y-oy)/3-0.5f-math::sin(phase)*amplitude)*3/math::sqrt(1+derivative*derivative);
    return math::clamp(0.5f-(math::abs(distance)-0.5f),0.0f,1.0f);
}
fn void? baseline_pixels() @noinline
{
    gpu::Offscreen device; device.open(W,H)!; defer device.close()!!;
    ui::Scene* scene=mem::new(ui::Scene); defer mem::free(scene);
    text::Atlas* reference=mem::new(text::Atlas); defer mem::free(reference);
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    text::FontRegistry fonts; fonts.init()!; defer fonts.close()!!;
    text::FontFile ligatures=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!; defer ligatures.release()!!;
    text::FontFile bearings=text::font_bytes(&fonts,font_fixture::BEARING[..])!; defer bearings.release()!!;
    text::Font font=ligatures.select("GPUI-C3-LigatureFont")!;
    text::Font bearing=bearings.select("GPUI-C3-BearingFont")!;
    text::TextSystem retained_system; retained_system.init()!; defer retained_system.close()!!;
    color::Linear ink={0.13f,0.57f,0.91f,0.65f};
    foreach (bool negative : {false,true})
    foreach (bool retained : {false,true})
    {
        scene.reset(); scene.reset_text()!; reference.reset()!;
        text::WrappedRun wrapped;
        if (retained)
        {
            text::FontId id=retained_system.font_id(negative ? bearing : font)!;
            text::TextLine original=retained_system.layout_line(negative ? "AB" : "ABAB",20,id)!;
            text::WrappedLine rows=original.wrap(text::line_wrap(negative ? 13 : 19)!)!;
            retained_system.clear()!;
            wrapped=scene.atlas.prepare_wrapped_line(rows)!;
            rows.release()!; original.release()!;
        }
        else { wrapped=scene.atlas.prepare_wrapped(negative ? "AB" : "ABAB",20,negative ? 13 : 19,negative ? bearing : font)!; }
        // Exercise clipping that removes some first-row ink and spans both rows.
        ui::Rect clip={10,14,70,40};
        scene.@clip(clip) { scene.shaped_run(wrapped.run,12,10,ink)!; }!;
        text::Run first=reference.prepare(negative ? "A" : "AB",20,negative ? bearing : font)!;
        text::Run second=negative ? reference.prepare("B",20,bearing)! : first;
        device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
        {
            int px=(int)x-12; int py=(int)y-10;
            float alpha=mask(reference,first,px,py);
            float below=mask(reference,second,px,py-20);
            alpha=below+alpha*(1-below);
            if (!clip.contains(x+0.5f,y+0.5f)) alpha=0;
            compare(bytes,x,y,alpha,ink);
        }
    }
    gpui::App app; app.init()!; defer app.close()!!;
    el::Tree tree; tree.init(&app)!; defer tree.close()!!;
    foreach (bool narrow : {true,false})
    {
        float width=narrow ? 19 : 40;
        tree.@frame({12,10,width,60},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
        {
            (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).shaped_label("ABAB",20,ink).font(font).text_wrap())!;
            frame.finish()!;
        }!;
        reference.reset()!;
        text::Run original=reference.prepare(narrow ? "AB" : "ABAB",20,font)!;
        device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
        ui::Rect clip={12,10,width,60};
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
        {
            int px=(int)x-12; int py=(int)y-10;
            float alpha=mask(reference,original,px,py);
            if (narrow)
            {
                float below=mask(reference,original,px,py-20);
                alpha=below+alpha*(1-below);
            }
            if (!clip.contains(x+0.5f,y+0.5f)) alpha=0;
            compare(bytes,x,y,alpha,ink);
        }
    }
    text::FontFile narrow_font=text::font_bytes(&fonts,font_fixture::NARROW[..])!; defer narrow_font.release()!!;
    text::FontFile wide_font=text::font_bytes(&fonts,font_fixture::WIDE[..])!; defer wide_font.release()!!;
    text::Font a=narrow_font.select("GPUI-C3-TestFont")!; text::Font b=wide_font.select("GPUI-C3-TestFont")!;
    color::Linear red={0.7f,0.1f,0.2f,0.7f}; color::Linear green={0.1f,0.8f,0.3f,0.65f}; color::Linear blue={0.04f,0.2f,0.8f,0.65f};
    color::Linear bg_a={0.03f,0.04f,0.06f,0.35f}; color::Linear bg_b={0.06f,0.04f,0.03f,0.4f};
    text::TextRun[4] styles;
    foreach (i,&style : styles) *style={.length=1,.font=i%2 ? b : a,.color=i%2 ? green : red,.has_background=true,.background=i%2 ? bg_b : bg_a,.underline=text::decoration(1,true)!.tint(blue)!,.strikethrough=text::decoration()!};
    foreach (el::TextAlign alignment : {el::TextAlign.START,el::TextAlign.CENTER,el::TextAlign.END})
    {
        float width=alignment==el::TextAlign.CENTER ? 34 : 32;
        float shift=alignment==el::TextAlign.START ? 0 : 2;
        tree.@frame({12,10,width,60},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
        {
            el::Element description=el::box((el::Key)2,0).height(el::content()).styled_label("ABAB",20,styles[..]).text_wrap().line_height(20); description.text_alignment=alignment;
            (void)frame.add(frame.root()!,description)!; frame.finish()!;
        }!;
        reference.reset()!; text::Run ga=reference.prepare("A",20,a)!; text::Run gb=reference.prepare("B",20,b)!;
        device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
        ui::Rect clip={12,10,width,60};
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
        {
            float px=x+0.5f; float py=y+0.5f; color::Linear expected={};
            for (uint row=0;row<2;row++)
            {
                float ox=12+shift; float oy=10+20*(float)row;
                if (((ui::Rect){ox,oy,12,20}).contains(px,py)) expected=over(bg_a,expected);
                if (((ui::Rect){ox+12,oy,18,20}).contains(px,py)) expected=over(bg_b,expected);
            }
            for (uint row=0;row<2;row++)
            {
                int mx=(int)x-12-(int)shift; int my=(int)y-10-20*(int)row;
                expected=over(red,expected,mask(reference,ga,mx,my)); expected=over(green,expected,mask(reference,gb,mx-12,my));
            }
            for (uint row=0;row<2;row++)
            {
                float ox=12+shift; float oy=10+20*(float)row;
                expected=over(blue,expected,reference_wave(ox,oy+18,30,px,py));
                if (((ui::Rect){ox,oy+12,12,1}).contains(px,py)) expected=over(red,expected);
                if (((ui::Rect){ox+12,oy+12,18,1}).contains(px,py)) expected=over(green,expected);
            }
            if (!clip.contains(px,py)) expected={};
            compare_value(bytes,x,y,expected,{1,1,1,0});
        }
    }
    scene.reset(); scene.reset_text()!; reference.reset()!;
    text::WrappedRun oversized=scene.atlas.prepare_wrapped("ABAB",20,10,font,{},0,text::TextAlignment.END)!;
    scene.shaped_run(oversized.run,20,10,ink)!;
    text::Run original=reference.prepare("AB",20,font)!;
    device.capture(scene.paint(),bytes,scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float alpha=mask(reference,original,(int)x-12,(int)y-10);
        float below=mask(reference,original,(int)x-12,(int)y-30);
        compare(bytes,x,y,below+alpha*(1-below),ink);
    }
    tree.@frame({12,10,19,70},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).shaped_label("AB\n\nAB",20,ink).font(font).line_height(20).text_wrap())!; frame.finish()!;
    }!;
    reference.reset()!; text::Run ab=reference.prepare("AB",20,font)!;
    device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float alpha=mask(reference,ab,(int)x-12,(int)y-10);
        float last=mask(reference,ab,(int)x-12,(int)y-50);
        compare(bytes,x,y,last+alpha*(1-last),ink);
    }
    text::LineOptions phase_options=text::line_options(20.5f)!;
    tree.@frame({12,10,20,70},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).shaped_label("AB\nAB",20,ink).font(font).line_height(20.5f).text_wrap())!; frame.finish()!;
    }!;
    char[W*H] phase_reference;
    text::backend::Layout native_line; defer native_line.close();
    if (!native_line.open_font("AB",20,font) || !native_line.configure("AB",phase_options) || !native_line.raster(phase_reference[..],W,H,12,10) || !native_line.raster(phase_reference[..],W,H,12,30.5f)) return gpu::RENDER_FAILED~;
    native_line.close();
    device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++) compare(bytes,x,y,phase_reference[y*W+x]/255.0f,ink);
    text::TextRun[3] paragraph_styles={{.length=1,.font=a,.color=red,.has_background=true,.background=bg_a,.underline=text::decoration(1,true)!.tint(blue)!},
                                      {.length=1,.font=a,.color=blue},
                                      {.length=1,.font=b,.color=green,.has_background=true,.background=bg_b,.underline=text::decoration(1,true)!.tint(blue)!,.strikethrough=text::decoration()!}};
    tree.@frame({12,10,24,70},el::box((el::Key)1,0).column(0,0).clip();el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).styled_label("A\nB",20,paragraph_styles[..]).line_height(20).text_align(el::TextAlign.END))!; frame.finish()!;
    }!;
    reference.reset()!; text::Run aa=reference.prepare("A",20,a)!; text::Run bb=reference.prepare("B",20,b)!;
    device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float px=x+0.5f; float py=y+0.5f; color::Linear expected={};
        if (((ui::Rect){24,10,12,20}).contains(px,py)) expected=over(bg_a,expected);
        if (((ui::Rect){18,30,18,20}).contains(px,py)) expected=over(bg_b,expected);
        expected=over(red,expected,mask(reference,aa,(int)x-24,(int)y-10));
        expected=over(green,expected,mask(reference,bb,(int)x-18,(int)y-30));
        expected=over(blue,expected,reference_wave(24,28,12,px,py));
        expected=over(blue,expected,reference_wave(18,48,18,px,py));
        if (((ui::Rect){18,42,18,1}).contains(px,py)) expected=over(green,expected);
        if (!((ui::Rect){12,10,24,70}).contains(px,py)) expected={};
        compare_value(bytes,x,y,expected,{1,1,1,0});
    }

}
fn void? overflow_pixels() @noinline
{
    gpu::Offscreen device; device.open(W,H)!; defer device.close()!!;
    text::Atlas* reference=mem::new(text::Atlas); defer mem::free(reference);
    char[] bytes=mem::new_array(char,W*H*4); defer mem::free(bytes);
    gpui::App app; app.init()!; defer app.close()!!;
    text::FontRegistry fonts; fonts.init()!; defer fonts.close()!!;
    text::FontFile ligatures=text::font_bytes(&fonts,font_fixture::LIGATURE[..])!; defer ligatures.release()!!;
    text::FontFile narrow_font=text::font_bytes(&fonts,font_fixture::NARROW[..])!; defer narrow_font.release()!!;
    text::FontFile wide_font=text::font_bytes(&fonts,font_fixture::WIDE[..])!; defer wide_font.release()!!;
    text::Font font=ligatures.select("GPUI-C3-LigatureFont")!;
    text::Font a=narrow_font.select("GPUI-C3-TestFont")!; text::Font b=wide_font.select("GPUI-C3-TestFont")!;
    color::Linear ink={0.13f,0.57f,0.91f,0.65f};
    color::Linear red={0.7f,0.1f,0.2f,0.7f}; color::Linear green={0.1f,0.8f,0.3f,0.65f}; color::Linear blue={0.04f,0.2f,0.8f,0.65f};
    color::Linear bg_a={0.03f,0.04f,0.06f,0.35f}; color::Linear bg_b={0.06f,0.04f,0.03f,0.4f};
    el::Tree tree; tree.init(&app)!; defer tree.close()!!;
    text::TextOverflow overflow=text::text_overflow(text::TruncateFrom.END,"A")!;
    foreach (bool narrow : {true,false})
    {
        float width=narrow ? 31 : 60;
        tree.@frame({12,10,width,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
        {
            (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).shaped_label("ABABAB",20,ink).font(font).line_height(20).text_overflow(overflow))!; frame.finish()!;
        }!;
        reference.reset()!; text::Run expected=reference.prepare(narrow ? "AA" : "ABABAB",20,font)!;
        device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
        for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
        {
            float alpha=mask(reference,expected,(int)x-12,(int)y-10);
            if (!((ui::Rect){12,10,width,20}).contains(x+0.5f,y+0.5f)) alpha=0;
            compare(bytes,x,y,alpha,ink);
        }
    }
    tree.@frame({12,10,19,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).shaped_label("AB\n\nAB",20,ink).font(font).line_height(20).text_wrap().line_clamp(2))!; frame.finish()!;
    }!;
    reference.reset()!; text::Run visible=reference.prepare("AB",20,font)!;
    device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float alpha=mask(reference,visible,(int)x-12,(int)y-10);
        if (!((ui::Rect){12,10,19,40}).contains(x+0.5f,y+0.5f)) alpha=0;
        compare(bytes,x,y,alpha,ink);
    }
    tree.@frame({12,10,36,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).shaped_label("A\nABAB\nB",20,ink).font(font).line_height(20).text_wrap().line_clamp(2).text_overflow(overflow))!; frame.finish()!;
    }!;
    reference.reset()!; text::Run top=reference.prepare("A",20,font)!; text::Run bottom=reference.prepare("ABA",20,font)!;
    device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float alpha=mask(reference,top,(int)x-12,(int)y-10);
        float second=mask(reference,bottom,(int)x-12,(int)y-30); alpha=second+alpha*(1-second);
        if (!((ui::Rect){12,10,36,40}).contains(x+0.5f,y+0.5f)) alpha=0;
        compare(bytes,x,y,alpha,ink);
    }
    text::TextRun[2] overflow_styles={{.length=2,.font=a,.color=red,.has_background=true,.background=bg_a,.underline=text::decoration()!.tint(blue)!},
                                     {.length=4,.font=b,.color=green,.has_background=true,.background=bg_b,.strikethrough=text::decoration()!}};
    tree.@frame({12,10,40,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,0).height(el::content()).styled_label("ABABAB",20,overflow_styles[..]).line_height(20).text_align(el::TextAlign.END).text_overflow(overflow))!; frame.finish()!;
    }!;
    reference.reset()!; text::Run prefix=reference.prepare("AB",20,a)!; text::Run affix=reference.prepare("A",20,b)!;
    device.capture(tree.quads()!,bytes,tree.state.scene.atlas.data(),{},(color::Linear){0,0,0,0})!; frames++;
    for (uint y=0;y<H;y++) for (uint x=0;x<W;x++)
    {
        float px=x+0.5f; float py=y+0.5f; color::Linear expected={};
        if (((ui::Rect){10,10,24,20}).contains(px,py)) expected=over(bg_a,expected);
        if (((ui::Rect){34,10,18,20}).contains(px,py)) expected=over(bg_b,expected);
        expected=over(red,expected,mask(reference,prefix,(int)x-10,(int)y-10));
        expected=over(green,expected,mask(reference,affix,(int)x-34,(int)y-10));
        if (((ui::Rect){10,28,24,1}).contains(px,py)) expected=over(blue,expected);
        if (((ui::Rect){34,22,18,1}).contains(px,py)) expected=over(green,expected);
        if (!((ui::Rect){12,10,40,20}).contains(px,py)) expected={};
        compare_value(bytes,x,y,expected,{1,1,1,0});
    }
 }
fn void? run()
{
    baseline_pixels()!;
    overflow_pixels()!;
    io::printfn("Actual wrapped GPU: %d frames, %d channel comparisons, %d mismatches, max ideal error %d/255; independent masks, retained originals after font clear, moved bearing, clip, responsive overflow/clamp and Frame resize; no window",frames,comparisons,mismatches,maximum_error);
}
fn int main()
{
    if (catch err=run()) { io::eprintfn("Wrapped GPU failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}
