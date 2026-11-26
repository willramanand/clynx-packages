module wrapped_truncation_checks;
import text @public, truncation_checks, ui, std::io;
alias checks=module truncation_checks;
fn void expect(String value,float width,uint lines,String expected,text::TruncateFrom from=text::TruncateFrom.END)
{
    float[text::MAX_TEXT] advances; uint count=0;
    foreach (byte : value) advances[count++]=byte=='\n' ? 0 : 10;
    text::TruncationPlan plan=text::truncation_wrapped_plan(value,advances[:count],width,lines,10,from,10)!!;
    text::TruncatedText result=plan.apply_paragraph(value,"*")!!;
    checks::check(result.value()!!==expected && result.paragraph,"Wrapped source word/newline/indent/directional rules retain copied LF output");
}
fn void run()
{
    expect("aa bbbbbb cccccc dddddd",70,2,"aa bbbbbb*");
    expect("aa bbb cccccc",70,2,"aa bbb cccccc");
    expect("A\nB\nC",30,2,"A\nB*");
    expect("\n\nA B C D",30,3,"\n\nA*");
    expect("A\nB\n",30,2,"A\nB\n");
    expect("A\nB\n \n",30,2,"A\nB\n \n");
    expect("A\nB\n\nC",30,2,"A\nB*");
    expect("ABCD",20,2,"ABCD");
    expect("ABCDE",20,2,"AB*");
    expect("  AA BB CC DD",50,2,"  AA BB*");
    expect("ABCDEF",20,2,"*EF",text::TruncateFrom.START);
    expect("ABCDEF",40,3,"AB*F",text::TruncateFrom.MIDDLE);
    expect("A\nBCDE",20,2,"*DE",text::TruncateFrom.START);
    expect("AB\nCD",30,3,"A*",text::TruncateFrom.MIDDLE);
    expect("ABCDEF",1000000,64,"ABCDEF",text::TruncateFrom.START);
    float[5] unicode_widths={10,0,10,10,10};
    text::TruncationPlan plan=text::truncation_wrapped_plan("é\n😀AB",unicode_widths[..],20,2,10)!!;
    text::TruncatedText output=plan.apply_paragraph("é\n😀AB")!!;
    checks::check(output.value()!!=="é\n😀…" && plan.prefix_end==7,"LF wrapped plans preserve exact multibyte/supplementary UTF8 offsets");
    checks::check(checks::@fault_is(plan.apply("é\n😀AB"),text::INVALID_TEXT),"Single-line apply contract remains strict after paragraph extension");
    float[3] wrong={10,10,10};
    checks::check(checks::@fault_is(text::truncation_wrapped_plan("A\nB",wrong[..],20,2,10),text::INVALID_TEXT),"LF isolated width must be zero");
    checks::check(checks::@fault_is(text::truncation_wrapped_plan("",{},20,0,10),text::INVALID_TEXT) && checks::@fault_is(text::truncation_wrapped_plan("",{},20,65,10),text::INVALID_TEXT),"Explicit wrapped budgets admit 1 through 64 only");
    checks::check(checks::@fault_is(text::truncation_wrapped_plan("A\r\nB",{},20,2,10),text::INVALID_TEXT) && checks::@fault_is(text::truncation_wrapped_plan("",{},20,2,10,text::TruncateFrom.END,-1),text::INVALID_TEXT),"Unsupported paragraph controls and invalid indent metrics reject");
    char[65] blanks; float[65] zeros; foreach (&byte : blanks) *byte='\n';
    plan=text::truncation_wrapped_plan((String)blanks[..],zeros[..],20,64,10)!!;
    checks::check(!plan.truncated && plan.apply_paragraph((String)blanks[..])!!.length==65,"Whitespace-only trailing physical lines do not introduce an affix; painting clamp remains separate");
    text::Font font=text::font()!!; text::Font bold=text::font("Segoe UI",700)!!;
    text::TextRun[3] entries={{.length=2,.font=font,.color=ui::rgb(0xff0000)}, {.length=1,.font=font,.color=ui::rgb(0x00ff00),.underline=text::decoration()!!}, {.length=2,.font=bold,.color=ui::rgb(0x0000ff),.has_background=true,.background=ui::rgb(0x111111)}};
    plan={3,5,text::TruncateFrom.END,true};
    text::TruncatedStyled rich=plan.apply_paragraph_styles("A\nB\nC",text::paragraph_styles("A\nB\nC",entries[..])!!)!!;
    checks::check(rich.text.value()!!=="A\nB…" && rich.styles.count==3 && rich.styles.entries[2].length==3 && rich.styles.entries[2].font.weight==700 && rich.styles.entries[2].has_background,"Removed LF run can supply End affix style while original prefix/newline spans survive");
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!; atlas.thread=0;
    checks::check(checks::@fault_is(atlas.truncate_wrapped("A\nB",20,20,2),text::WRONG_THREAD),"Wrapped native measurement remains main-thread checked");
    io::printn("Wrapped truncation V151 values passed: ICU words, LF/empty/trailing lines, source indent, last-line thresholds, direction fallbacks and copied scalar/style bounds");
}
