module truncation_checks;
import text @public, ui, std::io, libc;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("TRUNCATION V150 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void expect(String source,float[] widths,float budget,float affix_width,text::TruncateFrom from,String affix,String expected)
{
    text::TruncationPlan plan=text::truncation_plan(source,widths,budget,affix_width,from)!!;
    text::TruncatedText output=plan.apply(source,affix)!!;
    check(output.value()!!==expected,"Pinned cut positions, custom affix and source UTF8 output");
}
fn void run()
{
    float[6] widths={10,10,10,10,10,10};
    expect("ABCDEF",widths[..],60,10,text::TruncateFrom.END,"*","ABCDEF");
    expect("ABCDEF",widths[..],35,10,text::TruncateFrom.END,"*","AB*");
    expect("ABCDEF",widths[..],30,10,text::TruncateFrom.END,"*","A*");
    expect("ABCDEF",widths[..],35,10,text::TruncateFrom.START,"*","*EF");
    expect("ABCDEF",widths[..],30,10,text::TruncateFrom.START,"*","*F");
    expect("ABCDEF",widths[..],40,10,text::TruncateFrom.MIDDLE,"*","AB*F");
    expect("ABCDEF",widths[..],0,10,text::TruncateFrom.MIDDLE,"*","*");
    expect("ABCDEF",widths[..],0,10,text::TruncateFrom.END,"*","*");
    expect("ABCDEF",widths[..],0,10,text::TruncateFrom.START,"*","*BCDEF");
    expect("ABCDEF",widths[..],35,0,text::TruncateFrom.END,"","ABC");
    expect("A .BCD",widths[..],45,10,text::TruncateFrom.END,"!","A!");
    float[4] scalar_widths={10,10,10,10};
    expect("A\u00a0!B",scalar_widths[..],35,0,text::TruncateFrom.END,"x","Ax");
    expect("Aé😀B",scalar_widths[..],35,10,text::TruncateFrom.END,"…","Aé…");
    expect("Aé😀B",scalar_widths[..],35,10,text::TruncateFrom.START,"…","…😀B");
    expect("Aé😀B",scalar_widths[..],30,10,text::TruncateFrom.MIDDLE,"…","A…");
    float[2] fractional={1,0.9};
    expect("AB",fractional[..],1,0,text::TruncateFrom.END,"","AB");
    text::TruncateFrom invalid; *(uint*)&invalid=3;
    check(@fault_is(text::truncation_plan("A",widths[:1],10,1,invalid),text::INVALID_TEXT),"Forged truncation direction rejects in all builds");
    check(@fault_is(text::truncation_plan("é",widths[:2],10,1),text::INVALID_TEXT) && @fault_is(text::truncation_plan("AB",widths[:1],10,1),text::INVALID_TEXT),"Exactly one advance per scalar required");
    float[1] bad; *(uint*)&bad[0]=0x7fc00000; float infinity; *(uint*)&infinity=0x7f800000;
    check(@fault_is(text::truncation_plan("A",bad[..],10,1),text::INVALID_TEXT) && @fault_is(text::truncation_plan("",{},infinity,1),text::INVALID_TEXT) && @fault_is(text::truncation_plan("",{},10,-1),text::INVALID_TEXT),"NaN/infinite/negative metrics reject");
    text::TruncationPlan split={2,7,text::TruncateFrom.END,true};
    check(@fault_is(split.apply("Aé😀B","x"),text::INVALID_TEXT),"Forged scalar-splitting plans reject before copy");
    split={1,1,text::TruncateFrom.MIDDLE,true};
    check(@fault_is(split.apply("AB"),text::INVALID_TEXT),"Changed plans must remove source bytes");
    split={1,2,text::TruncateFrom.END,true}; char[text::MAX_TEXT] huge;
    foreach (&byte : huge) *byte='x';
    check(@fault_is(split.apply("AB",(String)huge[..]),text::TEXT_FULL) && @fault_is(split.apply("AB","\n"),text::INVALID_TEXT),"Output capacity/control failures are explicit");
    text::Font normal=text::font()!!; text::Font bold=text::font("Segoe UI",700)!!;
    text::TextRun[3] entries={{.length=2,.font=normal,.color=ui::rgb(0xff0000),.underline=text::decoration()!!}, {.length=2,.font=bold,.color=ui::rgb(0x00ff00),.has_background=true,.background=ui::rgb(0x0000ff)}, {.length=2,.font=normal,.color=ui::rgb(0xffffff)}};
    text::TextRuns styles=text::text_runs("ABCDEF",entries[..])!!;
    split={2,6,text::TruncateFrom.END,true};
    text::TruncatedStyled end=split.apply_styles("ABCDEF",styles,"…")!!;
    check(end.text.value()!!=="AB…" && end.styles.count==2 && end.styles.entries[0].length==2 && end.styles.entries[1].length==3 && end.styles.entries[1].font.weight==700 && end.styles.entries[1].has_background,"End affix at exact boundary inherits next source run");
    split={0,4,text::TruncateFrom.START,true};
    text::TruncatedStyled start=split.apply_styles("ABCDEF",styles,"…")!!;
    check(start.text.value()!!=="…EF" && start.styles.count==2 && start.styles.entries[0].font.weight==700 && start.styles.entries[0].length==3 && start.styles.entries[1].length==2,"Start affix at exact boundary inherits preceding removed run");
    split={2,4,text::TruncateFrom.MIDDLE,true};
    text::TruncatedStyled middle=split.apply_styles("ABCDEF",styles,"…")!!;
    entries[1].color=ui::rgb(0x000000);
    check(middle.text.value()!!=="AB…EF" && middle.styles.count==3 && middle.styles.entries[1].length==3 && middle.styles.entries[1].color.g==1 && middle.styles.entries[0].underline.enabled,"Middle output preserves copied front/affix/back style properties");
    text::FontRun[3] font_entries={{2,normal},{2,bold},{2,normal}};
    text::TruncatedRuns fonts=split.apply_fonts("ABCDEF",text::font_runs("ABCDEF",font_entries[..])!!,"…")!!;
    check(fonts.fonts.count==3 && fonts.fonts.entries[1].length==3 && fonts.fonts.entries[1].font.weight==700,"Font-only remap follows identical boundary inheritance");
    split={1,5,text::TruncateFrom.MIDDLE,true};
    text::TextRun[1] one={{.length=6,.font=normal,.color=ui::rgb(0xffffff)}};
    middle=split.apply_styles("ABCDEF",text::text_runs("ABCDEF",one[..])!!,"")!!;
    check(middle.text.value()!!=="AF" && middle.styles.count==1 && middle.styles.entries[0].length==2,"Adjacent identical output spans canonicalize; empty affix introduces no zero spans");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!; atlas.thread=0;
    check(@fault_is(atlas.truncate("A",20,50),text::WRONG_THREAD) && !atlas.count,"Truncation checks thread before native work");
    io::printn("Truncation V150 values passed: pinned directional/strict/floor/trim/middle decisions, scalar/capacity guards and copied style/font boundary remapping");
}
