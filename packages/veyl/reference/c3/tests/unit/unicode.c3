module unicode_checks;
import text::unicode, std::io, libc;
macro bool @bad_offset(#expression)
{
    if (catch err = #expression) return err == unicode::INVALID_OFFSET;
    return false;
}
fn void check(bool value) { if (!value) libc::exit(1); }
fn void run()
{
    check(unicode::valid_utf8("ASCII café مرحبا 世界 😀"));
    char[1] continuation = {0x80};
    char[2] truncated = {0xe2, 0x82};
    char[3] overlong = {0xe0, 0x80, 0x80};
    char[3] surrogate = {0xed, 0xa0, 0x80};
    char[4] maximum = {0xf4, 0x8f, 0xbf, 0xbf};
    char[4] out_of_range = {0xf4, 0x90, 0x80, 0x80};
    check(!unicode::valid_utf8((String)continuation[..]));
    check(!unicode::valid_utf8((String)truncated[..]));
    check(!unicode::valid_utf8((String)overlong[..]));
    check(!unicode::valid_utf8((String)surrogate[..]));
    check(unicode::valid_utf8((String)maximum[..]));
    check(!unicode::valid_utf8((String)out_of_range[..]));
    check(!unicode::single_line("a\nb"));
    check(!unicode::single_line("ab"));
    check(!unicode::single_line("a b"));
    check(!unicode::single_line("a b"));
    check(unicode::single_line("مرحبا café 😀"));
    check(unicode::utf16_offset("A😀éB", 5)!! == 3);
    check(unicode::utf8_offset("A😀éB", 3)!! == 5);
    check(unicode::utf16_offset("A😀éB", 8)!! == 5);
    check(unicode::utf8_offset("A😀éB", 5)!! == 8);
    check(@bad_offset(unicode::utf16_offset("A😀éB", 2)));
    check(@bad_offset(unicode::utf8_offset("A😀éB", 2)));
    check(@bad_offset(unicode::utf8_offset("A", 2)));
    check(unicode::utf16_offset("", 0)!! == 0 && unicode::utf8_offset("", 0)!! == 0);
    io::printn("Portable Unicode scalar validation passed");
}
