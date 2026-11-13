// QOI 1.0 (2022-01-05): https://qoiformat.org/qoi-specification.pdf
// Reuses C3 v0.8.5_1 std::compression::qoi. No codec implementation copied.
// Pinned qoi.c3 SHA256: 130d2b47d3b4c445c7820b631ea9fa65045d894638fd322e7d5ec3f75b18c185.
module image;
import std::compression::qoi;

fn uint big32(char[] bytes, sz offset) @private =>
    ((uint)bytes[offset] << 24) | ((uint)bytes[offset + 1] << 16) | ((uint)bytes[offset + 2] << 8) | bytes[offset + 3];
fn Size? qoi_preflight(char[] bytes) @private
{
    if (bytes.len < 23 || bytes.len > (sz)MAX_DIMENSION * MAX_DIMENSION * 5 + 22) return INVALID_IMAGE~;
    if (bytes[0] != 'q' || bytes[1] != 'o' || bytes[2] != 'i' || bytes[3] != 'f') return INVALID_IMAGE~;
    uint width = big32(bytes, 4);
    uint height = big32(bytes, 8);
    if (!width || !height || width > MAX_DIMENSION || height > MAX_DIMENSION || (bytes[12] != 3 && bytes[12] != 4) || bytes[13] > 1) return INVALID_IMAGE~;
    if (bytes[13] == 1) return UNSUPPORTED_FORMAT~;
    sz remaining = (sz)width * height;
    sz end = bytes.len - 8;
    for (sz i = end; i < bytes.len - 1; i++) if (bytes[i] != 0) return INVALID_IMAGE~;
    if (bytes[bytes.len - 1] != 1) return INVALID_IMAGE~;
    sz position = 14;
    uint previous = 256;
    while (remaining)
    {
        if (position == end) return INVALID_IMAGE~;
        uint tag = bytes[position];
        sz length = 1;
        sz pixels = 1;
        if (tag == 254) { length = 4; }
        else if (tag == 255) { length = 5; }
        else if ((tag & 192) == 192) { pixels = (sz)((tag & 63) + 1); }
        else if ((tag & 192) == 128) { length = 2; }
        if (length > end - position || pixels > remaining || (tag < 64 && tag == previous)) return INVALID_IMAGE~;
        previous = tag; position += length; remaining -= pixels;
    }
    if (position != end) return INVALID_IMAGE~;
    return {width, height};
}
fn Owner? decode_qoi(Registry* registry, char[] bytes)
{
    registry_ok(registry)!;
    Size size = qoi_preflight(bytes)!;
    char[] normalized;
    defer { if (normalized.len) mem::free(normalized); }
    char[] input = bytes;
    if (bytes[14] >= 192 && bytes[14] <= 253)
    {
        // The pinned std decoder does not seed opaque black into index 53 when
        // the first opcode is RUN. Emit its first pixel as RGB black so that
        // later INDEX 53 observes the required seen-pixel palette entry. This
        // preserves both pixel count and values, including residual runs.
        uint repeat = (uint)bytes[14] - 191;
        sz extra = repeat > 1 ? 4 : 3;
        normalized = mem::new_array(char, bytes.len + extra);
        for (sz i = 0; i < 14; i++) normalized[i] = bytes[i];
        normalized[14] = 254;
        sz next = 18;
        if (repeat > 1) { normalized[18] = (char)(192 + repeat - 2); next++; }
        for (sz i = 15; i < bytes.len; i++) normalized[next++] = bytes[i];
        input = normalized;
    }
    qoi::QOIDesc description;
    char[] pixels = qoi::decode(mem, input, &description, qoi::QOIChannels.RGBA) ?? DECODE_FAILED~!;
    defer mem::free(pixels);
    if (description.width != (int)size.width || description.height != (int)size.height || pixels.len != (sz)size.width * size.height * CHANNELS) return DECODE_FAILED~;
    return rgba(registry, size.width, size.height, pixels);
}
