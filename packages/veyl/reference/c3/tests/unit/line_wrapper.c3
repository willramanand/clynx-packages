module line_wrapper_checks;
import text @public, std::io, libc;
fn void check(bool ok,String message)
{ if (!ok) { io::eprintfn("LineWrapper failure: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch error=#expression) return error==expected; return false; }
fn void boundary(text::WrapperBoundaries result,uint index,uint ix,uint indent)
{ check(index<result.count && result.entries[index].ix==ix && result.entries[index].next_indent==indent,"Pinned source boundary byte index and continuation indentation"); }
fn void behavior(text::LineWrapperHandle handle) @noinline
{
    text::LineFragment[1] fragments={text::line_fragment("xe\u0301y")};
    text::WrapperBoundaries breaks=handle.wrap_line(fragments[..],1,{.mode=text::IndentMode.NO_INDENT})!!;
    check(breaks.count==2,"Emergency wrapping keeps oversized grapheme intact"); boundary(breaks,0,1,0); boundary(breaks,1,4,0);
    text::LineFragment[4] split={text::line_fragment("x"),text::line_fragment("e"),text::line_fragment("\u0301"),text::line_fragment("y")};
    text::WrapperBoundaries other=handle.wrap_line(split[..],1,{.mode=text::IndentMode.NO_INDENT})!!;
    check(other.count==breaks.count && other.entries[0].ix==1 && other.entries[1].ix==4,"Grapheme safety spans text-fragment boundaries");
    fragments[0]=text::line_fragment("  xe\u0301yze\u0301q");
    breaks=handle.wrap_line(fragments[..],5)!!; check(breaks.count==2,"SameIndent source case count"); boundary(breaks,0,6,2); boundary(breaks,1,8,2);
    breaks=handle.wrap_line(fragments[..],5,{text::IndentMode.EXTRA_COLUMNS,1})!!; check(breaks.count==3,"ExtraColumns source case count"); boundary(breaks,0,6,3); boundary(breaks,1,8,3); boundary(breaks,2,11,3);
    text::LineFragment[3] elements={text::line_fragment("xe\u0301"),text::line_element(4,3),text::line_fragment("e\u0301yz")};
    breaks=handle.wrap_line(elements[..],4,{.mode=text::IndentMode.NO_INDENT})!!;
    check(breaks.count>=2 && breaks.entries[0].ix==4 && breaks.entries[1].ix>=7,"Inline width uses declared UTF8 length while indivisible element remains intact");
    check(!handle.wrap_line({},0)!!.count,"Empty fragments yield no boundary");
    text::LineFragment[2] zero_element={text::line_fragment("a"),text::line_element(5,0)};
    check(!handle.wrap_line(zero_element[..],1,{.mode=text::IndentMode.NO_INDENT})!!.count,"Terminal zero-byte element follows source grapheme-start iterator, excluding terminal boundary");
    check(!handle.should_truncate_line("AB",2,".",text::TruncateFrom.END)!!.found,"Exact scalar fit is preserved");
    text::WrapperTruncateIndex cut=handle.should_truncate_line("ABCDE",3,".",text::TruncateFrom.END)!!;
    check(cut.found && cut.ix==1,"Source strict affix comparison tracks raw truncation byte");
    check(!handle.should_truncate_line("ABCDE",0,".",text::TruncateFrom.MIDDLE)!!.found,"Public should_truncate Middle source behavior returns no index");
    text::WrapperTruncated truncated=handle.truncate_line("ABCDE",3,".")!!;
    check(truncated.changed && truncated.text.value()!!=="A.","Pinned end truncation uses raw pre-character cut");
    truncated=handle.truncate_line("ABCDE",3,".",{},text::TruncateFrom.START)!!;
    check(truncated.text.value()!!==".E","Pinned start truncation advances past raw cut scalar");
    truncated=handle.truncate_line("ABCDEFG",4,".",{},text::TruncateFrom.MIDDLE)!!;
    check(truncated.text.value()!!=="AB.G","Middle gives two thirds content budget to front");
    truncated=handle.truncate_wrapped_line("ABC",5,0,".")!!; check(truncated.text.value()!!==".","Zero max lines delegates to flat zero-width source behavior");
    truncated=handle.truncate_wrapped_line("A\n\nBCDE",3,3,".")!!; check(truncated.changed,"Wrapped truncation consumes consecutive LF break candidates");
    text::TextRun[2] styles={{.length=1,.color={1,0,0,1}},{.length=4,.color={0,1,0,1}}};
    truncated=handle.truncate_line("ABCDE",3,".",styles[..])!!;
    check(truncated.styles.count==2 && truncated.styles.entries[0].length==1 && truncated.styles.entries[1].length==1,"Exact boundary affix belongs to next source run without coalescing");
    source_indent_cases(handle);
}
fn void source_indent_cases(text::LineWrapperHandle handle) @noinline
{
    text::LineFragment[1] fragments={text::line_fragment("      ab cd ef gh")};
    text::WrapperBoundaries breaks=handle.wrap_line(fragments[..],10,{text::IndentMode.EXTRA_COLUMNS,8})!!;
    check(breaks.count==1,"Extra indent overflowing carried text falls back to zero"); boundary(breaks,0,9,0);
    breaks=handle.wrap_line(fragments[..],10,{text::IndentMode.EXTRA_COLUMNS,2})!!;
    check(breaks.count==5,"Extra indent keeps source separators on their own rows");
    uint[5] expected={9,11,12,14,15}; foreach (i,offset : expected) boundary(breaks,(uint)i,offset,8);
    fragments[0]=text::line_fragment("a abcdefghi");
    breaks=handle.wrap_line(fragments[..],10,{text::IndentMode.EXTRA_COLUMNS,1})!!; check(breaks.count==1,"Carried suffix headroom exact-fit"); boundary(breaks,0,2,1);
    breaks=handle.wrap_line(fragments[..],10,{text::IndentMode.EXTRA_COLUMNS,2})!!; check(breaks.count==1,"Carried suffix headroom overflow"); boundary(breaks,0,2,0);
    fragments[0]=text::line_fragment("                    ");
    breaks=handle.wrap_line(fragments[..],10,{text::IndentMode.EXTRA_COLUMNS,8})!!; check(breaks.count==1,"All whitespace cannot cascade extra indent"); boundary(breaks,0,10,0);
    fragments[0]=text::line_fragment("              ab cd ef gh");
    breaks=handle.wrap_line(fragments[..],10,{text::IndentMode.EXTRA_COLUMNS,2})!!;
    check(breaks.count==3,"Leading whitespace before first nonspace wraps without extra indent"); boundary(breaks,0,10,0); boundary(breaks,1,20,6); boundary(breaks,2,23,6);
    fragments[0]=text::line_fragment("  aaaaaaaa");
    breaks=handle.wrap_line(fragments[..],4,{text::IndentMode.EXTRA_COLUMNS,uint::max})!!;
    check(breaks.count==2,"Extra columns saturate before headroom test"); boundary(breaks,0,4,0); boundary(breaks,1,8,0);
    text::LineFragment[3] elements={text::line_fragment("abcdefghijk "),text::line_element(8,1),text::line_fragment("z 12")};
    breaks=handle.wrap_line(elements[..],10,{text::IndentMode.EXTRA_COLUMNS,8})!!;
    check(breaks.count==3,"Wide inline element temporarily suppresses then resumes indent"); boundary(breaks,0,10,8); boundary(breaks,1,12,0); boundary(breaks,2,15,8);
    text::LineFragment[2] oversized={text::line_fragment("aaaaaaaaaaaaaaaaaaa a"),text::line_element(10,1)};
    breaks=handle.wrap_line(oversized[..],10,{text::IndentMode.EXTRA_COLUMNS,2})!!;
    check(breaks.count==3,"Oversized carried inline suffix rejects an earlier word candidate"); boundary(breaks,0,10,2); boundary(breaks,1,18,2); boundary(breaks,2,21,0);
    char[306] indented;
    for (uint i=0;i<300;i++) indented[i]=' ';
    for (uint i=300;i<306;i++) indented[i]='a';
    fragments[0]=text::line_fragment((String)indented[..]);
    breaks=handle.wrap_line(fragments[..],302)!!;
    check(breaks.count==1,"Large leading indent remains bounded"); boundary(breaks,0,302,256);
}
fn void run()
{
    text::LineFragment[1] bad={text::line_element(-1,1)};
    check(@fault_is(text::wrapper_fragments(bad[..]),text::INVALID_TEXT),"Invalid inline widths reject before segmentation");
    io::printn("LineWrapper value checks passed: fragment input validation");
}

