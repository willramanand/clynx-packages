module paragraph_checks;
import text @public, ui, std::io, libc;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("PARAGRAPH V148 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run()
{
    text::PhysicalLines lines=text::physical_lines("\nA\n\n")!!;
    check(lines.count==4 && lines.lines[0].length==0 && lines.lines[1].start==1 && lines.lines[1].length==1 && lines.lines[2].start==3 && !lines.lines[3].length && lines.lines[3].start==4,"Leading/consecutive/trailing LF lines retain exact source bytes");
    check(text::physical_lines("")!!.count==1 && !text::physical_lines("AB")!!.lines[0].start,"Empty and ordinary text retain one physical line");
    check(@fault_is(text::physical_lines("A\r\nB"),text::INVALID_TEXT) && @fault_is(text::physical_lines("A\tB"),text::INVALID_TEXT) && @fault_is(text::physical_lines("\xff"),text::INVALID_TEXT),"Paragraph scope explicitly rejects unsupported controls and malformed UTF8");
    char[64] newlines; foreach (&byte : newlines) *byte='\n';
    check(text::physical_lines((String)newlines[:63])!!.count==64 && @fault_is(text::physical_lines((String)newlines[..]),text::TEXT_FULL),"Inclusive 64 physical lines, 65 rejected");
    String value="A\n\u00e9\U0001f600\n";
    text::Font normal=text::font()!!; text::Font bold=text::font("Segoe UI",700)!!;
    text::FontRun[2] spans={{4,normal},{5,bold}};
    text::FontRuns fonts=text::paragraph_runs(value,spans[..])!!;
    check(@fault_is(text::font_runs(value,spans[..]),text::INVALID_TEXT),"Existing single-line factory keeps its input contract");
    text::FontRuns clipped=text::paragraph_slice_runs(value,fonts,2,6)!!;
    check(clipped.count==2 && clipped.entries[0].length==2 && clipped.entries[1].length==4 && clipped.entries[1].font.weight==700,"Font spans crossing LF clip to physical line scalar boundaries");
    check(!text::paragraph_slice_runs(value,fonts,9,0)!!.count && @fault_is(text::paragraph_slice_runs(value,fonts,3,5),text::INVALID_TEXT),"Empty line has no font ranges; scalar split rejects");
    text::TextRun[2] styles={{.length=4,.font=normal,.color=ui::rgb(0xff0000),.underline=text::decoration()!!},{.length=5,.font=bold,.color=ui::rgb(0x00ff00)}};
    text::TextRuns full=text::paragraph_styles(value,styles[..])!!;
    text::TextRuns selected=text::paragraph_slice_styles(value,full,2,6)!!;
    styles[0].color=ui::rgb(0x000000);
    check(selected.count==2 && selected.entries[0].length==2 && selected.entries[0].color.r==1 && selected.entries[0].underline.enabled && selected.entries[1].length==4,"Copied rich span clipping preserves source styles across LF");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    check(@fault_is(atlas.prepare_paragraph("A\nB",20,-1),text::INVALID_TEXT) && !atlas.paragraph_count,"Invalid paragraph width rejects before raster/cache work");
    atlas.thread=0;
    check(@fault_is(atlas.measure_paragraph("A\nB",20,20),text::WRONG_THREAD),"Paragraph thread guard remains explicit");
    io::printn("Paragraph V148 values passed: exact LF source offsets/empty lines, scalar-safe copied font/style clipping, bounds and runtime admission");
}
