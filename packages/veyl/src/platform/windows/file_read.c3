// Windows backend for platform::files (W3B step 2). Original C3 code.
// One CreateFileW per read; every check after the open runs on that handle and
// the bytes come from the same handle, so no path is re-resolved (no TOCTOU
// between validation and read).
//
// Open choice: GENERIC_READ, FILE_SHARE_READ only (writers can neither hold
// the file open when we open it nor open it while we read), no
// FILE_FLAG_BACKUP_SEMANTICS (directories fail to open; no backup-privilege
// ACL bypass), no FILE_FLAG_OPEN_REPARSE_POINT: that flag only affects the last
// component (intermediate junctions are still followed) and would read reparse
// data instead of the target. Links are followed and the result judged by
// GetFinalPathNameByHandleW on the open handle, which covers every component.
module platform::windows::files @private;
import platform::files @public, image, std::core::mem::alloc;
alias f = module platform::files;

const uint GENERIC_READ = 0x80000000;
const uint READ_ATTRIBUTES = 0x80;
const uint SHARE_READ = 1;
const uint SHARE_WRITE = 2;
const uint OPEN_EXISTING = 3;
const uint FLAG_BACKUP_SEMANTICS = 0x02000000;
const uint FLAG_SEQUENTIAL_SCAN = 0x08000000;
const uint ATTRIBUTE_DIRECTORY = 0x10;
const uint INVALID_ATTRIBUTES = 0xFFFFFFFF;
const uint TYPE_DISK = 1;
const uint FINAL_PATH_LIMIT = 32768;
const usz CHUNK = 1024 * 1024;

// BY_HANDLE_FILE_INFORMATION.
struct FileInfo { uint attributes; uint[6] times; uint serial, size_high, size_low, links, index_high, index_low; }

extern fn void* native_create(ushort* name, uint access, uint share, void* security, uint disposition, uint flags, void* template) @cname("CreateFileW");
extern fn int native_close(void* handle) @cname("CloseHandle");
extern fn int native_size(void* handle, long* size) @cname("GetFileSizeEx");
extern fn int native_read(void* handle, void* buffer, uint count, uint* done, void* overlapped) @cname("ReadFile");
extern fn uint native_type(void* handle) @cname("GetFileType");
extern fn int native_info(void* handle, FileInfo* info) @cname("GetFileInformationByHandle");
extern fn uint native_final(void* handle, ushort* output, uint capacity, uint flags) @cname("GetFinalPathNameByHandleW");
extern fn uint native_error() @cname("GetLastError");
extern fn uint native_attributes(ushort* name) @cname("GetFileAttributesW");
extern fn int native_to16(uint page, uint flags, char* value, int length, ushort* output, int capacity) @cname("MultiByteToWideChar");

// Test hooks (image::cancel_at_poll pattern), thread-local, off by default.
// after_chunk runs after each chunk read; share_write_for_test adds
// FILE_SHARE_WRITE so a test can grow the file mid-read and prove the growth
// check (production share mode makes growth impossible).
alias ChunkHook = fn void(void* context, usz done);
tlocal ChunkHook after_chunk;
tlocal void* after_chunk_context;
tlocal bool share_write_for_test;

// SECURITY_SQOS_PRESENT | SECURITY_IDENTIFICATION: if a junction plus an
// object-manager symlink (e.g. under \RPC Control) redirects the open to a
// named pipe, CreateFileW connects before GetFileType can reject it; these
// flags cap the pipe server at identifying our token (no impersonation).
// Every open in this backend goes through here.
const uint SQOS_PRESENT = 0x00100000;
const uint SQOS_IDENTIFICATION = 0x00010000;
fn void* open_handle(ushort* name, uint access, uint share, uint flags)
    => native_create(name, access, share, null, OPEN_EXISTING, flags | SQOS_PRESENT | SQOS_IDENTIFICATION, null);

fn bool invalid(void* handle) => handle == null || (uptr)handle == ~(uptr)0;

fn void? wide(String value, ushort[] output)
{
    int count = native_to16(65001, 8, value.ptr, (int)value.len, null, 0);
    if (count <= 0) return f::INVALID_PATH~;
    if ((usz)count >= output.len) return f::INVALID_PATH~;
    if (native_to16(65001, 8, value.ptr, (int)value.len, output.ptr, count) != count) return f::NATIVE_FAILED~;
    output[count] = 0;
}

fn fault open_fault(ushort* name)
{
    switch (native_error())
    {
        case 2: case 3: return f::NOT_FOUND;   // FILE_NOT_FOUND, PATH_NOT_FOUND
        case 5:                                 // ACCESS_DENIED (also a directory without backup semantics)
            uint attributes = native_attributes(name);
            if (attributes != INVALID_ATTRIBUTES && attributes & ATTRIBUTE_DIRECTORY) return f::NOT_FILE;
            return f::ACCESS_DENIED;
        case 32: case 33: return f::BUSY;     // SHARING_VIOLATION, LOCK_VIOLATION
        default: return f::NATIVE_FAILED;
    }
}

// Normalized DOS final path ("\\?\C:\dir\name"), caller frees.
fn ushort[]? final_name(void* handle)
{
    uint needed = native_final(handle, null, 0, 0);
    if (!needed || needed > FINAL_PATH_LIMIT) return f::NATIVE_FAILED~;
    ushort[] output = mem::new_array(ushort, needed);
    uint count = native_final(handle, output.ptr, needed, 0);
    if (!count || count >= needed) { mem::free(output); return f::NATIVE_FAILED~; }
    return output[:count];
}
fn bool local_drive(ushort[] name)
{
    if (name.len < 7) return false;
    ushort letter = name[4] | 0x20;
    return name[0] == '\\' && name[1] == '\\' && name[2] == '?' && name[3] == '\\' && letter >= 'a' && letter <= 'z' &&
        name[5] == ':' && name[6] == '\\';
}
// name lies strictly below root: separator boundary, then an exact ordinal
// compare. Both sides are FILE_NAME_NORMALIZED final paths from handles, so
// they carry on-disk casing; root input case was already absorbed by opening
// it. A case-insensitive compare (CompareStringOrdinal) would admit sibling
// "a" under root "A" inside a case-sensitive directory (setCaseSensitiveInfo).
fn bool under(ushort[] name, ushort[] root)
{
    usz count = root.len;
    if (!count || name.len <= count) return false;
    if (root[count - 1] != '\\' && name[count] != '\\') return false;
    foreach (i, unit : root) if (name[i] != unit) return false;
    return true;
}

struct Root { void* handle; ushort[] name; }
fn void Root.close(&self)
{
    if (self.name.ptr) mem::free(self.name.ptr);
    if (!invalid(self.handle)) native_close(self.handle);
    *self = {};
}
// Root resolved by handle (attributes-only access + backup semantics to open a
// directory). The handle does not pin the root's name; containment relies only
// on comparing final paths taken from handles.
fn Root? open_root(String root)
{
    ushort[f::PATH_LIMIT + 1] name;
    if (catch wide(root, &name)) return f::INVALID_ROOT~;
    Root result = { .handle = open_handle(&name[0], READ_ATTRIBUTES, SHARE_READ | SHARE_WRITE, FLAG_BACKUP_SEMANTICS) };
    if (invalid(result.handle)) return f::INVALID_ROOT~;
    FileInfo info;
    if (native_type(result.handle) != TYPE_DISK || !native_info(result.handle, &info) || !(info.attributes & ATTRIBUTE_DIRECTORY))
    {
        result.close(); return f::INVALID_ROOT~;
    }
    ushort[]? name_final = final_name(result.handle);
    if (catch name_final) { result.close(); return f::INVALID_ROOT~; }
    result.name = name_final;
    if (!local_drive(result.name)) { result.close(); return f::INVALID_ROOT~; }
    return result;
}

// Handle checks: disk file (not char device, pipe, directory), final path on a
// local drive and, with a root, strictly below it with one link (a hard link
// reports the in-root name, so a second link could alias an outside file).
fn void? check_handle(void* handle, Root* root)
{
    if (native_type(handle) != TYPE_DISK) return f::NOT_FILE~;
    FileInfo info;
    if (!native_info(handle, &info)) return f::NATIVE_FAILED~;
    if (info.attributes & ATTRIBUTE_DIRECTORY) return f::NOT_FILE~;
    ushort[] name = final_name(handle)!;
    defer mem::free(name.ptr);
    if (!local_drive(name)) return f::OUTSIDE_ROOT~;
    if (root && (!under(name, root.name) || info.links != 1)) return f::OUTSIDE_ROOT~;
}

// Size from the handle before any allocation; bytes read in chunks with a
// cancel poll before each; any growth or shrink during the read fails.
fn char[]? read_handle(void* handle, usz cap, image::Cancel* cancel, Allocator allocator)
{
    long size;
    if (!native_size(handle, &size) || size < 0) return f::NATIVE_FAILED~;
    if ((ulong)size > cap) return f::TOO_LARGE~;
    char[] bytes = alloc::new_array(allocator, char, (sz)size);
    defer catch alloc::free(allocator, bytes.ptr);
    usz done = 0;
    while (done < bytes.len)
    {
        image::poll_cancel(cancel)!;
        usz want = bytes.len - done;
        if (want > CHUNK) want = CHUNK;
        uint got;
        if (!native_read(handle, bytes.ptr + done, (uint)want, &got, null)) return f::NATIVE_FAILED~;
        if (!got) return f::CHANGED~;
        done += got;
        if (after_chunk) after_chunk(after_chunk_context, done);
    }
    image::poll_cancel(cancel)!;
    char probe;
    uint extra;
    if (!native_read(handle, &probe, 1, &extra, null)) return f::NATIVE_FAILED~;
    long final_size;
    if (!native_size(handle, &final_size)) return f::NATIVE_FAILED~;
    if (extra || final_size != size) return final_size < 0 || (ulong)final_size > cap ? f::TOO_LARGE~ : f::CHANGED~;
    return bytes;
}

// Path and root already passed platform::files rules (Reader.read).
fn char[]? read_validated(String path, String root, usz cap, image::Cancel* cancel, Allocator allocator)
{
    image::poll_cancel(cancel)!;
    Root resolved;
    Root* scope = null;
    if (root.len) { resolved = open_root(root)!; scope = &resolved; }
    defer resolved.close();
    ushort[f::PATH_LIMIT + 1] name;
    wide(path, &name)!;
    uint share = SHARE_READ | (share_write_for_test ? SHARE_WRITE : 0);
    void* handle = open_handle(&name[0], GENERIC_READ, share, FLAG_SEQUENTIAL_SCAN);
    if (invalid(handle)) return open_fault(&name[0])~;
    defer native_close(handle);
    check_handle(handle, scope)!;
    return read_handle(handle, cap, cancel, allocator);
}

module platform::files;
import platform::windows::files @public;
fn Reader system() => { &platform::windows::files::read_validated };
