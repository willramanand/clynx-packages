module native_line_checks;
import text @public, text::backend @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public;
import font_fixture, styled_text_checks, gpui, ui, ui::elements @public, std::io, std::math, libc;
alias dw=module platform::windows::dwrite;
alias slots=module platform::windows::dwrite::slots;
alias el=module ui::elements;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("NATIVE LINE V142 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn ulong coverage(text::Atlas* atlas,text::Run run)
{
    ulong sum=0;
    for (uint y=0;y<run.pixel_height;y++) for (uint x=0;x<run.pixel_width;x++) sum+=atlas.pixels[(run.y+y)*text::WIDTH+run.x+x];
    return sum;
}
fn void actual()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::Font font=file.select("GPUI-C3-TestFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::LineOptions tall=text::line_options(40)!!; text::LineOptions short_line=text::line_options(8)!!;
    text::Run normal=atlas.prepare("AB",20,font)!!;
    text::Run high=atlas.prepare("AB",20,font,tall)!!;
    text::Run low=atlas.prepare("AB",20,font,short_line)!!;
    io::printfn("Line boxes: natural %.3f, tall %.3f, short %.3f; coverage %d/%d/%d",normal.height,high.height,low.height,coverage(atlas,normal),coverage(atlas,high),coverage(atlas,low));
    check(normal.height == 20 && high.height == 40 && low.height == 8 && normal.width == high.width && normal.width == low.width,"Uniform line heights change line boxes without horizontal rescaling");
    check(coverage(atlas,normal)>0 && coverage(atlas,normal) == coverage(atlas,high) && coverage(atlas,normal) == coverage(atlas,low),"Larger/shorter line boxes preserve original glyph coverage, including outside ink");
    check(atlas.caret("AB",20,1,font,tall)!!.height == 40 && atlas.caret("AB",20,1,font,short_line)!!.height == 8,"Caret line box follows requested height");
    check(atlas.selection_regions("AB",20,0,2,font,tall)!!.storage[0].height == 40 && atlas.hit_text("AB",20,8,30,font,tall)!!.inside && !atlas.hit_text("AB",20,8,50,font,tall)!!.inside,"Selection and hit Y use the configured native line box");
    text::LineOptions tracking=text::line_options(40,3)!!;
    text::Run tracked=atlas.prepare("AB",20,font,tracking)!!;
    text::Run tight=atlas.prepare("AB",20,font,text::line_options(0,-2)!!)!!;
    text::Run collapsed=atlas.measure("AB",20,font,text::line_options(0,-20)!!)!!;
    io::printfn("Tracking advances: +3 %.3f, -2 %.3f, clamp %.3f",tracked.width,tight.width,collapsed.width);
    check(math::abs(tracked.width-30)<0.01 && math::abs(tight.width-20)<0.01 && collapsed.width == 0,"Tracking changes each original character advance, clamped at zero");
    check(math::abs(atlas.caret("AB",20,1,font,tracking)!!.x-15)<0.01 && math::abs(atlas.selection_regions("AB",20,1,2,font,tracking)!!.storage[0].width-15)<0.01 && atlas.hit_text("AB",20,8,20,font,tracking)!!.offset == 1,"Tracked caret/selection/hit match painted advances");
    text::LineOptions fractional=text::line_options(40.5f,0.5f)!!;
    check(atlas.measure("AB",20,font,fractional)!!.height == 40.5f && math::abs(atlas.measure("AB",20,font,fractional)!!.width-25)<0.01 && math::abs(atlas.caret("AB",20,1,font,fractional)!!.x-12.5f)<0.01,"Fractional line height and tracking preserve fractional geometry");
    sz count=atlas.count;
    check(atlas.prepare("AB",20,font,tracking)!!.x == tracked.x && atlas.count == count && high.x != normal.x && high.x != tracked.x,"Both line options participate in mono cache identity");
    text::backend::Layout layout;
    check(layout.open_font("AB",20,font) && layout.configure("AB",tracking),"Actual configurable layout opens");
    dw::Layout* state=layout.state; uint method; float height; float native_baseline;
    check(((dw::GetLineSpacing)state.layout.table[slots::IDWRITETEXTFORMAT_GETLINESPACING])(state.layout,&method,&height,&native_baseline)>=0 && method == 1 && height == 40 && math::abs(native_baseline-26)<0.01,"Native uniform baseline centers original line metrics");
    dw::Object* extended;
    int status=((dw::QueryObject)state.layout.table[0])(state.layout,&dw::layout1_guid,&extended);
    check(dw::acquired(status,extended),"Native optional character spacing interface acquired");
    float leading; float trailing; float minimum; dw::TextRange range;
    check(((dw::GetCharacterSpacing)extended.table[slots::IDWRITETEXTLAYOUT1_GETCHARACTERSPACING])(extended,1,&leading,&trailing,&minimum,&range)>=0 && !leading && trailing == 3 && !minimum && range.start == 0 && range.length == 2,"Native tracking spans complete UTF16 line with zero minimum advance");
    dw::release(&extended); layout.close();
    check(layout.open_font("A\U0001f600B",20,font) && layout.configure("A\U0001f600B",tracking),"Configured supplementary UTF8 line opens");
    state=layout.state;
    status=((dw::QueryObject)state.layout.table[0])(state.layout,&dw::layout1_guid,&extended);
    check(dw::acquired(status,extended),"Supplementary spacing interface acquired");
    check(((dw::GetCharacterSpacing)extended.table[slots::IDWRITETEXTLAYOUT1_GETCHARACTERSPACING])(extended,3,&leading,&trailing,&minimum,&range)>=0 && range.start == 0 && range.length == 4 && trailing == 3,"Tracking covers native UTF16 units rather than UTF8 byte count");
    dw::release(&extended); layout.close();
    text::TextRun[2] styles=styled_text_checks::styles(font);
    text::StyledLine rich=atlas.prepare_styled("AB",20,styles[..],tracking)!!;
    check(rich.height == 40 && math::abs(rich.width-30)<0.01 && math::abs(rich.rectangles[1].bounds.y-28.472f)<0.01 && math::abs(rich.rectangles[2].bounds.y-17)<0.01,"Rich decoration positions retain natural ascent/descent with extra line leading");
    check(atlas.prepare_styled("AB",20,styles[..])!!.layers[0].run.x != rich.layers[0].run.x && atlas.prepare_styled("AB",20,styles[..],tracking)!!.layers[0].run.x == rich.layers[0].run.x,"Rich cache options separate and exactly reuse");
    text::FontRun[1] runs={{2,font}};
    check(atlas.prepare_runs("AB",20,runs[..],tracking)!!.height == 40 && math::abs(atlas.caret_runs("AB",20,1,runs[..],tracking)!!.x-15)<0.01 && math::abs(atlas.measure_styled("AB",20,styles[..],tracking)!!.width-30)<0.01,"Font-run and rich geometry configure identical options");
    check(atlas.prepare_region("AB",20,10,12,font,tracking)!!.span == 12 && atlas.prepare_runs_region("AB",20,10,12,runs[..],tracking)!!.height == 40 && atlas.selection_runs("AB",20,0,1,runs[..],tracking)!!.storage[0].height == 40 && atlas.hit_runs("AB",20,8,30,runs[..],tracking)!!.inside,"Mono/font-run crop and geometry preserve options");
    check(atlas.caret_styled("AB",20,1,styles[..],tracking)!!.height == 40 && math::abs(atlas.selection_styled("AB",20,1,2,styles[..],tracking)!!.storage[0].width-15)<0.01 && atlas.hit_styled("AB",20,8,30,styles[..],tracking)!!.inside,"Rich caret/selection/hit retain configured box and advances");
    count=atlas.count; uint x=atlas.x; uint y=atlas.y;
    check(@fault_is(atlas.prepare("AB",20,font,text::line_options(1024)!!),text::TEXT_FULL) && atlas.count == count && atlas.x == x && atlas.y == y,"Valid line height exceeding raster headroom preserves atlas metadata");
    file.release()!!; registry.close()!!; check(dw::live_objects == baseline,"Actual line-option native references balance");
}
fn void? draw(el::Tree* tree,text::Font font,text::LineOptions options)
{
    tree.@frame({10,20,100,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,50).text_field((ui::Action)1,"AB",20,{1,1},ui::rgb(0xffffff)).font(font).line_height(options.height).letter_spacing(options.tracking))!;
        frame.finish()!;
    }!;
}
fn void frames()
{
    text::FontRegistry fonts; fonts.init()!!; text::FontFile file=text::font_bytes(&fonts,font_fixture::NARROW[..])!!;
    text::Font font=file.select("GPUI-C3-TestFont")!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!; draw(&tree,font,text::line_options(40,3)!!)!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!; ui::Rect caret=tree.text_caret(id)!!;
    check(math::abs(caret.x-24.5f)<0.01 && caret.height == 40 && tree.text_hit(id,18,caret.y+20)!!.offset == 1,"Committed editor uses captured line height and tracked caret/hit geometry");
    check(@fault_is(draw(&tree,font,{-1,3}),el::INVALID_ELEMENT) && tree.find(path[..])!!.equals(id) && tree.text_caret(id)!!.x == caret.x,"Invalid option frame preserves committed identity/caret");
    tree.close()!!; app.close()!!; file.release()!!; fonts.close()!!;
}
struct Fake
{
    dw::Object base,extended;
    uint queries,sets,line_sets,releases,refs;
    bool fail_query,nonnull,fail_spacing,fail_height;
}
Fake fake;
fn int fake_query(dw::Object* base,dw::Guid* iid,dw::Object** output)
{
    check(dw::equals(*iid,dw::layout1_guid),"Only private layout1 IID requested for tracking");
    fake.queries++; *output=null;
    if (!fake.fail_query || fake.nonnull) { *output=&fake.extended; fake.refs++; }
    return fake.fail_query ? -2147467259 : 0;
}
fn uint base_release(dw::Object* base) => 0;
fn uint extra_release(dw::Object* extended)
{ check(fake.refs>0,"Extra interface release balanced"); fake.refs--; fake.releases++; return fake.refs; }
fn int fake_spacing(dw::Object* extended,float leading,float trailing,float minimum,dw::TextRange range)
{
    fake.sets++; check(!leading && trailing == 3 && !minimum && range.start == 0 && range.length == 2,"Private tracking arguments and full range verified");
    return fake.fail_spacing ? -2147467259 : 0;
}
fn int fake_height(dw::Object* layout,uint method,float height,float baseline)
{
    fake.line_sets++; check(method == 1 && height == 40 && baseline == 26,"Private centered line-spacing arguments verified");
    return fake.fail_height ? -2147467259 : 0;
}
fn void failures()
{
    uint baseline=dw::live_objects; void*[128] base_table; void*[128] extra_table;
    base_table[0]=(void*)&fake_query; base_table[2]=(void*)&base_release;
    base_table[slots::IDWRITETEXTFORMAT_SETLINESPACING]=(void*)&fake_height;
    extra_table[2]=(void*)&extra_release; extra_table[slots::IDWRITETEXTLAYOUT1_SETCHARACTERSPACING]=(void*)&fake_spacing;
    for (uint i=1;i<=7;i++)
    {
        fake={}; fake.base.table=&base_table[0]; fake.extended.table=&extra_table[0];
        fake.fail_query=i<=2; fake.nonnull=i == 2; fake.fail_spacing=i == 3; fake.fail_height=i == 4;
        dw::Layout layout={.layout=&fake.base,.metrics={.trailing_width=24,.height=20},.baseline=16};
        check(dw::acquired(0,&fake.base),"Fake base native reference acquired");
        text::LineOptions options=i == 4 ? (text::LineOptions){40,0} : (text::LineOptions){0,3};
        if (i == 5) options.height=-1;
        if (i == 7) options={};
        check(layout.apply_options(options,i == 6 ? 0 : 2) == (i>=6),"Partial query/set/line-height failures propagate; natural and empty tracking avoid unnecessary calls");
        layout.close();
        check(!fake.refs && fake.releases == ((i == 2 || i == 3) ? 1 : 0) && dw::live_objects == baseline,"Failed optional interface including nonnull error output releases every native ref");
        if (i>=4) check(!fake.queries,"Height-only, malformed, empty and natural options avoid optional interface acquisition");
    }
}
fn void run()
{
    actual(); frames(); failures();
    io::printn("Native line V142 checks passed: native line boxes/baselines, unchanged glyph coverage, signed tracking and shared cache/geometry/editor options");
}
