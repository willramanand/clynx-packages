// Native ownership logic with a fake OS table. Never accesses system clipboard.
module native_clipboard_checks;
import platform::clipboard, platform::windows::clipboard @public, std::io, libc;
alias raw = module platform::windows::clipboard;
struct Memory { ushort[8193] words; usz bytes; bool locked, transferred; }
struct Stats { uint opens, closes, locks, unlocks, allocations, frees, transfers; }
enum Failure { NONE, NO_WINDOW, OPEN, ALLOCATE, LOCK, EMPTY, SET, TO16, TO8 }
Failure failure;
Stats stats;
Memory* data;
uint owner;
extern fn uint clipboard_c_fact(uint index);
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("NATIVE CLIPBOARD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void reset()
{
    if (data) mem::free(data);
    data = null; stats = {}; failure = Failure.NONE;
}
fn void* active() => failure == Failure.NO_WINDOW ? null : &owner;
fn int open(void* window) { if (failure == Failure.OPEN) return 0; stats.opens++; return 1; }
fn int close() { stats.closes++; return 1; }
fn int available(uint format) => (int)(bool)data;
fn void* get(uint format) => data;
fn int empty()
{
    if (failure == Failure.EMPTY) return 0;
    if (data) mem::free(data);
    data = null; return 1;
}
fn void* set(uint format, void* handle)
{
    if (failure == Failure.SET) return null;
    data = handle; data.transferred = true; stats.transfers++; return handle;
}
fn void* allocate(uint flags, usz bytes)
{
    if (failure == Failure.ALLOCATE) return null;
    Memory* value = mem::new(Memory);
    value.bytes = bytes; stats.allocations++; return value;
}
fn void* lock(void* handle)
{
    if (failure == Failure.LOCK) return null;
    Memory* value = handle; value.locked = true; stats.locks++; return &value.words[0];
}
fn void* free(void* handle)
{
    Memory* value = handle;
    check(!value.locked && !value.transferred, "Caller cannot free locked/transferred global memory");
    stats.frees++; mem::free(value); return null;
}
fn int unlock(void* handle)
{
    Memory* value = handle;
    check(value.locked, "Unlock must balance a successful lock");
    value.locked = false; stats.unlocks++; return 0; // final unlock succeeds with zero return
}
fn usz size(void* handle) { Memory* value = handle; return value.bytes; }
fn int to16(uint page, uint flags, char* source, int length, ushort* output, int capacity)
{
    if (failure == Failure.TO16 && output) return 0;
    return raw::to_utf16(page, flags, source, length, output, capacity);
}
fn int to8(uint page, uint flags, ushort* source, int length, char* output, int capacity, void* fallback, void* used)
{
    if (failure == Failure.TO8 && output) return 0;
    return raw::to_utf8(page, flags, source, length, output, capacity, fallback, used);
}
fn void run()
{
    uint[8] facts = {raw::UNICODE_TEXT, raw::MOVEABLE, raw::UTF8, raw::UTF8_STRICT, raw::UTF16_STRICT,
        usz::size, uptr::size, uptr::size};
    foreach (index, expected : facts) check(clipboard_c_fact((uint)index) == expected, "Clipboard ABI constants/native widths match SDK");
    raw::NativeApi original = raw::api;
    defer raw::api = original;
    raw::api = {&active, &open, &close, &empty, &available, &get, &set, &allocate, &lock, &free, &unlock, &size, &to16, &to8};
    defer reset();
    reset();
    clipboard::Service service = clipboard::system();
    service.write("A😀")!!;
    check(stats.allocations == 1 && !stats.frees && stats.transfers == 1 && stats.opens == stats.closes && stats.locks == stats.unlocks,
        "Success transfers memory once and balances native scopes");
    char[16] output;
    sz length = service.read(output[..])!!;
    check((String)output[:length] == "A😀" && stats.frees == 0 && stats.opens == stats.closes && stats.locks == stats.unlocks,
        "Read copies strict Unicode without freeing borrowed clipboard memory");
    Failure[7] failures = {Failure.NO_WINDOW, Failure.OPEN, Failure.ALLOCATE, Failure.LOCK, Failure.EMPTY, Failure.SET, Failure.TO16};
    foreach (stage : failures)
    {
        reset(); failure = stage;
        bool rejected = false;
        if (catch service.write("rollback 😀")) rejected = true;
        check(rejected && !stats.transfers && stats.allocations == stats.frees && stats.opens == stats.closes && stats.locks == stats.unlocks,
            "Every pre-transfer failure balances clipboard/memory scopes");
    }
    reset(); service.write("ab")!!;
    char[1] tiny = {'!'};
    check(@fault_is(service.read(tiny[..]), clipboard::CAPACITY) && tiny[0] == '!', "Read capacity rejection preserves caller output");
    failure = Failure.TO8;
    foreach (&c : output) *c = '!';
    check(@fault_is(service.read(output[..]), clipboard::PLATFORM_FAILED) && output[0] == '!', "Failed conversion cannot publish partial output");
    failure = Failure.NONE; data.words[0] = 0xd800; data.words[1] = 0; data.bytes = 4;
    check(@fault_is(service.read(output[..]), clipboard::INVALID_TEXT), "Unpaired UTF16 from clipboard rejects");
    data.words[0] = 'A'; data.bytes = 2;
    check(@fault_is(service.read(output[..]), clipboard::INVALID_TEXT), "Unterminated clipboard data rejects within native allocation bounds");
    check(stats.opens == stats.closes && stats.locks == stats.unlocks, "Malformed read exits retain balanced native scopes");
    io::printn("Clipboard native adapter checks passed with fake OS only: transfer, borrowed read, every write failure, strict conversion, lock/close balance");
}
