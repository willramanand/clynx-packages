module platform::clipboard;
import platform, platform::windows::clipboard @public, text::unicode;
alias win = module platform::windows::clipboard;
fn sz? read_native(char[] output) @private
{
    void* owner = win::api.active_window();
    if (!owner || !win::api.open(owner)) return UNAVAILABLE~;
    defer (void)win::api.close();
    if (!win::api.available(win::UNICODE_TEXT)) return UNAVAILABLE~;
    void* memory = win::api.get(win::UNICODE_TEXT);
    if (!memory) return PLATFORM_FAILED~;
    usz bytes = win::api.size(memory);
    if (bytes < 2 || bytes > 1024 * 1024) return CAPACITY~;
    ushort* wide = win::api.lock(memory);
    if (!wide) return PLATFORM_FAILED~;
    defer (void)win::api.unlock(memory);
    uint capacity = (uint)(bytes / 2);
    uint scan = capacity > LIMIT + 1 ? LIMIT + 1 : capacity;
    uint length = 0;
    while (length < scan && wide[length]) length++;
    if (length == scan) return capacity > LIMIT ? CAPACITY~ : INVALID_TEXT~;
    if (!length) return 0;
    int needed = win::api.to_utf8(win::UTF8, win::UTF16_STRICT, wide, (int)length, null, 0, null, null);
    if (needed <= 0) return INVALID_TEXT~;
    if (needed > LIMIT || (sz)needed > output.len) return CAPACITY~;
    char[LIMIT] copied;
    int written = win::api.to_utf8(win::UTF8, win::UTF16_STRICT, wide, (int)length, &copied[0], needed, null, null);
    if (written != needed) return PLATFORM_FAILED~;
    for (int i = 0; i < written; i++) output[i] = copied[i];
    return (sz)written;
}
fn void? write_native(String value) @private
{
    if (value.len > LIMIT) return CAPACITY~;
    if (!unicode::valid_utf8(value)) return INVALID_TEXT~;
    foreach (c : value) if (!c) return INVALID_TEXT~;
    int length = value.len ? win::api.to_utf16(win::UTF8, win::UTF8_STRICT, value.ptr, (int)value.len, null, 0) : 0;
    if (value.len && length <= 0) return INVALID_TEXT~;
    void* memory = win::api.allocate(win::MOVEABLE, ((usz)length + 1) * 2);
    if (!memory) return PLATFORM_FAILED~;
    bool transferred = false;
    defer { if (!transferred) (void)win::api.free(memory); }
    ushort* wide = win::api.lock(memory);
    if (!wide) return PLATFORM_FAILED~;
    bool locked = true;
    defer { if (locked) (void)win::api.unlock(memory); }
    if (length && win::api.to_utf16(win::UTF8, win::UTF8_STRICT, value.ptr, (int)value.len, wide, length) != length) return PLATFORM_FAILED~;
    wide[length] = 0;
    (void)win::api.unlock(memory); locked = false;
    void* owner = win::api.active_window();
    if (!owner || !win::api.open(owner)) return UNAVAILABLE~;
    defer (void)win::api.close();
    if (!win::api.empty() || !win::api.set(win::UNICODE_TEXT, memory)) return PLATFORM_FAILED~;
    transferred = true; // Windows owns the movable allocation after SetClipboardData.
}
fn Service system() => {&read_native, &write_native, platform::thread_id()};
