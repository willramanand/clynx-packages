module paragraph_probe_checks;
import text @public, text::backend @public, paragraph_checks, std::io;
alias checks=module paragraph_checks;
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Font font=text::font("GPUI-C3-WrapProbe")!!;
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=2;
    atlas.pixels[17]=73;
    checks::check(checks::@fault_is(atlas.prepare_paragraph("AB\nABAB",20,24,font,text::line_options(20)!!),text::TEXT_FAILED) && text::backend::wrap_calls==2,"Later physical-line failure propagates after earlier line pixels stage");
    checks::check(!atlas.paragraph_count && !atlas.string_count && !atlas.count && atlas.x==1 && atlas.y==1 && !atlas.shelf_height,"Later paragraph line publishes no cache/string/placement metadata");
    foreach (i,byte : atlas.pixels) checks::check(byte==(i==0 ? 255 : i==17 ? 73 : 0),"Later physical line failure preserves every public atlas pixel");
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=0;
    text::ParagraphRun result=atlas.prepare_paragraph("AB\nABAB",20,24,font,text::line_options(20)!!)!!;
    checks::check(result.plan.physical_count==2 && result.plan.count==3 && result.run.height==60 && atlas.paragraph_count==1 && atlas.string_count==7,"Successful paragraph publishes all hard/soft lines together");
    uint calls=text::backend::wrap_calls;
    checks::check(atlas.prepare_paragraph("AB\nABAB",20,24,font,text::line_options(20)!!)!!.run.x==result.run.x && text::backend::wrap_calls==calls,"Exact paragraph repeat reuses flattened mask");
    text::ParagraphRun measured=atlas.measure_paragraph("AB\nABAB",20,24,font,text::line_options(20)!!)!!;
    checks::check(measured.plan.count==3 && !measured.run.pixel_width && text::backend::wrap_calls==calls && atlas.paragraph_count==1,"Paragraph measurement performs no pixel/cache publication");
    (void)atlas.prepare_paragraph("AB\nABAB",20,24,font,text::line_options(20)!!,false)!!;
    checks::check(atlas.paragraph_count==2,"Soft-wrap policy participates in paragraph cache identity");
    uint x=atlas.x; uint y=atlas.y; sz strings=atlas.string_count; calls=text::backend::wrap_calls;
    atlas.paragraph_count=8;
    checks::check(checks::@fault_is(atlas.prepare_paragraph("AB\nABAB",20,25,font,text::line_options(20)!!),text::TEXT_FULL) && atlas.x==x && atlas.y==y && atlas.string_count==strings && text::backend::wrap_calls==calls,"Paragraph cache capacity rejects before staged native work");
    atlas.reset()!!; checks::check(!atlas.paragraph_count,"Reset expires paragraph cache metadata");
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=0;
    io::printn("Synthetic paragraph V148 publication passed: later hard-line failure, exact pixels/metadata atomicity, cache/measure/wrap/reset; not native raster evidence");
}
