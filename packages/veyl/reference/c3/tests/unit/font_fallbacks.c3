module fallback_checks;
import text @public, ownership, std::io, libc;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("FALLBACK V155 FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err==expected; return false; }
fn void values()
{
    text::FontFallbacks unset;
    check(@fault_is(unset.family_count(),ownership::STALE_HANDLE),"Unissued fallback owner rejects before registry access");
    text::Font clear=text::font()!!.with_fallbacks(unset)!!;
    check(!text::sourced_fallbacks(clear),"Unissued zero owner explicitly selects ordinary default fallback");
    text::FontRegistry registry; registry.init()!!;
    String[9] too_many={"a","b","c","d","e","f","g","h","i"};
    check(@fault_is(text::font_fallbacks(&registry,too_many[..]),text::INVALID_TEXT) && !registry.fallbacks,"Family count rejects before native or registry allocation");
    String[1] invalid={"bad\nfamily"};
    check(@fault_is(text::font_fallbacks(&registry,invalid[..]),text::INVALID_TEXT) && !registry.fallbacks,"Family UTF8/control validation precedes resource construction");
    text::Font[1] styled={text::font("Segoe UI",700)!!};
    check(@fault_is(text::font_fallback_sources(&registry,styled[..]),text::INVALID_TEXT),"Family-only source API rejects hidden face-property loss");
    registry.close()!!;
    io::printn("Font fallback V155 admission passed: unissued/clear selectors, bounded copied families and explicit family-only properties");
}
