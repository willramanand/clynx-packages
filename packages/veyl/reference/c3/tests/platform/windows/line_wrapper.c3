module native_line_wrapper_checks;
import text @public, platform::windows::dwrite @public, platform::windows::dwrite::slots @public, line_wrapper_checks, font_fixture, input, ownership, text::grapheme, std::math, std::io;
alias checks=module line_wrapper_checks;
alias dw=module platform::windows::dwrite;
alias slots=module platform::windows::dwrite::slots;
fn float oracle(text::Font font,float size,uint scalar)
{
    char[4] bytes; String value=input::encode((input::Scalar)scalar,bytes[..])!!;
    ushort[2] wide; int length=dw::to_utf16(65001,8,value.ptr,(int)value.len,&wide[0],2);
    dw::Layout raw; defer raw.close();
    checks::check(raw.open_font(wide[:length],size,font,true),"Independent DirectWrite scalar layout initializes");
    dw::Metrics metrics;
    checks::check(((dw::GetMetrics)raw.layout.table[slots::IDWRITETEXTLAYOUT_GETMETRICS])(raw.layout,&metrics)>=0,"Independent SDK GetMetrics succeeds for controls");
    // An isolated tab's width is obtained from HitTestTextPosition in pinned GPUI.
    if (scalar=='\t')
    {
        float x; float y; dw::HitMetrics hit;
        checks::check(((dw::HitPosition)raw.layout.table[slots::IDWRITETEXTLAYOUT_HITTESTTEXTPOSITION])(raw.layout,0,0,&x,&y,&hit)>=0,"Independent SDK tab hit width succeeds");
        return hit.width;
    }
    return metrics.trailing_width;
}
fn void run() @noinline
{
    uint baseline=dw::live_objects;
    text::FontRegistry fonts; fonts.init()!!;
    text::FontFile file=text::font_bytes(&fonts,font_fixture::METRICS[..])!!;
    text::WeakFontFile weak=file.downgrade()!!;
    text::Font font=file.select("GPUI-C3-MetricFont")!!;
    text::TextSystem system; system.init()!!;
    text::LineWrapperHandle handle=system.line_wrapper(font,15.5f)!!;
    text::WrapperData* data=text::wrapper_data(handle)!!;
    uint[13] scalars={'m','0','A',' ',0,'\t','\r','\n',0xb,0xc,0x85,0x2028,0x2029};
    foreach (scalar : scalars)
    {
        float actual=text::wrapper_char_width(handle,data,scalar)!!;
        float expected=oracle(font,15.5f,scalar);
        checks::check(math::abs(actual-expected)<0.0001f,"Source-style isolated Draw advances/tab HitTest agree with independent SDK width oracle, including controls");
    }
    checks::check(data.widths.ascii['m']==15.5f && data.widths.ascii['0']==7.75f,"Authored fractional scalar advances reach isolated wrapper unchanged");
    for (uint scalar=0x400;scalar<0x400+65;scalar++) (void)text::wrapper_char_width(handle,data,scalar)!!;
    checks::check(data.widths.count==text::LINE_WRAPPER_OTHER_LIMIT,"Non-ASCII scalar cache evicts within its declared bound");
    float recovered=text::wrapper_char_width(handle,data,0x400)!!;
    checks::check(math::is_finite(recovered) && recovered>=0 && data.widths.count==text::LINE_WRAPPER_OTHER_LIMIT,"Evicted Unicode scalar can be shaped and cached again without growing storage");
    String value="xe\u0301y";
    text::LineFragment[1] fragments={text::line_fragment(value)};
    grapheme::Boundaries graphemes=grapheme::boundaries(value)!!;
    text::WrapperBoundaries breaks=handle.wrap_line(fragments[..],0,{.mode=text::IndentMode.NO_INDENT})!!;
    foreach (boundary : breaks.entries[:breaks.count]) checks::check(graphemes.contains(boundary.ix),"Actual native isolated widths never split a grapheme during emergency wrapping");
    text::WrapperTruncated output=handle.truncate_line("m0m",20,".")!!;
    checks::check(output.changed && output.text.value()!!.len,"Native truncation executes isolated-character source path");
    (void)handle.truncate_line("\t\r\n\u2028\u2029\0m",10,".")!!;
    handle.release()!!;
    handle=system.line_wrapper(font,15.5f)!!;
    checks::check(text::wrapper_data(handle)!!.widths.ascii_set['m'],"Actual native cache returns through explicit release");
    file.release()!!; system.clear()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && checks::@fault_is(handle.wrap_line({},10),text::STALE_FONT_ID),"Wrapper caches do not pin stale sources or preserve FontId measurement authority after clear");
    handle.release()!!; system.close()!!; fonts.close()!!;
    checks::check(output.text.value()!!.len && dw::live_objects==baseline,"Copied truncation survives service/source close and every native temporary balances");
    io::printn("LineWrapper native checks passed: authored fractional widths, source Draw/tab HitTest control widths versus SDK oracle, grapheme boundaries, truncation, cache return and clear/source/native lifetimes");
}

