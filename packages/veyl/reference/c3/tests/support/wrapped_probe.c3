module wrapped_probe_checks;
import text @public, text::backend @public, wrapped_text_checks, std::io;
alias checks=module wrapped_text_checks;
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Font font=text::font("GPUI-C3-WrapProbe")!!;
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=2;
    atlas.pixels[17]=73;
    checks::check(checks::@fault_is(atlas.prepare_wrapped("ABAB",20,13,font),text::TEXT_FAILED),"Later native row failure propagates");
    checks::check(!atlas.wrapped_count && !atlas.count && !atlas.string_count && atlas.x==1 && atlas.y==1 && !atlas.shelf_height && text::backend::wrap_calls==2,"Partial row staging publishes no metadata/strings/cache");
    foreach (i,byte : atlas.pixels) checks::check(byte==(i==0 ? 255 : i==17 ? 73 : 0),"Partial row staging publishes no atlas pixels");
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=0;
    text::WrappedRun run=atlas.prepare_wrapped("ABAB",20,13,font)!!;
    checks::check(run.plan.count==4 && run.run.width==13 && run.run.height==80 && atlas.wrapped_count==1 && atlas.string_count==4 && text::backend::wrap_calls==4,"All rows publish together after success");
    uint calls=text::backend::wrap_calls;
    checks::check(atlas.prepare_wrapped("ABAB",20,13,font)!!.run.x==run.run.x && atlas.wrapped_count==1 && text::backend::wrap_calls==calls,"Exact wrapped cache identity avoids re-rasterization");
    checks::check(atlas.prepare_wrapped("ABAB",20,24,font)!!.plan.count==2 && atlas.wrapped_count==2,"Width changes plan and cache identity");
    checks::check(atlas.prepare_wrapped("ABAB",20,24,font,{},1)!!.plan.clamped && atlas.wrapped_count==3,"Requested clamp participates in cache identity");
    text::WrappedRun measured=atlas.measure_wrapped("ABAB",20,13,font)!!;
    checks::check(measured.plan.count==4 && !measured.run.pixel_width && atlas.wrapped_count==3,"Measurement changes no raster cache");
    calls=text::backend::wrap_calls; uint x=atlas.x; uint y=atlas.y; sz strings=atlas.string_count;
    atlas.wrapped_count=8;
    checks::check(checks::@fault_is(atlas.prepare_wrapped("AB",20,14,font),text::TEXT_FULL) && text::backend::wrap_calls==calls && atlas.x==x && atlas.y==y && atlas.string_count==strings,"Full wrapped cache rejects before raster work");
    atlas.reset()!!;
    checks::check(!atlas.wrapped_count,"Atlas reset expires wrapped cache metadata");
    io::printn("Synthetic wrap V145 publication passed: staged later-row failure, cache/width/clamp/measure/reset and pixel preservation; not native raster evidence");
}
