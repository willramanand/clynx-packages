module image;
import image::backend @public, std::hash::crc32;
import image::codec @public;
const MAX_ENCODED = 80 * 1024 * 1024;

fn bool chunk_letter(char byte) @private => (byte >= 'A' && byte <= 'Z') || (byte >= 'a' && byte <= 'z');
fn Size? png_preflight(char[] bytes) @private
{
    if (bytes.len < 57 || bytes[0] != 137 || bytes[1] != 'P' || bytes[2] != 'N' || bytes[3] != 'G' ||
        bytes[4] != 13 || bytes[5] != 10 || bytes[6] != 26 || bytes[7] != 10) return INVALID_IMAGE~;
    bool header, palette, data, ended, transparency, gamma, chroma, srgb;
    uint color, depth, palette_count;
    Size size;
    sz position = 8;
    sz compressed = 0;
    while (position < bytes.len)
    {
        if (bytes.len - position < 12) return INVALID_IMAGE~;
        uint length = big32(bytes, position);
        if ((sz)length > bytes.len - position - 12) return INVALID_IMAGE~;
        for (sz i = 0; i < 4; i++) if (!chunk_letter(bytes[position + 4 + i])) return INVALID_IMAGE~;
        if (bytes[position + 6] & 32) return INVALID_IMAGE~;
        if (crc32::hash(bytes[position + 4:(sz)length + 4]) != big32(bytes, position + 8 + length)) return INVALID_IMAGE~;
        String kind = (String)bytes[position + 4:4];
        sz start = position + 8;
        if (!header && kind != "IHDR") return INVALID_IMAGE~;
        if (data && kind != "IDAT") ended = true;
        switch (kind)
        {
            case "IHDR":
                if (header || length != 13) return INVALID_IMAGE~;
                uint width = big32(bytes, start);
                uint height = big32(bytes, start + 4);
                if (!width || !height || width > MAX_DIMENSION || height > MAX_DIMENSION) return INVALID_IMAGE~;
                size = {width, height};
                depth = bytes[start + 8]; color = bytes[start + 9];
                bool valid = (color == 0 && (depth == 1 || depth == 2 || depth == 4 || depth == 8 || depth == 16)) ||
                    (color == 3 && (depth == 1 || depth == 2 || depth == 4 || depth == 8)) ||
                    ((color == 2 || color == 4 || color == 6) && (depth == 8 || depth == 16));
                if (!valid || bytes[start + 10] || bytes[start + 11] || bytes[start + 12] > 1) return INVALID_IMAGE~;
                header = true;
            case "PLTE":
                if (data || palette || transparency || !length || length > 768 || length % 3 || color == 0 || color == 4) return INVALID_IMAGE~;
                palette_count = length / 3;
                if (color == 3 && palette_count > (1u << depth)) return INVALID_IMAGE~;
                palette = true;
            case "IDAT":
                if (ended || (color == 3 && !palette)) return INVALID_IMAGE~;
                data = true; compressed += length;
            case "IEND":
                if (length || !data || !compressed || position + 12 != bytes.len) return INVALID_IMAGE~;
                return size;
            case "tRNS":
                if (data || transparency) return INVALID_IMAGE~;
                if (color == 3)
                {
                    if (!palette || !length || length > palette_count) return INVALID_IMAGE~;
                }
                else if (color == 0)
                {
                    if (length != 2 || (((uint)bytes[start] << 8) | bytes[start + 1]) >= (1u << depth)) return INVALID_IMAGE~;
                }
                else if (color == 2)
                {
                    if (length != 6) return INVALID_IMAGE~;
                    for (sz i = 0; i < 6; i += 2)
                    {
                        if ((((uint)bytes[start + i] << 8) | bytes[start + i + 1]) >= (1u << depth)) return INVALID_IMAGE~;
                    }
                }
                else { return INVALID_IMAGE~; }
                transparency = true;
            case "sRGB":
                if (data || palette || srgb || length != 1 || bytes[start] > 3) return INVALID_IMAGE~;
                srgb = true;
            case "gAMA":
                if (data || palette || gamma || length != 4 || !big32(bytes, start)) return INVALID_IMAGE~;
                if (big32(bytes, start) != 45455) return UNSUPPORTED_FORMAT~;
                gamma = true;
            case "cHRM":
                if (data || palette || chroma || length != 32) return INVALID_IMAGE~;
                uint[8] coordinates = {31270, 32900, 64000, 33000, 30000, 60000, 15000, 6000};
                foreach (i, coordinate : coordinates) if (big32(bytes, start + i * 4) != coordinate) return UNSUPPORTED_FORMAT~;
                chroma = true;
            case "iCCP": case "cICP": case "mDCV": case "cLLI":
            case "acTL": case "fcTL": case "fdAT": return UNSUPPORTED_FORMAT~;
            default:
                if (!(bytes[position + 4] & 32)) return UNSUPPORTED_FORMAT~;
        }
        position += (sz)length + 12;
    }
    return INVALID_IMAGE~;
}
// Native raster adapter (WIC on Windows). The backend checks Limits after
// reading the frame size and before allocating RGBA output.
fn Decoded? decode_native_pixels(char[] bytes, backend::Format format, Limits limits, Cancel* cancel) @private
{
    poll_cancel(cancel)!;
    backend::Decoded value = backend::decode(bytes, format, limits, cancel)!;
    defer value.close();
    if (!value.width || !value.height || value.width > limits.max_dimension || value.height > limits.max_dimension) return DECODE_FAILED~;
    poll_cancel(cancel)!;
    Decoded result = single_frame(value.width, value.height, value.pixels)!;
    value.pixels = {};
    return result;
}
fn Decoded? decode_png_pixels(char[] bytes, Limits limits, Cancel* cancel) @private
{
    Size size = png_preflight(bytes)!;
    if (size.width > limits.max_dimension || size.height > limits.max_dimension ||
        (usz)size.width * size.height > limits.max_pixel_bytes / CHANNELS) return CAPACITY~;
    return decode_native_pixels(bytes, backend::Format.PNG, limits, cancel);
}
fn Decoded? decode_jpeg_pixels(char[] bytes, Limits limits, Cancel* cancel) @private
    => decode_native_pixels(bytes, backend::Format.JPEG, limits, cancel);
// Main thread: decode_pixels + publish. Output is byte-identical to publishing
// a decode_pixels result from any thread.
fn Owner? decode(Registry* registry, char[] bytes)
{
    registry_ok(registry)!;
    Decoded value = decode_pixels(bytes)!;
    defer value.dispose();
    return publish(registry, &value);
}
