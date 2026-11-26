// Independently specified QOI 1.0 byte packets; no encoder round-trip oracle.
module qoi_checks;
import image, std::io, libc;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("QOI CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void put32(char[] bytes, sz at, uint value)
{
    bytes[at] = (char)(value >> 24); bytes[at + 1] = (char)(value >> 16);
    bytes[at + 2] = (char)(value >> 8); bytes[at + 3] = (char)value;
}
fn char[] packet(char[] body, uint width, char channels = 4, char color_space = 0)
{
    char[] bytes = mem::new_array(char, body.len + 22);
    bytes[0] = 'q'; bytes[1] = 'o'; bytes[2] = 'i'; bytes[3] = 'f';
    put32(bytes, 4, width); put32(bytes, 8, 1);
    bytes[12] = channels; bytes[13] = color_space;
    foreach (i, byte : body) bytes[14 + i] = byte;
    bytes[bytes.len - 1] = 1;
    return bytes;
}
fn void golden(image::Registry* registry, char[] body, char[] expected, char channels = 4)
{
    char[] bytes = packet(body, (uint)(expected.len / 4), channels);
    defer mem::free(bytes);
    image::Owner owner = image::decode_qoi(registry, bytes)!!;
    defer owner.release()!!;
    char[] actual = mem::new_array(char, expected.len);
    defer mem::free(actual);
    check(owner.copy_rgba(actual)!! == expected.len, "Golden decoded byte count matches declared pixels");
    foreach (i, byte : expected)
    {
        if (actual[i] == byte) continue;
        io::eprintfn("QOI golden %d-byte fixture at byte %d: expected %d, got %d", expected.len, i, byte, actual[i]);
        check(false, "Decoded RGBA bytes match independent opcode/palette/alpha fixture");
    }
}
fn void run()
{
    image::Registry registry; registry.init()!!;
    char[19] all_ops = {255, 10, 20, 30, 40, 0x79, 0xa3, 0x96, 12, 0xc0, 254, 255, 0, 255, 255, 0, 0, 0, 255};
    char[28] expected = {10, 20, 30, 40, 11, 20, 29, 40, 15, 23, 30, 40, 10, 20, 30, 40, 10, 20, 30, 40, 255, 0, 255, 40, 0, 0, 0, 255};
    golden(&registry, all_ops[..], expected[..]);
    golden(&registry, all_ops[..], expected[..], 3);
    char[1] wrapped_diff = {0x40};
    char[4] wrapped_expected = {254, 254, 254, 255};
    golden(&registry, wrapped_diff[..], wrapped_expected[..], 3);
    char[6] initial_run = {0xc0, 254, 255, 0, 0, 53};
    char[12] initial_expected = {0, 0, 0, 255, 255, 0, 0, 255, 0, 0, 0, 255};
    golden(&registry, initial_run[..], initial_expected[..]);
    initial_run[0] = 0xc1;
    char[16] repeat_expected = {0, 0, 0, 255, 0, 0, 0, 255, 255, 0, 0, 255, 0, 0, 0, 255};
    golden(&registry, initial_run[..], repeat_expected[..]);
    initial_run[0] = 0xfd;
    char[256] longest;
    for (uint i = 3; i < longest.len; i += 4) longest[i] = 255;
    longest[62 * 4] = 255;
    golden(&registry, initial_run[..], longest[..]);
    char[] valid = packet(all_ops[..], 7);
    defer mem::free(valid);
    for (sz i = 0; i < valid.len; i++) check(@fault_is(image::decode_qoi(&registry, valid[:i]), image::INVALID_IMAGE), "Every truncated packet rejects without resource admission");
    char[1] one = {0xc0};
    char[] bytes = packet(one[..], 1);
    defer mem::free(bytes);
    bytes[13] = 1;
    check(@fault_is(image::decode_qoi(&registry, bytes), image::UNSUPPORTED_FORMAT), "Linear RGB source rejects instead of being mislabeled sRGB");
    bytes[13] = 2;
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "Invalid colorspace rejects");
    bytes[13] = 0; bytes[12] = 5;
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "Unknown channel count rejects");
    bytes[12] = 4; put32(bytes, 4, 513);
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "Dimensions are bounded before codec allocation");
    put32(bytes, 4, 0);
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "Zero dimensions reject before codec allocation");
    put32(bytes, 4, 0xffffffff);
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "Huge dimensions cannot wrap decoder allocation");
    put32(bytes, 4, 1); bytes[14] = 0xc1;
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "Run cannot exceed remaining declared pixels");
    bytes[14] = 254;
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "RGB opcode cannot consume end-marker bytes as payload");
    bytes[14] = 0xc0; bytes[bytes.len - 1] = 0;
    check(@fault_is(image::decode_qoi(&registry, bytes), image::INVALID_IMAGE), "Exact end marker required");
    char[2] repeated_index = {0, 0};
    char[] duplicate = packet(repeated_index[..], 2);
    defer mem::free(duplicate);
    check(@fault_is(image::decode_qoi(&registry, duplicate), image::INVALID_IMAGE), "Consecutive identical INDEX packets reject under format rule");
    registry.close()!!;
    io::printn("QOI checks passed: independent RGB/RGBA/index/diff/luma/run/alpha fixtures, initial run palette, truncation/dimension/packet/end bounds and atomic resource admission");
}
