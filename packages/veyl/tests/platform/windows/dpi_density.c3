// Authored metric outline + independent typed SDK mask oracle. Headless only.
module native_dpi_density_checks;
import text @public,text::backend @public,ui,gpui,ui::elements @public;
import platform::windows::dwrite @public,font_fixture,dpi_density_checks,std::math,std::io;
alias checks=module dpi_density_checks;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
extern fn int dpi_metric_mask(char* path,uint length,float em,float density,float x,float y,uint width,uint height,char* output);
const FIXTURE="C:/repos/gpui-c3/tests/data/fonts/original-metrics.ttf";
struct Ink { uint left,top,right,bottom,count; ulong sum,hash; }
fn Ink ink(text::Atlas* atlas,text::Run run)
{
    Ink result={.left=uint::max,.top=uint::max};
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++)
    {
        uint byte=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
        result.hash+=(ulong)byte*((ulong)y*run.pixel_width+x+1);
        result.sum+=byte;
        if (!byte) continue;
        result.left=math::min(result.left,x); result.top=math::min(result.top,y);
        result.right=math::max(result.right,x+1); result.bottom=math::max(result.bottom,y+1); result.count++;
    }
    return result;
}
fn void sdk_mask(text::Atlas* atlas,text::Run run,float size)
{
    char[] expected=mem::new_array(char,(sz)run.pixel_width*run.pixel_height); defer mem::free(expected);
    checks::check(dpi_metric_mask(FIXTURE.ptr,(uint)FIXTURE.len,size,run.pixel_scale(),run.offset_x,run.offset_y,run.pixel_width,run.pixel_height,expected.ptr)!=0,"Independent SDK opens authored font and produces a fresh density glyph mask");
    uint differences=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++)
    { if (atlas.pixels[(run.y+y)*text::WIDTH+run.x+x]!=expected[y*run.pixel_width+x]) differences++; }
    if (differences) io::printfn("Density SDK mismatch: size%.3f scale%.3f %d bytes, origin%.3f,%.3f",size,run.pixel_scale(),differences,run.offset_x,run.offset_y);
    checks::check(!differences,"Entire Atlas mask matches independently authored SDK glyph run, without resized prior pixels");
}
fn void atlas_density(text::Font font) @noinline
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    float[4] scales={1,1.5f,2,1}; Ink first,previous;
    foreach (i,scale : scales)
    {
        atlas.set_raster_scale(scale)!!;
        text::Run run=atlas.prepare("m",20,font)!!; Ink actual=ink(atlas,run);
        checks::check(run.width==20 && run.height==20 && run.pixel_scale()==scale,"Density changes preserve authored logical 20px advance/line height");
        // Fixture m contour is [50,950]x[0,700] at1000 UPM, not its advance box.
        // Antialias support may occupy at most one quantized pixel at each edge.
        float exact_w=18*scale; float exact_h=14*scale;
        uint w=actual.right-actual.left; uint h=actual.bottom-actual.top;
        checks::check(actual.count && (float)w>=exact_w && (float)w<=math::ceil(exact_w)+2 && (float)h>=exact_h && (float)h<=math::ceil(exact_h)+2,"Actual nonzero ink bounds follow authored outline dimensions, not bitmap allocation dimensions");
        sdk_mask(atlas,run,20);
        if (!i) { first=actual; }
        else if (i<3) { checks::check(actual.count>previous.count && actual.sum>previous.sum && w>previous.right-previous.left && h>previous.bottom-previous.top,"Fresh physical ink area and bounds increase at1.5x/2x"); }
        else { checks::check(actual.hash==first.hash && actual.sum==first.sum && actual.count==first.count,"Returning to1x regenerates exactly the original physical mask"); }
        io::printfn("Density ink %.1fx: %dx%d nonzero=%d sum=%d",scale,w,h,actual.count,actual.sum);
        previous=actual;
    }
    atlas.set_raster_scale(2)!!;
    text::Run maximum=atlas.prepare("m",128,font)!!;
    checks::check(maximum.width==128 && maximum.height==128 && maximum.pixel_width>=256 && maximum.pixel_height>=256,"Largest logical font remains128 while physical mask density reaches256px em");
    sdk_mask(atlas,maximum,128);
    checks::check(ink(atlas,maximum).count>40000,"Logical128@2 contains full native outline ink, not an empty or clipped allocation");
    atlas.set_raster_scale(1.5f)!!;
    sdk_mask(atlas,atlas.prepare("m",15.5f,font)!!,15.5f);
}
fn void paragraph_mask(text::Atlas* atlas,text::Run run,float size,float line_height)
{
    sz area=(sz)run.pixel_width*run.pixel_height;
    char[] first=mem::new_array(char,area); defer mem::free(first);
    char[] second=mem::new_array(char,area); defer mem::free(second);
    float centered=(line_height-size)/2;
    checks::check(dpi_metric_mask(FIXTURE.ptr,(uint)FIXTURE.len,size,run.pixel_scale(),run.offset_x,run.offset_y+centered,run.pixel_width,run.pixel_height,first.ptr)!=0 && dpi_metric_mask(FIXTURE.ptr,(uint)FIXTURE.len,size,run.pixel_scale(),run.offset_x,run.offset_y+centered+line_height,run.pixel_width,run.pixel_height,second.ptr)!=0,"Independent SDK masks preserve separate physical baselines for fractional line height");
    uint differences=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++)
    {
        uint index=y*run.pixel_width+x; uint coverage=first[index]; coverage=second[index]+coverage*(255-second[index])/255;
        if (atlas.pixels[(run.y+y)*text::WIDTH+run.x+x]!=coverage) differences++;
    }
    if (differences) io::printfn("Paragraph density SDK mismatch scale%.3f: %d",run.pixel_scale(),differences);
    checks::check(!differences,"Flattened paragraph mask equals independently placed native glyphs at each density/fractional phase");
}
fn void layered_density(text::Font font,text::Font color_font) @noinline
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    float[4] scales={1,1.5f,2,1}; ulong[3] first_hash,prior_sum;
    text::ColorRun previous;
    foreach (i,scale : scales)
    {
        atlas.set_raster_scale(scale)!!;
        if (i) checks::check(checks::@fault_is(atlas.color_snapshot(previous),text::STALE_COLOR_RUN),"Density reset expires previously copied color mask identities");
        text::TextRun[1] styles={{.length=1,.font=font,.color=ui::rgb(0xffffff)}};
        text::StyledLine styled=atlas.prepare_styled("m",20,styles[..])!!;
        checks::check(styled.count==1 && styled.width==20 && styled.height==20,"Styled mask keeps logical metrics at each physical density");
        sdk_mask(atlas,styled.layers[0].run,20);
        text::ParagraphRun paragraph=atlas.prepare_paragraph("m\nm",20,100,font,text::line_options(25.5f)!!,false)!!;
        checks::check(paragraph.plan.count==2 && paragraph.run.width==20 && paragraph.run.height==51 && paragraph.plan.rows[1].y==25.5f,"Fractional paragraph rows and logical metrics stay unchanged across density transitions");
        paragraph_mask(atlas,paragraph.run,20,25.5f);
        text::TextRun[1] colored={{.length=2,.font=color_font,.color=ui::rgb(0xffffff)}};
        text::ColorRun token=atlas.prepare_colored("AB",20,100,colored[..])!!;
        text::ColorText color=atlas.color_snapshot(token)!!;
        checks::check(color.count==3 && color.width==18 && color.height==20,"Flat COLR original ligature preserves three layers and logical dimensions");
        foreach (j,layer : color.layers[:color.count])
        {
            Ink actual=ink(atlas,layer.run);
            checks::check(layer.run.pixel_scale()==scale && actual.count>0,"Every COLR intrinsic/foreground layer contains fresh physical-density ink");
            if (!i) { first_hash[j]=actual.hash; }
            else if (i<3) { checks::check(actual.sum>prior_sum[j],"Independent COLR layer coverage grows with physical density"); }
            else { checks::check(actual.hash==first_hash[j],"Return1x restores exact intrinsic/foreground color-layer coverage"); }
            prior_sum[j]=actual.sum;
        }
        previous=token;
    }
}
fn void? field(el::Tree* tree,text::Font font)
{
    tree.@frame({10,20,400,90},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    { (void)frame.add(frame.root()!,el::box((el::Key)2,40).text_field((ui::Action)1,"m0",15.5f,{1,1},ui::rgb(0xffffff)).font(font))!; frame.finish()!; }!;
}
fn void editor_density(text::Font font) @noinline
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    float[4] scales={1,1.5f,2,1}; ui::Rect original; el::ElementId identity;
    el::Key[2] path={(el::Key)1,(el::Key)2}; ulong first_hash=0;
    foreach (i,scale : scales)
    {
        tree.set_scale(scale)!!; field(&tree,font)!!;
        el::ElementId id=tree.find(path[..])!!; ui::Rect caret=tree.text_caret(id)!!;
        if (!i) { original=caret; identity=id; }
        checks::check(id.equals(identity) && caret.x==original.x && caret.y==original.y && caret.width==original.width && caret.height==original.height && caret.height==15.5f,"Committed editor identity, caret and fractional logical font remain unchanged across densities");
        checks::check(tree.text_hit(id,25.5f,caret.y+7)!!.offset==1,"Logical caret hit remains independent of physical density");
        text::Atlas* committed=&tree.state.scene.atlas;
        checks::check(committed.raster_scale()==scale && committed.count>0,"Tree commits a freshly prepared Atlas at the requested physical density");
        Ink actual=ink(committed,committed.cache[0].run);
        if (!i) first_hash=actual.hash;
        if (i==3) checks::check(actual.hash==first_hash,"Return1x editor regenerates the original fractional mask");
    }
    tree.close()!!; app.close()!!;
}
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    text::FontFile color_file=text::font_bytes(&fonts,font_fixture::COLOR[..])!!;
    text::Font color=color_file.select("GPUI-C3-ColorFont")!!;
    atlas_density(font); layered_density(font,color); editor_density(font);
    color_file.release()!!; file.release()!!; fonts.close()!!;
    checks::check(dw::live_objects==baseline,"Native density masks/editor release all retained DirectWrite owners");
    io::printn("Native DPI density passed: independent SDK masks, actual ink growth1/1.5/2/return1,128logical@2 and stable fractional editor metrics/caret; no windows");
}
