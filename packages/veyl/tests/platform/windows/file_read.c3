// W3B step 2: native bounded file read against real files in a temp tree the
// check creates and removes: in-root accept, directories, devices, missing
// files, caps, growth during read, junction/hard-link escapes, cancel.
module file_read_native_checks;
import platform::files, platform::windows::files @public, image, std::io, std::core::mem::allocator, std::core::mem::alloc, libc;
alias wf = module platform::windows::files;

extern fn void* w_create(ushort* name, uint access, uint share, void* security, uint disposition, uint flags, void* template) @cname("CreateFileW");
extern fn int w_write(void* handle, void* buffer, uint count, uint* done, void* overlapped) @cname("WriteFile");
extern fn int w_close(void* handle) @cname("CloseHandle");
extern fn int w_mkdir(ushort* name, void* security) @cname("CreateDirectoryW");
extern fn int w_rmdir(ushort* name) @cname("RemoveDirectoryW");
extern fn int w_delete(ushort* name) @cname("DeleteFileW");
extern fn int w_hardlink(ushort* name, ushort* existing, void* security) @cname("CreateHardLinkW");
extern fn uint w_attributes(ushort* name) @cname("GetFileAttributesW");
extern fn uint w_pid() @cname("GetCurrentProcessId");
extern fn ulong w_ticks() @cname("GetTickCount64");
extern fn uint w_error() @cname("GetLastError");
extern fn int w_to16(uint page, uint flags, char* value, int length, ushort* output, int capacity) @cname("MultiByteToWideChar");

const usz MIB = 1024 * 1024;
String base;
String[16] cleanup_files;
String[16] cleanup_links;
String[16] cleanup_dirs;
usz file_count, link_count, dir_count;

fn void cleanup()
{
    if (!base.len) return;
    // Links first: RemoveDirectoryW on a junction removes the link, never the target.
    for (usz i = link_count; i > 0; i--) w_rmdir(wide(cleanup_links[i - 1]));
    for (usz i = file_count; i > 0; i--) w_delete(wide(cleanup_files[i - 1]));
    for (usz i = dir_count; i > 0; i--) w_rmdir(wide(cleanup_dirs[i - 1]));
    bool gone = w_attributes(wide(base)) == 0xFFFFFFFF;
    base = "";
    if (!gone) io::eprintn("FILE READ NATIVE: temp tree not fully removed");
}
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("FILE READ NATIVE CHECK FAILED: %s", message); cleanup(); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn ushort* wide(String value)
{
    ushort[] output = mem::temp_array(ushort, (sz)value.len + 1);
    int count = w_to16(65001, 0, value.ptr, (int)value.len, output.ptr, (int)value.len);
    output[count] = 0;
    return output.ptr;
}
fn String join(String a, String b) => string::format(mem, "%s\\%s", a, b);
fn String mkdir(String path)
{
    check(w_mkdir(wide(path), null) != 0, "create test directory");
    cleanup_dirs[dir_count++] = path;
    return path;
}
fn String write_file(String path, usz size, char fill = 'x')
{
    void* handle = w_create(wide(path), 0x40000000, 0, null, 2, 0x80, null);
    check(handle != (void*)~(uptr)0, "create test file");
    cleanup_files[file_count++] = path;
    char[] block = mem::new_array(char, 64 * 1024);
    defer mem::free(block);
    foreach (i, &byte : block) *byte = (char)(fill + i % 7);
    usz left = size;
    while (left)
    {
        uint chunk = (uint)(left < block.len ? left : block.len);
        uint done;
        check(w_write(handle, block.ptr, chunk, &done, null) && done == chunk, "write test file");
        left -= chunk;
    }
    w_close(handle);
    return path;
}
fn void junction(String link, String target)
{
    String command = string::tformat("cmd /c mklink /J \"%s\" \"%s\" >NUL", link, target);
    check(libc::system(command.zstr_tcopy()) == 0, "mklink /J (no admin needed for junctions)");
    cleanup_links[link_count++] = link;
}

// Growth hook: appends through a second handle after the first chunk.
struct Grow { String path; usz extra; bool tried, opened; uint error; }
fn void grow(void* context, usz done)
{
    Grow* state = context;
    if (state.tried) return;
    state.tried = true;
    void* handle = w_create(wide(state.path), 4, 3, null, 3, 0x80, null); // FILE_APPEND_DATA, share read|write
    if (handle == (void*)~(uptr)0) { state.error = w_error(); return; }
    state.opened = true;
    char[] block = mem::new_array(char, (sz)state.extra);
    defer mem::free(block);
    uint written;
    w_write(handle, block.ptr, (uint)block.len, &written, null);
    w_close(handle);
}
uint chunks_seen;
fn void cancel_after_first(void* context, usz done)
{
    chunks_seen++;
    ((image::Cancel*)context).request();
}

fn bool same_bytes(char[] bytes, usz size, char fill = 'x')
{
    if (bytes.len != size) return false;
    foreach (i, byte : bytes) if (byte != (char)(fill + (i % (64 * 1024)) % 7)) return false;
    return true;
}

fn void run()
{
    String temp = libc::getenv("TEMP").str_view();
    check(temp.len > 0, "TEMP set");
    base = mkdir(string::format(mem, "%s\\gpui_file_read_%d_%d", temp, w_pid(), w_ticks()));
    String root = mkdir(join(base, "root"));
    String outside = mkdir(join(base, "outside"));
    String sibling = mkdir(join(base, "rootx"));
    String sub = mkdir(join(root, "sub"));
    String small = write_file(join(root, "a.png"), 4096);
    String nested = write_file(join(sub, "b.bin"), 100, 'b');
    String empty = write_file(join(root, "empty.bin"), 0);
    String secret = write_file(join(outside, "secret.bin"), 64, 's');
    String beside = write_file(join(sibling, "f.bin"), 64);
    String big = write_file(join(root, "big.bin"), files::DEFAULT_ENCODED + 1);
    String chunks = write_file(join(root, "chunks.bin"), 2 * MIB + MIB / 2);
    files::Reader reader = files::system();

    // accepts_in_root_file: exact bytes, root with and without trailing separator, any case.
    {
        char[] bytes = reader.read(small, root)!!;
        check(same_bytes(bytes, 4096), "in-root file read exactly");
        mem::free(bytes);
        bytes = reader.read(nested, string::tformat("%s\\", root))!!;
        check(same_bytes(bytes, 100, 'b'), "nested in-root file, root with trailing separator");
        mem::free(bytes);
        String upper = string::tformat("%s", root);
        foreach (&byte : (char[])upper) if (*byte >= 'a' && *byte <= 'z') *byte -= 32;
        bytes = reader.read(small, upper)!!;
        check(bytes.len == 4096, "root compare is case-insensitive");
        mem::free(bytes);
        bytes = reader.read(small)!!;
        check(bytes.len == 4096, "rootless local read accepted (D9 allowlist optional)");
        mem::free(bytes);
        bytes = reader.read(empty, root)!!;
        check(bytes.len == 0, "empty file reads as empty bytes");
        mem::free(bytes);
        bytes = reader.read(chunks, root)!!;
        check(same_bytes(bytes, 2 * MIB + MIB / 2), "multi-chunk file read exactly");
        mem::free(bytes);
    }
    // Path rules hold on the real backend.
    check(@fault_is(reader.read(string::tformat("%s\\..\\outside\\secret.bin", root), root), files::INVALID_PATH), "dotdot rejected");
    check(@fault_is(reader.read(string::tformat("%s\\NUL", root), root), files::INVALID_PATH), "device name rejected");
    check(@fault_is(reader.read(string::tformat("%s:stream", small), root), files::INVALID_PATH), "ADS rejected");
    check(@fault_is(reader.read(string::tformat("%s.", small), root), files::INVALID_PATH), "trailing dot rejected");
    check(@fault_is(reader.read(string::tformat("\\\\?\\%s", small)), files::INVALID_PATH), "verbatim prefix rejected");
    check(@fault_is(reader.read("a.png"), files::INVALID_PATH), "relative rejected");
    // rejects_directory / missing / bad roots.
    check(@fault_is(reader.read(sub, root), files::NOT_FILE), "directory rejected");
    check(@fault_is(reader.read(join(root, "missing.png"), root), files::NOT_FOUND), "missing file");
    check(@fault_is(reader.read(small, small), files::INVALID_ROOT), "file as root rejected");
    check(@fault_is(reader.read(small, join(base, "noroot")), files::INVALID_ROOT), "missing root rejected");
    // rejects_non_disk_file: the handle check alone (rules bypassed) refuses a device.
    check(@fault_is(wf::read_validated(join(root, "NUL"), root, MIB, null, mem), files::NOT_FILE), "GetFileType rejects NUL device");
    check(@fault_is(wf::read_validated(join(root, "NUL"), "", MIB, null, mem), files::NOT_FILE), "device rejected without root");
    // over-cap: size from the handle, before any allocation.
    {
        TrackingAllocator tracker; tracker.init(mem);
        defer tracker.free();
        check(@fault_is(reader.read(big, root, allocator: &tracker), files::TOO_LARGE), "file over 32 MiB default rejected");
        check(@fault_is(reader.read(small, root, { .max_encoded = 4095 }, allocator: &tracker), files::TOO_LARGE), "Limits tighten cap");
        check(tracker.total_allocation_count() == 0, "over-cap rejected before allocating");
        char[] bytes = reader.read(small, root, { .max_encoded = 4096 }, allocator: &tracker)!!;
        check(bytes.len == 4096, "file exactly at cap accepted");
        alloc::free(&tracker, bytes.ptr);
        check(!tracker.has_leaks(), "no leak");
    }
    // grows_during_read: production share mode blocks the writer outright.
    {
        Grow state = { .path = chunks, .extra = MIB };
        wf::after_chunk = &grow; wf::after_chunk_context = &state;
        char[] bytes = reader.read(chunks, root)!!;
        mem::free(bytes);
        check(state.tried && !state.opened && state.error == 32, "FILE_SHARE_READ blocks writers during read");
        // Hook loosens share mode so growth happens: past cap -> TOO_LARGE, within -> CHANGED.
        TrackingAllocator tracker; tracker.init(mem);
        defer tracker.free();
        wf::share_write_for_test = true;
        state = { .path = chunks, .extra = MIB };
        check(@fault_is(reader.read(chunks, root, { .max_encoded = 3 * MIB }, allocator: &tracker), files::TOO_LARGE) && state.opened,
            "file growing past cap during read fails");
        state = { .path = chunks, .extra = 1024 };
        check(@fault_is(reader.read(chunks, root, allocator: &tracker), files::CHANGED) && state.opened, "file growing within cap fails");
        check(!tracker.has_leaks(), "growth failure frees partial buffer");
        wf::share_write_for_test = false;
        wf::after_chunk = null; wf::after_chunk_context = null;
    }
    // junction_escape: final path of the open handle, not the input string.
    {
        String escape = join(root, "esc");
        junction(escape, outside);
        String inner = join(root, "in");
        junction(inner, sub);
        String linked_root = join(base, "rootlink");
        junction(linked_root, root);
        check(@fault_is(reader.read(join(escape, "secret.bin"), root), files::OUTSIDE_ROOT), "junction escaping root rejected");
        char[] bytes = reader.read(join(escape, "secret.bin"))!!;
        check(bytes.len == 64, "same junction admitted without root (root is the boundary)");
        mem::free(bytes);
        bytes = reader.read(join(inner, "b.bin"), root)!!;
        check(bytes.len == 100, "junction staying inside root accepted");
        mem::free(bytes);
        bytes = reader.read(join(linked_root, "a.png"), linked_root)!!;
        check(bytes.len == 4096, "root itself resolved by handle");
        mem::free(bytes);
        check(@fault_is(reader.read(beside, root), files::OUTSIDE_ROOT), "sibling sharing root prefix rejected");
        String hard = join(root, "hard.bin");
        check(w_hardlink(wide(hard), wide(secret), null) != 0, "create hard link");
        cleanup_files[file_count++] = hard;
        check(@fault_is(reader.read(hard, root), files::OUTSIDE_ROOT), "multi-link file rejected under root");
    }
    // case_sensitive_sibling: in a case-sensitive directory "a" is not "A";
    // containment must compare final paths exactly. Needs the per-directory
    // case flag (no admin on this host); unavailable -> explicit SKIP.
    {
        String cs = mkdir(join(base, "cs"));
        String command = string::tformat("fsutil file setCaseSensitiveInfo \"%s\" enable >NUL 2>&1", cs);
        if (libc::system(command.zstr_tcopy()) != 0)
        {
            io::eprintn("SKIP file_read case-sensitive sibling check: fsutil setCaseSensitiveInfo unavailable");
        }
        else
        {
            String upper = mkdir(join(cs, "A"));
            String lower = mkdir(join(cs, "a"));
            String inside = write_file(join(upper, "in.bin"), 8);
            String other = write_file(join(lower, "x.bin"), 8);
            check(@fault_is(reader.read(other, upper), files::OUTSIDE_ROOT), "case-sensitive sibling dir is outside root");
            char[] bytes = reader.read(inside, upper)!!;
            check(bytes.len == 8, "file in case-sensitive root accepted");
            mem::free(bytes);
        }
    }
    // cancel: polled before the first chunk and between chunks; buffer freed.
    {
        TrackingAllocator tracker; tracker.init(mem);
        defer tracker.free();
        image::Cancel cancel;
        cancel.request();
        check(@fault_is(reader.read(chunks, root, cancel: &cancel, allocator: &tracker), image::CANCELLED), "pre-cancelled read");
        check(tracker.total_allocation_count() == 0, "pre-cancelled read allocates nothing");
        image::Cancel later;
        wf::after_chunk = &cancel_after_first; wf::after_chunk_context = &later;
        check(@fault_is(reader.read(chunks, root, cancel: &later, allocator: &tracker), image::CANCELLED), "cancel between chunks");
        wf::after_chunk = null; wf::after_chunk_context = null;
        check(chunks_seen == 1 && !tracker.has_leaks(), "cancel stops before the next chunk and frees buffer");
    }
    (void)big; (void)empty;
    cleanup();
}
