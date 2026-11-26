module fractional_text_checks;
import text @public, std::math, std::io, libc;
fn void check(bool ok,String message)
{ if (!ok) { io::eprintfn("Fractional text failure: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch error=#expression) return error==expected; return false; }
fn bool near(float a,float b) => math::abs(a-b)<0.0001f;
fn void run()
{
    text::Atlas* atlas=mem::new(text::Atlas); defer mem::free(atlas); atlas.reset()!!;
    float[7] invalid={0,-0.0f,-1,128.0001f,bitcast(0x7fc00000U,float),bitcast(0x7f800000U,float),bitcast(0xff800000U,float)};
    foreach (size : invalid)
    {
        check(@fault_is(atlas.measure("A",size),text::INVALID_TEXT) && @fault_is(atlas.prepare("A",size),text::INVALID_TEXT) &&
            @fault_is(atlas.measure_paragraph("A",size,100),text::INVALID_TEXT),"Invalid float sizes reject before native measurement or cache admission");
    }
    check(!atlas.count && !atlas.paragraph_count && !atlas.string_count && atlas.x==1 && atlas.y==1,"Invalid sizes preserve atlas state");
    text::valid("A",0.5f)!!; text::valid("A",15.5f)!!; text::valid("A",128)!!;
    io::printn("Fractional text V188 value checks passed: finite positive admission, invalid float rejection and unchanged atlas state");
}
