module truncation_probe_checks;
import text @public, text::backend @public, truncation_checks, std::io;
alias checks=module truncation_checks;
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    text::Font font=text::font("GPUI-C3-WrapProbe")!!;
    text::backend::wrap_calls=0; text::backend::wrap_fail_call=0;
    text::WrappedRun prior=atlas.prepare_wrapped("AB",20,12,font)!!;
    char[] pixels=mem::new_array(char,text::WIDTH*text::HEIGHT); defer mem::free(pixels);
    foreach (i,byte : atlas.pixels) pixels[i]=byte;
    uint x=atlas.x; uint y=atlas.y; uint shelf=atlas.shelf_height; sz strings=atlas.string_count;
    // This synthetic provider opens AB but deliberately cannot open isolated A.
    checks::check(checks::@fault_is(atlas.truncate("AB",20,1,font,text::TruncateFrom.END,"A"),text::TEXT_FAILED),"Late isolated-character layout failure propagates");
    checks::check(checks::@fault_is(atlas.truncate_wrapped("AB\nAB",20,1,2,font,text::TruncateFrom.END,"A"),text::TEXT_FAILED),"Wrapped LF measurement failure propagates without changing earlier wrapped pixels");
    checks::check(atlas.wrapped_count==1 && atlas.string_count==strings && atlas.x==x && atlas.y==y && atlas.shelf_height==shelf && !atlas.count && !atlas.styled_count && !atlas.paragraph_count,"Later truncation measurement failure leaves earlier cache/placement intact");
    foreach (i,byte : atlas.pixels) checks::check(byte==pixels[i],"Late truncation failure preserves every prior pixel");
    checks::check(atlas.prepare_wrapped("AB",20,12,font)!!.run.x==prior.run.x,"Earlier wrapped result remains reusable after failed truncation");
    text::TruncatedText fit=atlas.truncate("AB",20,24,font,text::TruncateFrom.MIDDLE,"A")!!;
    checks::check(fit.value()!!=="AB" && !fit.plan.truncated,"Shaped-fit fast path skips unsupported isolated characters");
    io::printn("Synthetic truncation V150 probe passed: late isolated layout failure preserves prior pixels/cache and whole-shaped fit avoids unnecessary measurement");
}
