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
    paint_width_checks(atlas,lines.lines[0],opens,configurations);
    service.close()!!; system.clear()!!;
    checks::check(lines.lines[1].length()!!==2 && checks::@fault_is(system.close(),ownership::OWNERS_REMAIN),"Independent physical-line owners survive service close/font clear and prevent parent shutdown");
    lines.dispose(); system.close()!!;
    io::printn("Window paragraph synthetic checks passed: transactional boundary/row raster failure, raw/wrapped cache reuse and retained source lifetime");
}

// GPUI line.rs 466-526 selects paint-bounds width independently of wrap width.
fn void paint_width_checks(text::Atlas* atlas,text::StyledWrappedLine line,uint opens,uint configurations)
{
    text::LinePaintWidth width=text::line_paint_width(38.5f)!!;
    checks::check(checks::@fault_is(text::line_paint_width(-1),text::INVALID_TEXT) && checks::@fault_is(text::line_paint_width(1000001),text::INVALID_TEXT),"Paint width factory rejects negative and excessive values");
    checks::check(checks::@fault_is(text::line_paint_width(bitcast(0x7fc00000U,float)),text::INVALID_TEXT) && checks::@fault_is(text::line_paint_width(bitcast(0x7f800000U,float)),text::INVALID_TEXT) && text::line_paint_width(0)!!.enabled,"Paint width rejects nonfinite values and preserves explicit zero");
    text::WrapPlan plan=line.plan()!!;
    text::TextAlignment[3] alignments={text::TextAlignment.START,text::TextAlignment.CENTER,text::TextAlignment.END};
    foreach (i,alignment : alignments)
    {
        atlas.reset()!!; atlas.set_raster_scale(1.5f)!!;
        text::WrappedStyledLine fallback=atlas.prepare_styled_wrapped_line(line,alignment,0.375f)!!;
        text::WrappedStyledLine explicit_wrap=atlas.prepare_styled_wrapped_line(line,alignment,0.375f,text::line_paint_width(14)!!)!!;
        text::WrappedStyledLine override=atlas.prepare_styled_wrapped_line(line,alignment,0.375f,width)!!;
        float delta=(float)i*12.25f;
        checks::check(checks::near(fallback.line.rectangles[0].bounds.x,explicit_wrap.line.rectangles[0].bounds.x) && fallback.line.layers[0].run.pixel_width==explicit_wrap.line.layers[0].run.pixel_width,"Omitted paint width retains existing wrap-width geometry");
        checks::check(override.plan.count==plan.count && override.plan.clamped==plan.clamped && override.line.width==fallback.line.width && override.line.height==fallback.line.height && override.line.count==fallback.line.count,"Paint width leaves retained dimensions, rows and native layer count unchanged");
        foreach (j,row : plan.rows[:plan.count]) checks::check(override.plan.rows[j].first==row.first && override.plan.rows[j].last==row.last && override.plan.rows[j].origin==row.origin && override.plan.rows[j].width==row.width,"Paint override preserves every source wrap-plan field");
        foreach (j,rectangle : fallback.line.rectangles[:fallback.line.rectangle_count]) checks::check(checks::near(override.line.rectangles[j].bounds.x,rectangle.bounds.x+delta) && override.line.rectangles[j].bounds.y==rectangle.bounds.y && override.line.rectangles[j].bounds.width==rectangle.bounds.width,"START CENTER END paint width shifts source backgrounds without reshaping");
        checks::check(override.line.layers[0].run.pixel_scale()==1.5f && checks::near(override.line.layers[0].run.offset_y,fallback.line.layers[0].run.offset_y),"Fractional density and vertical phase survive width override");
    }
    atlas.reset()!!; atlas.pixels[17]=73;
    uint calls=backend::wrap_calls;
    checks::check(checks::@fault_is(atlas.prepare_styled_wrapped_line(line,text::TextAlignment.END,0.375f,{.enabled=true,.width=-1}),text::INVALID_TEXT) && backend::wrap_calls==calls,"Forged invalid paint width rejects before native raster work");
    backend::rich_fail_layer=1;
    checks::check(checks::@fault_is(atlas.prepare_styled_wrapped_line(line,text::TextAlignment.CENTER,0.375f,width),text::TEXT_FAILED),"Late override row-layer raster fault propagates"); backend::rich_fail_layer=uint::max;
    checks::check(atlas.x==1 && atlas.y==1 && !atlas.shelf_height && !atlas.count && !atlas.wrapped_styled_count && !atlas.string_count,"Invalid width and late override failure publish no atlas metadata");
    foreach (i,byte : atlas.pixels) checks::check(byte==(i==0 ? 255 : i==17 ? 73 : 0),"Invalid width and late override failure preserve every atlas pixel");
    checks::check(backend::retained_open_calls==opens && backend::retained_configure_calls==configurations,"Width overrides reuse the retained native layout without reopening or reconfiguration");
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
