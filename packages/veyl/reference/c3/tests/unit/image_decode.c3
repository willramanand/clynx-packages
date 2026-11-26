module image_decode_checks;
import image, image_fixtures, platform, std::hash::crc32, std::io, libc;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("IMAGE DECODE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn uint get32(char[] bytes, sz at) => ((uint)bytes[at] << 24) | ((uint)bytes[at + 1] << 16) | ((uint)bytes[at + 2] << 8) | bytes[at + 3];
fn void put32(char[] bytes, sz at, uint value)
{
    bytes[at] = (char)(value >> 24); bytes[at + 1] = (char)(value >> 16); bytes[at + 2] = (char)(value >> 8); bytes[at + 3] = (char)value;
}
fn sz find_chunk(char[] bytes, String name, bool empty = false)
{
    for (sz at = 8; at < bytes.len; at += (sz)get32(bytes, at) + 12)
    {
        if ((String)bytes[at + 4:4] == name && (!empty || !get32(bytes, at))) return at;
    }
    check(false, "Original fixture contains required chunk"); return 0;
}
fn void checksum(char[] bytes, sz at)
{
    uint length = get32(bytes, at);
    put32(bytes, at + 8 + length, crc32::hash(bytes[at + 4:(sz)length + 4]));
}
fn void copy(char[] target, char[] source) { foreach (i, byte : source) target[i] = byte; }
fn void run()
{
    image::Registry registry; registry.init()!!;
    char[] source = image_fixtures::CASES[0].encoded;
    if (!platform::capabilities().native_image_decode)
    {
        check(@fault_is(image::decode(&registry, source), image::UNSUPPORTED_FORMAT), "Portable backend rejects native format explicitly after shared preflight");
    }
    char[] bytes = mem::new_array(char, source.len);
    defer mem::free(bytes);
    copy(bytes, source);
    bytes[16] ^= 1;
    check(@fault_is(image::decode(&registry, bytes), image::INVALID_IMAGE), "PNG CRC corruption rejects before backend access");
    copy(bytes, source); put32(bytes, 16, image::MAX_DIMENSION+1); checksum(bytes, 8);
    check(@fault_is(image::decode(&registry, bytes), image::INVALID_IMAGE), "Oversized PNG dimensions reject even with valid CRC");
    put32(bytes, 16, 0); checksum(bytes, 8);
    check(@fault_is(image::decode(&registry, bytes), image::INVALID_IMAGE), "Zero PNG dimension rejects before native allocation");
    copy(bytes, source);
    sz gamma = find_chunk(bytes, "gAMA");
    put32(bytes, gamma + 8, 100000); checksum(bytes, gamma);
    check(@fault_is(image::decode(&registry, bytes), image::UNSUPPORTED_FORMAT), "Unsupported explicit gamma cannot be mislabeled sRGB");
    copy(bytes, source);
    sz srgb = find_chunk(bytes, "sRGB");
    bytes[srgb + 8] = 4; checksum(bytes, srgb);
    check(@fault_is(image::decode(&registry, bytes), image::INVALID_IMAGE), "Unknown sRGB intent rejects");
    copy(bytes, source);
    sz empty = find_chunk(bytes, "IDAT", true);
    bytes[empty + 4] = 't'; bytes[empty + 5] = 'E'; bytes[empty + 6] = 'X'; bytes[empty + 7] = 't'; checksum(bytes, empty);
    check(@fault_is(image::decode(&registry, bytes), image::INVALID_IMAGE), "Nonconsecutive IDAT chunks reject even with valid per-chunk CRC");
    copy(bytes, source);
    bytes[gamma + 4] = 'T'; bytes[gamma + 5] = 'E'; bytes[gamma + 6] = 'S'; bytes[gamma + 7] = 'T'; checksum(bytes, gamma);
    check(@fault_is(image::decode(&registry, bytes), image::UNSUPPORTED_FORMAT), "Unknown critical PNG feature rejects explicitly");
    for (sz length = 0; length < source.len; length++)
    {
        check(@fault_is(image::decode(&registry, source[:length]), image::INVALID_IMAGE), "Every truncated PNG fixture rejects before image publication");
    }
    registry.close()!!;
    io::printn("Image preflight checks passed: explicit absent backend, CRC/dimensions/colorspace/order/critical feature rejection and complete truncation sweep");
}
