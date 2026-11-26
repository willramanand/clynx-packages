// Synthetic executor/backend evidence only; native cases are separate.
module fractional_probe_checks;
import text @public, text::backend @public, fractional_text_checks, input, ownership, std::io;
alias checks=module fractional_text_checks;
alias backend=module text::backend;
fn void run()
{
    uint opened=backend::face_layout_opened; uint closed=backend::face_layout_closed;
    text::TextSystem system; system.init()!!;
    text::FontId id=system.font_id(text::font("GPUI-C3-MetricsProbe")!!)!!;
    checks::check(checks::near(system.layout_width(id,15.5f,(input::Scalar)'m')!!,15.5f) &&
        checks::near(system.layout_width(id,15,(input::Scalar)'m')!!,15),"Fractional isolated widths reach the backend without integer truncation");
    uint calls=backend::face_layout_opened;
    (void)system.layout_width(id,15.5f,(input::Scalar)'m')!!;
    checks::check(backend::face_layout_opened==calls,"Equal fractional scalar widths reuse their cache entry");
    float adjacent=15.5f.nexthigher();
    (void)system.layout_width(id,adjacent,(input::Scalar)'m')!!;
    checks::check(backend::face_layout_opened==calls+1,"Adjacent representable sizes have distinct isolated-width keys");
    text::LineCache cache; cache.init(&system)!!;
    text::TextLine line=cache.layout_line("m",15.5f,id)!!;
    text::TextLine hit=cache.layout_line("m",15.5f,id)!!;
    text::TextLine neighbor=cache.layout_line("m",adjacent,id)!!;
    text::TextLine integer=cache.layout_line("m",15,id)!!;
    checks::check(cache.state.current.count==3 && line.font_size()!!==15.5f && neighbor.font_size()!!==adjacent && integer.font_size()!!==15 &&
        checks::near(line.measurements()!!.width,15.5f) && checks::near(line.caret(1)!!.x,15.5f),"Retained exact keys preserve fractional metadata and geometry");
    text::WrappedLine wrapped=cache.layout_wrapped_line("m",15.5f,id,text::line_wrap(20)!!)!!;
    checks::check(wrapped.font_size()!!==15.5f && checks::near(wrapped.size()!!.height,15.5f),"Wrapped cache and metadata preserve fractional size");
    uint count=cache.state.current.count; uint used=cache.state.current.used;
    calls=backend::retained_open_calls;
    checks::check(checks::@fault_is(cache.layout_line("m",bitcast(0x7fc00000U,float),id),text::INVALID_TEXT) &&
        cache.state.current.count==count && cache.state.current.used==used && backend::retained_open_calls==calls,"NaN rejects before native work and cache publication");
    backend::face_fail_configure=true;
    checks::check(checks::@fault_is(cache.layout_line("m",16.25f,id),text::TEXT_FAILED) && cache.state.current.count==count,"Failed fractional native configuration publishes no retained cache entry");
    backend::face_fail_configure=false;
    cache.finish_frame()!!;
    text::TextLine promoted=cache.layout_line("m",15.5f,id)!!;
    checks::check(promoted.font_size()!!==15.5f && cache.state.current.count==1,"Previous-frame promotion keeps the exact fractional key");
    system.clear()!!;
    checks::check(checks::near(line.selection_regions(0,1)!!.storage[0].width,15.5f),"Old retained fractional geometry survives font clear");
    promoted.release()!!; wrapped.release()!!; integer.release()!!; neighbor.release()!!; hit.release()!!; line.release()!!;
    cache.close()!!; system.close()!!;
    checks::check(backend::face_layout_opened-opened==backend::face_layout_closed-closed,"Every fractional width/layout owner closes exactly once");
    io::printn("Fractional text V188 synthetic checks passed: exact keys, neighboring sizes, native failures, promotion, geometry and explicit ownership");
}
