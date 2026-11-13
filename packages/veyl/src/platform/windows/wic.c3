// Private Windows Imaging Component ABI. Method slots/GUID values are generated
// from the pinned SDK; all objects and borrowed stream bytes stay in this scope.
module platform::windows::wic @private;
import platform::windows::wic::slots @public, image, image::backend @public;
alias s = module platform::windows::wic::slots;
struct Object { void** table; }
alias Release = fn uint(Object*);
alias Create = fn int(Object*, Object**);
alias StreamMemory = fn int(Object*, char*, uint);
alias Decoder = fn int(Object*, Object*, Guid*, uint, Object**);
alias Count = fn int(Object*, uint*);
alias GetFrame = fn int(Object*, uint, Object**);
alias GetSize = fn int(Object*, uint*, uint*);
alias GetContexts = fn int(Object*, uint, Object**, uint*);
alias Convert = fn int(Object*, Object*, Guid*, uint, Object*, double, uint);
alias Copy = fn int(Object*, void*, uint, uint, char*);
extern fn int initialize_com(void* reserved, uint flags) @cname("CoInitializeEx");
extern fn void uninitialize_com() @cname("CoUninitialize");
extern fn int create_instance(Guid* class_id, Object* outer, uint context, Guid* iid, Object** result) @cname("CoCreateInstance");
uint live_objects, live_com_scopes, fail_at;
fn bool acquired(int status, Object* value)
{
    if (value) live_objects++;
    return status >= 0 && value;
}
fn void release(Object** value)
{
    if (!*value) return;
    (void)((Release)(*value).table[2])(*value);
    *value = null; live_objects--;
}
fn void? profile(Object* factory, Object* frame)
{
    uint count;
    if (((GetContexts)frame.table[s::IWICBITMAPFRAMEDECODE_GETCOLORCONTEXTS])(frame, 0, null, &count) < 0) return image::DECODE_FAILED~;
    if (!count) return;
    if (count != 1) return image::UNSUPPORTED_FORMAT~;
    Object* context;
    defer release(&context);
    int status = ((Create)factory.table[s::IWICIMAGINGFACTORY_CREATECOLORCONTEXT])(factory, &context);
    if (!acquired(status, context)) return image::DECODE_FAILED~;
    uint actual;
    if (((GetContexts)frame.table[s::IWICBITMAPFRAMEDECODE_GETCOLORCONTEXTS])(frame, 1, &context, &actual) < 0 || actual != 1) return image::DECODE_FAILED~;
    uint type, space;
    if (((Count)context.table[s::IWICCOLORCONTEXT_GETTYPE])(context, &type) < 0) return image::DECODE_FAILED~;
    if (type != 2) return image::UNSUPPORTED_FORMAT~;
    if (((Count)context.table[s::IWICCOLORCONTEXT_GETEXIFCOLORSPACE])(context, &space) < 0) return image::DECODE_FAILED~;
    if (space != 1) return image::UNSUPPORTED_FORMAT~;
}
fn backend::Decoded? decode(char[] bytes, backend::Format format)
{
    if (format != backend::Format.PNG && format != backend::Format.JPEG) return image::UNSUPPORTED_FORMAT~;
    if (!bytes.len || bytes.len > image::MAX_ENCODED) return image::INVALID_IMAGE~;
    if (fail_at == 1) return image::DECODE_FAILED~;
    int status = initialize_com(null, 2);
    bool initialized = status >= 0;
    if (!initialized && status != -2147417850) return image::DECODE_FAILED~;
    if (initialized) live_com_scopes++;
    defer { if (initialized) { uninitialize_com(); live_com_scopes--; } }
    if (fail_at == 2) return image::DECODE_FAILED~;
    Object* factory;
    Object* stream;
    Object* decoder;
    Object* frame;
    Object* converter;
    defer { release(&converter); release(&frame); release(&decoder); release(&stream); release(&factory); }
    status = create_instance(&s::factory_class, null, 1, &s::factory_iid, &factory);
    if (!acquired(status, factory) || fail_at == 3) return image::DECODE_FAILED~;
    status = ((Create)factory.table[s::IWICIMAGINGFACTORY_CREATESTREAM])(factory, &stream);
    if (!acquired(status, stream) || fail_at == 4) return image::DECODE_FAILED~;
    if (((StreamMemory)stream.table[s::IWICSTREAM_INITIALIZEFROMMEMORY])(stream, bytes.ptr, (uint)bytes.len) < 0 || fail_at == 5) return image::DECODE_FAILED~;
    status = ((Decoder)factory.table[s::IWICIMAGINGFACTORY_CREATEDECODERFROMSTREAM])(factory, stream, &s::vendor_microsoft, 0, &decoder);
    if (!acquired(status, decoder) || fail_at == 6) return image::DECODE_FAILED~;
    uint count;
    if (((Count)decoder.table[s::IWICBITMAPDECODER_GETFRAMECOUNT])(decoder, &count) < 0) return image::DECODE_FAILED~;
    if (count != 1) return image::UNSUPPORTED_FORMAT~;
    status = ((GetFrame)decoder.table[s::IWICBITMAPDECODER_GETFRAME])(decoder, 0, &frame);
    if (!acquired(status, frame) || fail_at == 7) return image::DECODE_FAILED~;
    uint width, height;
    if (((GetSize)frame.table[s::IWICBITMAPSOURCE_GETSIZE])(frame, &width, &height) < 0) return image::DECODE_FAILED~;
    if (!width || !height || width > image::MAX_DIMENSION || height > image::MAX_DIMENSION) return image::INVALID_IMAGE~;
    profile(factory, frame)!;
    if (fail_at == 8) return image::DECODE_FAILED~;
    status = ((Create)factory.table[s::IWICIMAGINGFACTORY_CREATEFORMATCONVERTER])(factory, &converter);
    if (!acquired(status, converter) || fail_at == 9) return image::DECODE_FAILED~;
    if (((Convert)converter.table[s::IWICFORMATCONVERTER_INITIALIZE])(converter, frame, &s::pixel_rgba, 0, null, 0, 0) < 0 || fail_at == 10) return image::DECODE_FAILED~;
    uint length = width * height * image::CHANNELS;
    char[] pixels = mem::new_array(char, length);
    bool published;
    defer { if (!published) mem::free(pixels); }
    if (((Copy)converter.table[s::IWICBITMAPSOURCE_COPYPIXELS])(converter, null, width * image::CHANNELS, length, pixels.ptr) < 0 || fail_at == 11) return image::DECODE_FAILED~;
    published = true;
    return {width, height, pixels};
}

module image::backend;
import platform::windows::wic @public;
fn Decoded? decode(char[] bytes, Format format) => wic::decode(bytes, format);
