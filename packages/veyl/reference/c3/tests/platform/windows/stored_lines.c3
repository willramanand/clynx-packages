// Native stored split/cursor checks over authored DirectWrite font fixtures.
module native_stored_line_checks;
import text @public, platform::windows::dwrite @public, font_fixture, fractional_text_checks, ownership, std::io;
alias checks=module fractional_text_checks;
alias dw=module platform::windows::dwrite;
fn void text_is(text::StyledTextLine line,String expected)
{ char[32] bytes; checks::check((String)bytes[:line.copy_text(bytes[..])!!]==expected,"Native fragment retains exact original UTF8 slice"); }
fn void ordinary_and_ownership() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::Font font=file.select("GPUI-C3-TestFont")!!;
    text::TextRun[2] styles={{.length=3,.font=font,.color={1,0,0,1},.underline=text::decoration()!!},
        {.length=1,.font=font,.color={0,0,1,1},.background={0,1,0,1},.has_background=true}};
    text::StyledTextLine line=service.shape_line("ABAB",15.5f,styles[..])!!;
    text::TextLine original=line.layout()!!;
    text::ShapedGlyph[4] before,after; checks::check(original.copy_shaped_glyphs(0,before[..])!!==4,"Authored native ABAB captures four source glyphs");
    float split_x=original.x_for_index(2)!!; float width=original.measurements()!!.width; uint objects=dw::live_objects;
    text::StyledTextLineSplit pair=line.split_at(2)!!; text_is(pair.prefix,"AB"); text_is(pair.suffix,"AB");
    text::TextLine right=pair.suffix.layout()!!;
    checks::check(right.copy_shaped_glyphs(0,after[..])!!==2 && checks::near(pair.prefix.measurements()!!.width,split_x) && checks::near(pair.suffix.measurements()!!.width,width-split_x),"Native split widths follow captured source boundary without a second layout");
    for (uint i=0;i<2;i++) checks::check(after[i].id.value==before[i+2].id.value && after[i].index==before[i+2].index-2 && after[i].position.x==before[i+2].position.x-split_x && after[i].position.y==before[i+2].position.y,"Native suffix preserves exact physical glyph IDs and rebases only X and UTF8 byte indices");
    checks::check(right.font_id_for_index(0)!!.found && dw::live_objects==objects && text::line_resource(right)!!.layout.state==text::line_resource(original)!!.layout.state,"Fragment shares actual native layout, captured font objects and physical font query domain");
    text::StyledLineCursor cursor=line.cursor()!!; text::WeakStyledLineCursor weak=cursor.downgrade()!!;
    text::StyledTextLine piece=cursor.take_until(2)!!; text_is(piece,"AB");
    checks::check(piece.measurements()!!.width==split_x && cursor.x_offset()!!==split_x,"Native ordered cursor uses captured boundary advance"); piece.release()!!;
    uint thread=system.thread; system.thread++;
    checks::check(checks::@fault_is(cursor.x_offset(),text::WRONG_THREAD) && checks::@fault_is(cursor.take_until(4),text::WRONG_THREAD) && checks::@fault_is(weak.upgrade(),text::WRONG_THREAD),"Cursor query, traversal and weak upgrade enforce owning thread"); system.thread=thread;
    original.release()!!; right.release()!!; line.release()!!; service.close()!!; file.release()!!; system.clear()!!;
    checks::check(checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Active cursor prevents native parent shutdown after source/service/font release");
    piece=cursor.take_until(4)!!; text_is(piece,"AB");
    checks::check(piece.measurements()!!.width==width-split_x && cursor.x_offset()!!==width,"Native cursor resumes against retained original fonts after font reset");
    cursor.release()!!; checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Final native cursor owner expires weak token independently of returned fragments");
    piece.release()!!; pair.dispose(); system.close()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native split/cursor physical captures, source pins and original layout release exactly once");
}
fn void ligature_and_unicode() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!; text::FontFile file=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::TextRun[1] style={{.length=2,.font=file.select("GPUI-C3-LigatureFont")!!,.color={1,1,1,1}}};
    text::StyledTextLine line=service.shape_line("AB",20,style[..])!!;
    text::TextLine original=line.layout()!!; text::ShapedGlyph[2] glyphs;
    checks::check(original.copy_shaped_glyphs(0,glyphs[..])!!==1 && glyphs[0].index==0,"Authored native GSUB fixture shapes AB as one physical ligature");
    uint glyph=glyphs[0].id.value; float width=original.measurements()!!.width;
    text::StyledTextLineSplit pair=line.split_at(1)!!;
    text::TextLine left=pair.prefix.layout()!!; text::TextLine right=pair.suffix.layout()!!;
    checks::check(left.copy_shaped_glyphs(0,glyphs[..])!!==1 && glyphs[0].id.value==glyph && left.measurements()!!.width==width && !right.shaped_counts()!!.glyphs && right.measurements()!!.width==0,"Ligature interior split retains original full glyph on prefix and invents no suffix glyph");
    text_is(pair.prefix,"A"); text_is(pair.suffix,"B");
    text::StyledLineCursor cursor=line.cursor()!!; text::StyledTextLine piece=cursor.take_until(1)!!;
    checks::check(piece.measurements()!!.width==width && cursor.x_offset()!!==width,"Cursor advances to source end width when cut falls inside final ligature"); piece.release()!!;
    piece=cursor.take_until(2)!!; text_is(piece,"B");
    checks::check(piece.measurements()!!.width==0,"Ligature suffix cursor piece preserves source zero advance"); piece.release()!!; cursor.release()!!;
    left.release()!!; right.release()!!; original.release()!!; pair.dispose(); line.release()!!;
    style[0].length=8; style[0].font=text::font("Segoe UI")!!;
    line=service.shape_line("Aé😀B",20,style[..])!!; cursor=line.cursor()!!;
    checks::check(checks::@fault_is(line.split_at(2),text::INVALID_TEXT) && checks::@fault_is(cursor.take_until(4),text::INVALID_TEXT) && cursor.x_offset()!!==0,"Native source UTF8 admission rejects continuation-byte splits without advancing cursor");
    piece=cursor.take_until(3)!!; text_is(piece,"Aé"); piece.release()!!;
    piece=cursor.take_until(7)!!; text_is(piece,"😀"); piece.release()!!;
    cursor.release()!!; line.release()!!; service.close()!!; system.close()!!; file.release()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Native ligature/Unicode original captures and split owners balance");
}
fn void run()
{
    ordinary_and_ownership(); ligature_and_unicode();
    io::printn("Stored line V268/V269 native checks passed: authored glyph/ligature preservation, fractional advances, UTF8 cursor admission and explicit native/font lifetime");
}
