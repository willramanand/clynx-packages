module platform::windows::clipboard @private;
const UNICODE_TEXT = 13;
const MOVEABLE = 2;
const UTF8 = 65001;
const UTF8_STRICT = 8;
const UTF16_STRICT = 128;
extern fn void* active_window() @cname("GetActiveWindow");
extern fn int open(void* owner) @cname("OpenClipboard");
extern fn int close() @cname("CloseClipboard");
extern fn int available(uint format) @cname("IsClipboardFormatAvailable");
extern fn void* get(uint format) @cname("GetClipboardData");
extern fn int empty() @cname("EmptyClipboard");
extern fn void* set(uint format, void* data) @cname("SetClipboardData");
extern fn void* allocate(uint flags, usz bytes) @cname("GlobalAlloc");
extern fn void* lock(void* memory) @cname("GlobalLock");
extern fn int unlock(void* memory) @cname("GlobalUnlock");
extern fn void* free(void* memory) @cname("GlobalFree");
extern fn usz size(void* memory) @cname("GlobalSize");
extern fn int to_utf16(uint page, uint flags, char* source, int length, ushort* output, int capacity) @cname("MultiByteToWideChar");
extern fn int to_utf8(uint page, uint flags, ushort* source, int length, char* output, int capacity, void* default_char, void* used_default) @cname("WideCharToMultiByte");
alias ActiveFn = fn void*();
alias OpenFn = fn int(void*);
alias CloseFn = fn int();
alias AvailableFn = fn int(uint);
alias GetFn = fn void*(uint);
alias SetFn = fn void*(uint, void*);
alias AllocateFn = fn void*(uint, usz);
alias MemoryFn = fn void*(void*);
alias UnlockFn = fn int(void*);
alias SizeFn = fn usz(void*);
alias To16Fn = fn int(uint, uint, char*, int, ushort*, int);
alias To8Fn = fn int(uint, uint, ushort*, int, char*, int, void*, void*);
// Private seam for deterministic ownership fault injection. Application callers
// receive only platform::clipboard::Service, never native handles or this table.
struct NativeApi
{
    ActiveFn active_window;
    OpenFn open;
    CloseFn close, empty;
    AvailableFn available;
    GetFn get;
    SetFn set;
    AllocateFn allocate;
    MemoryFn lock, free;
    UnlockFn unlock;
    SizeFn size;
    To16Fn to_utf16;
    To8Fn to_utf8;
}
NativeApi api = {&active_window, &open, &close, &empty, &available, &get, &set,
    &allocate, &lock, &free, &unlock, &size, &to_utf16, &to_utf8};
