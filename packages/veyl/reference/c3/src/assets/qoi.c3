// QOI 1.0 (2022-01-05): https://qoiformat.org/qoi-specification.pdf
// Original C3 preflight and decoder written from the specification; no codec
// implementation copied. The decoder polls Cancel once per output row.
module image;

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
fn uint qoi_hash(char[4] pixel) @private =>
    ((uint)pixel[0] * 3 + (uint)pixel[1] * 5 + (uint)pixel[2] * 7 + (uint)pixel[3] * 11) % 64;
// Output is always RGBA8; the header channel count is informational (spec).
fn Decoded? decode_qoi_pixels(char[] bytes, Limits limits, Cancel* cancel) @private
{
    Size size = qoi_preflight(bytes)!;
    if (size.width > limits.max_dimension || size.height > limits.max_dimension) return CAPACITY~;
    sz total = (sz)size.width * size.height;
    if ((usz)total > limits.max_pixel_bytes / CHANNELS) return CAPACITY~;
    poll_cancel(cancel)!;
    char[] pixels = mem::new_array(char, total * CHANNELS);
    bool adopted;
    defer { if (!adopted) mem::free(pixels); }
    char[4][64] seen;
    char[4] pixel = {0, 0, 0, 255};
    sz position = 14;
    sz end = bytes.len - 8;
    uint run = 0;
    for (sz i = 0; i < total; i++)
    {
        if (i % size.width == 0) poll_cancel(cancel)!;
        if (run)
        {
            run--;
        }
        else
        {
            if (position >= end) return INVALID_IMAGE~;
            char tag = bytes[position++];
            if (tag == 254 || tag == 255)
            {
                sz count = tag == 254 ? 3 : 4;
                if (count > end - position) return INVALID_IMAGE~;
                for (sz c = 0; c < count; c++) pixel[c] = bytes[position + c];
                position += count;
            }
            else
            {
                switch (tag >> 6)
                {
                    case 0:
                        pixel = seen[tag];
                    case 1:
                        pixel[0] = (char)(pixel[0] + ((tag >> 4) & 3) - 2);
                        pixel[1] = (char)(pixel[1] + ((tag >> 2) & 3) - 2);
                        pixel[2] = (char)(pixel[2] + (tag & 3) - 2);
                    case 2:
                        if (position >= end) return INVALID_IMAGE~;
                        char next = bytes[position++];
                        int green = (int)(tag & 63) - 32;
                        pixel[0] = (char)(pixel[0] + green + ((next >> 4) & 15) - 8);
                        pixel[1] = (char)(pixel[1] + green);
                        pixel[2] = (char)(pixel[2] + green + (next & 15) - 8);
                    default:
                        run = tag & 63;
                }
            }
            seen[qoi_hash(pixel)] = pixel;
        }
        sz at = i * CHANNELS;
        pixels[at] = pixel[0]; pixels[at + 1] = pixel[1]; pixels[at + 2] = pixel[2]; pixels[at + 3] = pixel[3];
    }
    if (run || position != end) return INVALID_IMAGE~;
    Decoded result = single_frame(size.width, size.height, pixels)!;
    adopted = true;
    return result;
}
// Main-thread convenience: decode_qoi_pixels + publish.
fn Owner? decode_qoi(Registry* registry, char[] bytes)
{
    registry_ok(registry)!;
    Limits limits;
    Decoded value = decode_qoi_pixels(bytes, limits.effective(), null)!;
    defer value.dispose();
    return publish(registry, &value);
}
