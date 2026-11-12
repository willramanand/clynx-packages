module window_paragraph_probe_checks;
import text @public, text::backend @public, fractional_text_checks, ui, ownership, std::io;
alias checks=module fractional_text_checks;
alias backend=module text::backend;
fn void run()
{
    text::TextSystem system; system.init()!!; text::WindowTextSystem service; service.init(&system)!!;
    text::Font font=text::font("GPUI-C3-WrapProbe")!!;
    text::TextRun[2] spans={{.length=1,.font=font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0xff0000)},
        {.length=4,.font=font,.color=ui::rgb(0xffffff),.has_background=true,.background=ui::rgb(0x0000ff)}};
    backend::retained_boundary_fail=true;
    checks::check(checks::@fault_is(service.shape_text("AB\nAB",20,spans[..]),text::TEXT_FAILED) && !service.cache.state.current.count && !service.cache.state.current.wrapped_count,"Boundary failure rolls back paragraph raw and wrapped maps");
    backend::retained_boundary_fail=false;
    text::StyledWrappedLines lines=service.shape_text("AB\nAB",20,spans[..],text::paragraph_lines(text::line_wrap(14)!!)!!)!!;
    text::paragraph_journal_lease_probe(&service.cache);
    uint opens=backend::retained_open_calls; uint configurations=backend::retained_configure_calls;
    text::StyledWrappedLines again=service.shape_text("AB\nAB",20,spans[..],text::paragraph_lines(text::line_wrap(14)!!)!!)!!;
    checks::check(backend::retained_open_calls==opens && backend::retained_configure_calls==configurations,"Repeated paragraph requests reuse raw/wrapped caches without opening or configuring native layouts"); again.dispose();
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    backend::rich_fail_layer=1;
    checks::check(checks::@fault_is(atlas.prepare_styled_wrapped_line(lines.lines[0]),text::TEXT_FAILED) && atlas.x==1 && atlas.y==1 && !atlas.shelf_height && atlas.pixels[0]==255 && !atlas.pixels[1],"Late retained row-layer failure preserves atlas positions and pixels");
    backend::rich_fail_layer=uint::max;
    text::WrappedStyledLine paint=atlas.prepare_styled_wrapped_line(lines.lines[0])!!;
    checks::check(paint.line.count==2 && paint.line.rectangle_count==2 && paint.plan.count==2 && backend::retained_open_calls==opens && backend::retained_configure_calls==configurations,"Retained paragraph painting preserves source background layers and original native geometry without reopen/configure");
    service.close()!!; system.clear()!!;
    checks::check(lines.lines[1].length()!!==2 && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Independent physical-line owners survive service close/font clear and prevent parent shutdown");
    lines.dispose(); system.close()!!;
    io::printn("Window paragraph synthetic checks passed: transactional boundary/row raster failure, raw/wrapped cache reuse and retained source lifetime");
}

// Test-only access to private journal machinery: independently retained cache
// owners of the same resource must not be confused with borrowed lease tokens.
module text;
import fractional_text_checks, ownership;
fn void paragraph_journal_lease_probe(LineCache* cache)
{
    LineCacheState* staged=mem::new(LineCacheState); *staged=*cache.state;
    TextLine raw=cache.state.current.lines[0].clone()!!;
    WrappedLine wrapped=cache.state.current.wrapped[0].clone()!!;
    staged.current.lines[staged.current.count++]=raw;
    staged.current.wrapped[staged.current.wrapped_count++]=wrapped;
    paragraph_discard_cache(staged,cache.state);
    fractional_text_checks::check(fractional_text_checks::@fault_is(raw.measurements(),ownership::STALE_HANDLE) &&
        fractional_text_checks::@fault_is(wrapped.plan(),ownership::STALE_HANDLE) && cache.state.current.lines[0].measurements()!!.width>0 && cache.state.current.wrapped[0].plan()!!.count>0,
        "Journal rollback releases independent clone leases of the same raw/wrapped resource and preserves borrowed originals");
}
