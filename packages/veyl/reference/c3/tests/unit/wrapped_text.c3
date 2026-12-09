module wrapped_text_checks;
import text @public, std::io, libc;
fn void check(bool condition,String message)
{ if (!condition) { io::eprintfn("WRAPPED TEXT V145 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    float[4] invalid={-1,1000001,bitcast(0x7fc00000U,float),bitcast(0x7f800000U,float)};
    foreach (width : invalid)
    {
        check(@fault_is(atlas.prepare_wrapped("",20,width),text::INVALID_TEXT) && @fault_is(atlas.measure_wrapped("AB",20,width),text::INVALID_TEXT),"Invalid wrap width rejects before native work or empty handling");
    }
    check(@fault_is(atlas.prepare_wrapped("AB",20,12,{},{},65),text::INVALID_TEXT),"Unsupported clamp capacity rejects");
    atlas.thread=0;
    check(@fault_is(atlas.prepare_wrapped("AB",20,12),text::WRONG_THREAD),"Wrap raster thread guard remains checked");
    io::printn("Wrapped text V145 admission passed: bounded finite widths, explicit clamp capacity and runtime thread rejection");
}
