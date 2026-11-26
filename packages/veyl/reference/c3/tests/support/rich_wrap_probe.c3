module rich_wrap_probe_checks;
import text @public, text::backend @public, rich_wrap_checks, ui, std::io;
alias checks=module rich_wrap_checks;
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Font probe=text::font("GPUI-C3-RichProbe")!!;
    text::TextRun[2] styles={{.length=1,.font=probe,.color=ui::rgb(0xff0000),.has_background=true,.background=ui::rgb(0x111111)},
                            {.length=1,.font=probe,.color=ui::rgb(0x00ff00),.has_background=true,.background=ui::rgb(0x222222)}};
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=3; text::backend::rich_calls=0; text::backend::rich_fail_layer=uint::max;
    atlas.pixels[17]=73;
    checks::check(checks::@fault_is(atlas.prepare_wrapped_styled("AB",20,13,styles[..]),text::TEXT_FAILED) && text::backend::wrap_calls==3,"Later layer/row failure propagates after earlier masks finish");
    checks::check(!atlas.wrapped_styled_count && !atlas.string_count && !atlas.count && atlas.x==1 && atlas.y==1 && !atlas.shelf_height,"Later rich row failure publishes no metadata");
    foreach (i,byte : atlas.pixels) checks::check(byte==(i==0 ? 255 : i==17 ? 73 : 0),"Later rich row failure publishes no pixels");
    text::backend::wrap_fail_call=0; text::backend::wrap_calls=0;
    text::WrappedStyledLine result=atlas.prepare_wrapped_styled("AB",20,13,styles[..],{},0,text::TextAlignment.END)!!;
    checks::check(result.plan.count==2 && result.line.count==2 && result.line.rectangle_count==2 && result.line.rectangles[0].bounds.x==1 && result.line.rectangles[1].bounds.y==20 && atlas.wrapped_styled_count==1 && atlas.string_count==2,"Success publishes all styled rows and aligned rectangles together");
    uint calls=text::backend::wrap_calls;
    checks::check(atlas.prepare_wrapped_styled("AB",20,13,styles[..],{},0,text::TextAlignment.END)!!.line.layers[0].run.x==result.line.layers[0].run.x && text::backend::wrap_calls==calls,"Exact aligned rich cache hit avoids raster work");
    (void)atlas.prepare_wrapped_styled("AB",20,13,styles[..],{},0,text::TextAlignment.CENTER)!!;
    checks::check(atlas.wrapped_styled_count==2,"Alignment participates in rich cache identity");
    styles[0].background=ui::rgb(0x555555);
    (void)atlas.prepare_wrapped_styled("AB",20,13,styles[..],{},0,text::TextAlignment.END)!!;
    checks::check(atlas.wrapped_styled_count==3,"Background-only style changes retain separate rich cache identity");
    calls=text::backend::wrap_calls;
    text::WrappedStyledLine measured=atlas.measure_wrapped_styled("AB",20,13,styles[..])!!;
    checks::check(measured.plan.count==2 && !measured.line.count && text::backend::wrap_calls==calls && atlas.wrapped_styled_count==3,"Measurement computes row count with no pixel work");
    atlas.wrapped_styled_count=8;
    checks::check(checks::@fault_is(atlas.prepare_wrapped_styled("AB",20,14,styles[..]),text::TEXT_FULL) && text::backend::wrap_calls==calls,"Full rich cache rejects before native raster work");
    atlas.reset()!!;
    checks::check(!atlas.wrapped_styled_count,"Reset expires rich wrapped cache");
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=0;
    io::printn("Synthetic rich wrap V147 publication passed: later-layer row fault, exact pixel/metadata atomicity, alignment/styles/cache/measure/reset; not native raster evidence");
}
