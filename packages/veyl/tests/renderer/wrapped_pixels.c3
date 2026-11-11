module wrapped_pixel_check;
import gpu @public, text, ui, ui::elements @public, gpui, render::color, font_fixture, std::io, std::math;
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
    float[4] linear={ink.r*a,ink.g*a,ink.b*a,a};
    float[4] slope={ink.r,ink.g,ink.b,0};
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
fn void? run()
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
    color::Linear ink={0.13f,0.57f,0.91f,0.65f};
    foreach (bool negative : {false,true})
    {
        scene.reset(); scene.reset_text()!; reference.reset()!;
        text::WrappedRun wrapped=scene.atlas.prepare_wrapped(negative ? "AB" : "ABAB",20,negative ? 13 : 19,negative ? bearing : font)!;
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
    io::printfn("Actual wrapped GPU: %d frames, %d channel comparisons, %d mismatches, max ideal error %d/255; independent unwrapped masks, moved bearing, clip and responsive Frame resize; no window",frames,comparisons,mismatches,maximum_error);
}
fn int main()
{
    if (catch err=run()) { io::eprintfn("Wrapped GPU failed: %s",err); return 1; }
    return mismatches ? 1 : 0;
}
