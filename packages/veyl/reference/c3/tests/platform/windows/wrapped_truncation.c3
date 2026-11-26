module native_wrap_truncate_checks;
import text @public, platform::windows::dwrite @public, font_fixture, truncation_checks, ui, std::io, ownership;
alias dw=module platform::windows::dwrite;
alias checks=module truncation_checks;
fn void run()
{
    uint baseline=dw::live_objects;
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::LIGATURE[..])!!;
    text::Font font=file.select("GPUI-C3-LigatureFont")!!;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::TruncatedText result=atlas.truncate_wrapped("A\nABAB\nB",20,36,2,font,text::TruncateFrom.END,"A")!!;
    checks::check(result.value()!!=="A\nABA" && result.plan.truncated,"Actual native wrapped widths truncate the last allowed physical line");
    text::ParagraphRun painted=atlas.prepare_paragraph(result.value()!!,20,36,font,text::line_options(20)!!)!!;
    checks::check(painted.plan.count==2 && painted.plan.physical_count==2 && painted.run.height==40,"Copied LF truncation output paints through production paragraph preparation");
    checks::check(atlas.truncate_wrapped("AB",20,18,1,font,text::TruncateFrom.END,"A")!!.value()!!=="A" && atlas.truncate("AB",20,18,font,text::TruncateFrom.END,"A")!!.value()!!=="AB","Wrapped wrapper preserves pinned isolated-character behavior; honest fit guard belongs to ordinary text path");
    text::TruncatedText trailing=atlas.truncate_wrapped("A\nB\n",20,36,2,font,text::TruncateFrom.END,"A")!!;
    checks::check(trailing.value()!!=="A\nB\n" && !trailing.plan.truncated,"Native trailing LF without real content below remains unchanged");
    text::FontFile wide_file=text::font_bytes(&registry,font_fixture::WIDE[..])!!;
    text::Font wide=wide_file.select("GPUI-C3-TestFont")!!;
    text::FontRun[2] spans={{4,font},{4,wide}};
    text::TruncatedRuns fonts=atlas.truncate_wrapped_runs("A\nABAB\nB",20,36,2,spans[..],text::TruncateFrom.END,"A")!!;
    checks::check(fonts.text.value()!!=="A\nABA" && fonts.fonts.count==2 && fonts.fonts.entries[1].length==1 && fonts.fonts.entries[0].length==4,"Wrapped font spans cross LF and exact cut boundary affix inherits next source font");
    text::TextRun[2] styles={{.length=4,.font=font,.color=ui::rgb(0xff0000),.underline=text::decoration()!!}, {.length=4,.font=wide,.color=ui::rgb(0x00ff00),.has_background=true,.background=ui::rgb(0x0000ff)}};
    sz cache=atlas.paragraph_count; uint x=atlas.x; uint y=atlas.y; sz strings=atlas.string_count;
    char[] before=mem::new_array(char,text::WIDTH*text::HEIGHT); defer mem::free(before);
    foreach (i,byte : atlas.pixels) before[i]=byte;
    text::TruncatedStyled rich=atlas.truncate_wrapped_styled("A\nABAB\nB",20,36,2,styles[..],text::TruncateFrom.END,"A")!!;
    checks::check(rich.styles.count==2 && rich.styles.entries[1].length==1 && rich.styles.entries[1].color.g==1 && rich.styles.entries[1].has_background,"Wrapped rich affix retains source color/font/background");
    checks::check(atlas.paragraph_count==cache && atlas.x==x && atlas.y==y && atlas.string_count==strings,"Wrapped native measurement leaves earlier paragraph cache and placement intact");
    foreach (i,byte : atlas.pixels) checks::check(byte==before[i],"Wrapped native measurement leaves every earlier paragraph pixel intact");
    text::StyledParagraph rich_paint=atlas.prepare_paragraph_styled(rich.text.value()!!,20,36,rich.styles.entries[:rich.styles.count],text::line_options(20)!!)!!;
    checks::check(rich_paint.plan.count==2 && rich_paint.line.count==2 && rich_paint.line.rectangle_count>0,"Copied rich LF result paints with mapped glyphs/backgrounds/decorations");
    file.release()!!;
    checks::check(checks::@fault_is(atlas.truncate_wrapped("A\nB",20,100,2,font),ownership::STALE_HANDLE),"Wrapped native output never skips fresh font source checks");
    wide_file.release()!!; registry.close()!!;
    checks::check(dw::live_objects==baseline,"Wrapped native scalar/font measurement and paragraph paint references balance");
    io::printn("Actual DirectWrite wrapped truncation V151 passed: last-line LF output, wrapper/fit distinction, mapped mixed/rich paragraph paint, prior pixels and native lifetime balance");
}
