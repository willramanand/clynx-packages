module native_font_checks;
import text @public, platform::windows::dwrite @public, gpui, ui, ui::elements @public, std::math, std::io, libc;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("NATIVE FONT V128 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void format_values()
{
    uint baseline=dw::live_objects;
    dw::Layout native;
    ushort[4] value={'T','e','s','t'};
    text::Font face=text::font("Segoe UI",700,text::Slant.ITALIC,text::Stretch.CONDENSED)!!;
    check(native.open_font(value[..],24,face),"Actual DirectWrite opens chosen family/face");
    check(native.font_weight() == 700 && native.font_slant() == 2 && native.font_stretch() == 3,"Native format getters confirm weight/slant/stretch reached COM");
    native.close();
    check(dw::live_objects == baseline,"Selected collection/format/layout release balances");
}
fn void atlas_and_geometry()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Font regular=text::font()!!;
    text::Font bold=text::font("Segoe UI",700)!!;
    text::Font italic=text::font("Segoe UI",400,text::Slant.ITALIC)!!;
    text::Font other=text::font("Arial")!!;
    String value="MMMMiiii";
    text::Run normal=atlas.prepare(value,24,regular)!!;
    check(atlas.prepare(value,24)!!.x == normal.x && atlas.count == 1,"Canonical default shares exact explicit face cache key");
    (void)atlas.prepare(value,24,bold)!!; (void)atlas.prepare(value,24,italic)!!;
    text::Run different=atlas.prepare(value,24,other)!!;
    check(atlas.count == 4 && atlas.string_count == value.len && different.width != normal.width,"Family/weight/slant split glyph cache while exact UTF8 text deduplicates");
    (void)atlas.prepare(value,24,text::font("Segoe UI",400,text::Slant.NORMAL,text::Stretch.CONDENSED)!!)!!;
    check(atlas.count == 5,"Stretch participates in cache identity");
    text::Caret caret=atlas.caret(value,24,(uint)value.len,other)!!;
    text::Regions regions=atlas.selection_regions(value,24,0,(uint)value.len,other)!!;
    check(math::abs(caret.x-different.width)<0.01 && regions.count == 1 && math::abs(regions.storage[0].width-different.width)<0.01,"Caret and selection use same selected face as shaped measurement");
    check(atlas.hit_text(value,24,different.width+1,caret.height/2,other)!!.offset == value.len,"Selected-face hit testing maps final logical boundary");
    sz count=atlas.count; sz strings=atlas.string_count; uint x=atlas.x; uint live=dw::live_objects;
    text::Font missing=text::font("GPUI-C3-MISSING-159ea6e2-35ca-4f30-9535-829643ed0e3d")!!;
    check(@fault_is(atlas.prepare(value,24,missing),text::TEXT_FAILED) && atlas.count == count && atlas.string_count == strings && atlas.x == x && dw::live_objects == live,"Missing primary family rejects with atomic atlas state and scoped native cleanup");
}
fn void? draw(el::Tree* tree,text::Font font,bool finish=true)
{
    tree.@frame({10,20,300,80},el::box((el::Key)1,0).column(0,0); el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,60).inset(4).text_field((ui::Action)1,"MMMMiiii",24,{8,8},ui::rgb(0xffffff)).font(font))!;
        font.storage[0]='?'; // Frame snapshot must already own the chosen family.
        frame.finish()!;
    }!;
}
fn void frame_geometry()
{
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    text::Font font=text::font("Arial",700,text::Slant.ITALIC)!!;
    draw(&tree,font)!!; el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Caret expected=atlas.caret("MMMMiiii",24,8,font)!!;
    ui::Rect caret=tree.text_caret(id)!!;
    check(math::abs(caret.x-(14+expected.x-0.5f))<0.01 && math::abs(caret.height-expected.height)<0.01,"Committed field caret keeps copied face selection after builder/source expiry");
    check(tree.text_hit(id,caret.x+2,caret.y+caret.height/2)!!.offset == 8,"Committed field hit uses selected face");
    ui::Rect prior=caret;
    check(@fault_is(draw(&tree,text::font("GPUI-C3-MISSING-159ea6e2-35ca-4f30-9535-829643ed0e3d")!!),text::TEXT_FAILED),"Unavailable primary family prevents frame publication");
    check(tree.find(path[..])!!.equals(id) && tree.text_caret(id)!!.x == prior.x && tree.text_caret(id)!!.height == prior.height,"Failed selected-font frame preserves prior identity/geometry/font snapshot");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    format_values(); atlas_and_geometry(); frame_geometry();
    check(dw::live_objects == 0,"All selected-font COM objects are released");
    io::printn("Native font V128 checks passed: actual primary lookup/format values, face-aware raster cache, editor geometry and missing-family rollback");
}
