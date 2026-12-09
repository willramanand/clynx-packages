module native_font_file_checks;
import text @public, font_fixture, ownership, platform::windows::dwrite @public, std::math, std::io, libc;
import gpui, ui, ui::elements @public;
alias dw=module platform::windows::dwrite;
alias el=module ui::elements;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("NATIVE FONT FILE V129 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void cache_and_lifetime()
{
    text::FontRegistry registry; registry.init()!!;
    char[] scratch=mem::new_array(char,font_fixture::NARROW.len);
    foreach (i,byte : font_fixture::NARROW) scratch[i]=byte;
    text::FontFile narrow=text::font_bytes(&registry,scratch)!!;
    foreach (&byte : scratch) *byte=0;
    mem::free(scratch);
    text::Font a=narrow.select("GPUI-C3-TestFont")!!;
    text::FontFile wide=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::Font b=wide.select("GPUI-C3-TestFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Run first=atlas.prepare("AB",20,a)!!;
    text::Run second=atlas.prepare("AB",20,b)!!;
    check(math::abs(first.width-24)<0.01 && math::abs(second.width-36)<0.01,"Actual immutable copied fonts preserve independent 600/900-unit advances");
    check(atlas.count == 2 && atlas.string_count == 2 && first.x != second.x,"Identical family/text with different source cannot alias atlas runs");
    bool ink=false;
    for (uint y=first.y;y<first.y+first.pixel_height;y++)
    {
        for (uint x=first.x;x<first.x+first.pixel_width;x++) if (atlas.pixels[y*text::WIDTH+x]) ink=true;
    }
    check(ink,"Original embedded contours actually rasterize into the CPU atlas");
    text::Caret caret=atlas.caret("AB",20,2,b)!!;
    text::Regions region=atlas.selection_regions("AB",20,0,2,b)!!;
    check(math::abs(caret.x-second.width)<0.01 && region.count == 1 && math::abs(region.storage[0].width-second.width)<0.01 && atlas.hit_text("AB",20,40,5,b)!!.offset == 2,"Bundled font raster/measurement/caret/hit/selection share source");
    uint live=dw::live_objects;
    char[20] malformed;
    for (uint i=0;i<10;i++) check(@fault_is(text::font_bytes(&registry,malformed[..]),text::INVALID_FONT_FILE) && dw::live_objects == live,"Repeated malformed native file rejection releases partial loader/file/builder state");
    text::WeakFontFile weak=narrow.downgrade()!!;
    dw::Layout scoped;
    ushort[2] value={'A','B'};
    check(scoped.open_font(value[..],20,a),"Native layout pins source collection for its full lifetime");
    narrow.release()!!;
    text::FontFile held=weak.upgrade()!!; held.release()!!;
    check(scoped.metrics.trailing_width == first.width,"Scoped layout survives retirement of caller's last independent owner");
    scoped.close();
    sz count=atlas.count; uint x=atlas.x;
    check(@fault_is(a.canonical(),ownership::STALE_HANDLE) && @fault_is(atlas.prepare("AB",20,a),ownership::STALE_HANDLE) && atlas.count == count && atlas.x == x,"Retired source rejects even an existing atlas cache hit without publication");
    check(@fault_is(atlas.measure("AB",20,a),ownership::STALE_HANDLE) && @fault_is(atlas.caret("AB",20,2,a),ownership::STALE_HANDLE),"Retired geometry source rejects consistently");
    text::FontFile reload=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::Font fresh=reload.select("GPUI-C3-TestFont")!!;
    check(atlas.prepare("AB",20,fresh)!!.width == first.width && atlas.count == 3,"Reloaded same-family resource receives a distinct nonreviving cache identity");
    reload.release()!!; wide.release()!!; registry.close()!!;
}
fn void? draw(el::Tree* tree,text::Font selected)
{
    tree.@frame({0,0,200,60},el::box((el::Key)1,0).column(0,0);el::Frame frame)
    {
        (void)frame.add(frame.root()!,el::box((el::Key)2,50).text_field((ui::Action)1,"AB",20,{2,2},ui::rgb(0xffffff)).font(selected))!;
        frame.finish()!;
    }!;
}
fn void frame_rollback()
{
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::Font selected=file.select("GPUI-C3-TestFont")!!;
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    draw(&tree,selected)!!;
    el::Key[2] path={(el::Key)1,(el::Key)2}; el::ElementId id=tree.find(path[..])!!;
    tree.focus(id)!!; draw(&tree,selected)!!;
    ui::Rect previous=tree.text_caret(id)!!;
    text::Font missing=selected;
    missing.length=5; missing.storage[0]='A';missing.storage[1]='r';missing.storage[2]='i';missing.storage[3]='a';missing.storage[4]='l';
    check(@fault_is(draw(&tree,missing),text::TEXT_FAILED),"Custom collection cannot silently substitute installed Arial");
    check(tree.find(path[..])!!.equals(id) && tree.text_caret(id)!!.x == previous.x,"Failed custom primary preserves committed editor source and geometry");
    file.release()!!;
    check(@fault_is(draw(&tree,selected),ownership::STALE_HANDLE),"Retired borrowed descriptor rejects at frame admission");
    check(tree.find(path[..])!!.equals(id),"Failed stale-source frame preserves committed identity");
    tree.close()!!; app.close()!!; registry.close()!!;
}
fn void run()
{
    cache_and_lifetime(); frame_rollback();
    check(dw::live_objects == 0,"All bundled font collections/layout pins/loaders/factories release");
    io::printn("Native font file V129 checks passed: copied original TTFs, same-family source cache separation, actual raster/geometry, scoped layout pins, malformed loader cleanup and committed-frame rollback");
}
