module window_text_paragraph_checks;
import text @public, fractional_text_checks, std::io;
alias checks=module fractional_text_checks;
fn void run()
{
    text::ParagraphLineOptions none=text::paragraph_lines()!!;
    text::ParagraphLineOptions zero=text::paragraph_lines({},true,0)!!;
    checks::check(!none.has_clamp && zero.has_clamp && !zero.line_clamp && !zero.wrap.enabled,"Paragraph options distinguish absent/explicit-zero clamp independently of wrapping");
    checks::check(checks::@fault_is(text::paragraph_lines({},false,1),text::INVALID_TEXT) && checks::@fault_is(text::paragraph_lines({},true,65),text::INVALID_TEXT) && checks::@fault_is(text::paragraph_lines(text::line_wrap(12,2)!!),text::INVALID_TEXT),"Paragraph options reject ambiguous nested clamps and out-of-bound budgets");
    text::WindowTextSystem service;
    checks::check(checks::@fault_is(service.shape_text("",20,{}),text::LINE_CACHE_CLOSED),"Uninitialized multiline service rejects before shaping");
    text::StyledWrappedLines empty; empty.dispose();
    io::printn("Window paragraph value checks passed: independent clamp presence, bounded options and checked service entry");
}
