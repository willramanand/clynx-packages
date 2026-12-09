module grapheme_checks;
import text::grapheme, grapheme_fixtures, input, std::io, libc;
alias g = module text::grapheme;
alias f = module grapheme_fixtures;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("GRAPHEME CHECK FAILED: %s", message); libc::exit(1); }
}
fn void run()
{
    char[g::LIMIT] bytes;
    foreach (index, sample : f::CASES)
    {
        sz count = 0;
        foreach (scalar : f::SCALARS[sample.start:sample.count])
        {
            String encoded = input::encode((input::Scalar)scalar, bytes[count:4])!!;
            count += encoded.len;
        }
        g::Boundaries actual = g::boundaries((String)bytes[:count])!!;
        if (actual.count != sample.boundary_count)
        {
            io::eprintfn("Unicode17 case %d count: %d, expected %d", index + 1, actual.count, sample.boundary_count); libc::exit(1);
        }
        for (uint i = 0; i < actual.count; i++)
        {
            if (actual.offsets[i] != f::BOUNDARIES[sample.boundary_start + i])
            {
                io::eprintfn("Unicode17 case %d offset %d: %d, expected %d", index + 1, i, actual.offsets[i], f::BOUNDARIES[sample.boundary_start + i]); libc::exit(1);
            }
        }
    }
    check(g::boundaries("")!!.count == 1, "Empty input has one offset sentinel and zero graphemes");
    check(g::boundaries("á")!!.count == 2, "Base and combining accent remain one cluster");
    check(g::boundaries("👨‍👩‍👧‍👦")!!.count == 2, "Emoji ZWJ family remains one cluster");
    check(g::boundaries("🇺🇸🇨🇦")!!.count == 3, "Regional indicators pair by parity");
    io::printfn("Unicode17 extended grapheme checks passed: %d official UAX29r47 conformance cases", f::CASES.len);
}
