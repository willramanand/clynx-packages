module window_text_probe_checks;
import text @public, text::backend @public, fractional_text_checks, ui, ownership, input, std::io;
alias checks=module fractional_text_checks;
alias backend=module text::backend;
fn void run()
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::Font font=text::font("GPUI-C3-WrapProbe")!!;
    text::TextRun[2] spans={{.length=1,.font=font,.color=ui::rgb(0xff0000)},
        {.length=1,.font=font,.color=ui::rgb(0x00ff00),.underline=text::decoration()!!}};
    backend::retained_boundary_fail=true;
    checks::check(checks::@fault_is(service.shape_line("AB",20,spans[..]),text::TEXT_FAILED) && !service.cache.state.current.count && !service.cache.state.current.used,"Boundary configuration failure rolls back raw and styled publication");
    backend::retained_boundary_fail=false;
    text::StyledTextLine line=service.shape_line("AB",20,spans[..])!!;
    checks::check(line.decoration_count()!!==2 && service.cache.state.current.count==1,"Checked retry publishes the raw layout and immutable decorations");
    uint opens=backend::retained_open_calls; uint configurations=backend::retained_configure_calls;
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    backend::rich_fail_layer=1;
    checks::check(checks::@fault_is(atlas.prepare_styled_line(line),text::TEXT_FAILED) && !atlas.styled_count && !atlas.string_count && atlas.x==1 && atlas.y==1 && atlas.pixels[0]==255 && !atlas.pixels[1],"Late retained layer failure publishes no atlas metadata or pixels");
    backend::rich_fail_layer=uint::max;
    text::StyledLine paint=atlas.prepare_styled_line(line)!!;
    checks::check(paint.count==2 && paint.rectangle_count==1 && backend::retained_open_calls==opens && backend::retained_configure_calls==configurations,"Retained styled raster reuses the original backend without reopening or configuring");
    text::StyledTextLine copy=line.clone()!!; text::WeakStyledTextLine weak=line.downgrade()!!;
    service.close()!!; system.clear()!!;
    checks::check(copy.measurements()!!.width==24 && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Service close/font clear preserve styled owners and prevent parent shutdown");
    line.release()!!; copy.release()!!;
    checks::check(checks::@fault_is(weak.upgrade(),ownership::STALE_HANDLE),"Styled weak references expire after explicit final release");
    system.close()!!;
    text::TextSystem fallback; fallback.init()!!; text::WindowTextSystem other; other.init(&fallback)!!;
    text::Font[1] defaults={text::font("GPUI-C3-MetricsProbe")!!}; fallback.set_primary_fallbacks(defaults[..])!!;
    text::TextRun[1] missing={{.length=1,.font=text::font("GPUI-C3-Missing-Window-Font")!!,.color=ui::rgb(0xffffff)}};
    text::StyledTextLine resolved=other.shape_line("m",15.5f,missing[..])!!;
    text::TextLine raw=resolved.layout()!!;
    text::Font selected=raw.primary_font()!!;
    checks::check(checks::near(raw.measurements()!!.width,15.5f) && (String)selected.storage[:selected.length]=="GPUI-C3-MetricsProbe","Window style resolution uses the configured fallback engine");
    raw.release()!!; resolved.release()!!; other.close()!!; fallback.close()!!;
    io::printn("Window text V189 synthetic checks passed: boundary/raster failure rollback, no reopen, explicit owner lifetime and configured fallback");
}
