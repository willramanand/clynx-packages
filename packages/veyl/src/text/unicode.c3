module text::unicode;
// Strict scalar validation independent of any platform decoder or font engine.
fn bool valid_utf8(String value)
{
    sz cursor = 0;
    while (cursor < value.len)
    {
        uint first = value[cursor++];
        if (first < 0x80) continue;
        uint count;
        uint scalar;
        uint minimum;
        if (first >= 0xc2 && first <= 0xdf) { count = 1; scalar = first & 31; minimum = 0x80; }
        else if (first >= 0xe0 && first <= 0xef) { count = 2; scalar = first & 15; minimum = 0x800; }
        else if (first >= 0xf0 && first <= 0xf4) { count = 3; scalar = first & 7; minimum = 0x10000; }
        else { return false; }
        if ((sz)count > value.len - cursor) return false;
        for (uint i = 0; i < count; i++)
        {
            uint next = value[cursor++];
            if (next < 0x80 || next > 0xbf) return false;
            scalar = (scalar << 6) | (next & 63);
        }
        if (scalar < minimum || scalar > 0x10ffff || (scalar >= 0xd800 && scalar <= 0xdfff)) return false;
    }
    return true;
}
fn bool single_line(String value)
{
    if (!valid_utf8(value)) return false;
    foreach (index, c : value)
    {
        if (c < 32 || c == 127) return false;
        // C1 controls include NEL. Unicode LS and PS also create new lines.
        if (c == 0xc2 && index + 1 < value.len && value[index + 1] >= 0x80 && value[index + 1] <= 0x9f) return false;
        if (c == 0xe2 && index + 2 < value.len && value[index + 1] == 0x80 && (value[index + 2] == 0xa8 || value[index + 2] == 0xa9)) return false;
    }
    return true;
}
