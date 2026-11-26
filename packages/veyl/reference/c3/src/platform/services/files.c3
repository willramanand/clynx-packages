// Bounded image-file read seam (W3B step 2). Original C3 code; pinned GPUI
// reads ImageSource paths with std::fs::read and has no equivalent bounds.
// Path rules are pure and portable; the platform supplies system() with a
// native ReadFn that opens the file once, validates the open handle (disk
// file, final path under the resolved root) and reads only through it.
// Targets without a backend return Reader{} whose read fails UNSUPPORTED.
module platform::files;
import image, text::unicode;

excuse { UNSUPPORTED, INVALID_PATH, INVALID_ROOT, NOT_FOUND, ACCESS_DENIED, BUSY, NOT_FILE, OUTSIDE_ROOT,
         TOO_LARGE, CHANGED, NATIVE_FAILED }

// UTF-8 bytes; longer inputs are rejected before any native call.
const usz PATH_LIMIT = 4096;
// Per-item encoded cap when Limits.max_encoded is zero. Non-zero values only
// tighten the hard ceiling image::MAX_ENCODED (80 MiB).
const usz DEFAULT_ENCODED = 32 * 1024 * 1024;

// Native read of an already validated absolute path. root is empty or a
// validated directory. Returns caller-owned bytes from allocator; on failure
// nothing stays allocated. Must poll image::poll_cancel between chunks.
alias ReadFn = fn char[]?(String path, String root, usz cap, image::Cancel* cancel, Allocator allocator);
struct Reader { ReadFn native; }

fn usz encoded_cap(image::Limits limits)
{
    if (!limits.max_encoded) return DEFAULT_ENCODED;
    return limits.max_encoded > (usz)image::MAX_ENCODED ? (usz)image::MAX_ENCODED : limits.max_encoded;
}

// Reads path for the image loader. root, when non-empty, is a directory the
// final (link-resolved) file path must lie under; empty root admits any local
// disk file (design D9: allowlist optional). Caller frees the result with
// allocator. Faults: this module's excuses, image::CANCELLED.
fn char[]? Reader.read(self, String path, String root = "", image::Limits limits = {}, image::Cancel* cancel = null,
    Allocator allocator = mem)
{
    check_path(path)!;
    if (root.len) check_root(root)!;
    if (!self.native) return UNSUPPORTED~;
    return self.native(path, root, encoded_cap(limits), cancel, allocator);
}

fn bool separator(char byte) @private => byte == '\\' || byte == '/';
fn char lower(char byte) @private => byte >= 'A' && byte <= 'Z' ? byte + 32 : byte;
fn bool same_ascii(String value, String expected) @private
{
    if (value.len != expected.len) return false;
    foreach (i, byte : value) if (lower(byte) != expected[i]) return false;
    return true;
}
// Device-name digits: ASCII 0-9 plus superscript one/two/three (U+00B9,
// U+00B2, U+00B3), which Win32 also maps to COM/LPT devices.
fn bool device_digit(String tail) @private
{
    if (tail.len == 1) return tail[0] >= '0' && tail[0] <= '9';
    return tail.len == 2 && tail[0] == 0xC2 && (tail[1] == 0xB9 || tail[1] == 0xB2 || tail[1] == 0xB3);
}
// Win32 reserves CON, PRN, AUX, NUL, COM0-9, LPT0-9 (and superscripts),
// CONIN$, CONOUT$ in every directory, with any extension and trailing spaces
// before the extension ("NUL .png" opens NUL).
fn bool dos_device(String segment)
{
    usz end = segment.len;
    foreach (usz i, byte : segment) { if (byte == '.') { end = i; break; } }
    while (end && segment[end - 1] == ' ') end--;
    String base = segment[:end];
    if (same_ascii(base, "con") || same_ascii(base, "prn") || same_ascii(base, "aux") || same_ascii(base, "nul")) return true;
    if (same_ascii(base, "conin$") || same_ascii(base, "conout$")) return true;
    if (base.len >= 4 && (same_ascii(base[:3], "com") || same_ascii(base[:3], "lpt"))) return device_digit(base[3..]);
    return false;
}
fn void? check_segment(String segment) @private
{
    // Empty (doubled or trailing separator), "." and ".." would be collapsed by
    // Win32 normalization; trailing dot/space is stripped, aliasing names.
    if (!segment.len) return INVALID_PATH~;
    if (segment == "." || segment == "..") return INVALID_PATH~;
    char last = segment[^1];
    if (last == '.' || last == ' ') return INVALID_PATH~;
    if (dos_device(segment)) return INVALID_PATH~;
}
// Drive-absolute only: "X:\" then segments. Rejects relative, drive-relative
// ("C:x"), rooted ("\x"), UNC, \\?\ and \\.\ (none start with a drive letter),
// ':' after the drive (ADS), wildcard/reserved characters, control bytes,
// invalid UTF-8 and segments rejected by check_segment. allow_trailing admits
// one final separator (directory roots such as "C:\").
fn void? check_drive_path(String path, bool allow_trailing) @private
{
    if (path.len < 3 || path.len > PATH_LIMIT || !unicode::valid_utf8(path)) return INVALID_PATH~;
    char drive = lower(path[0]);
    if (drive < 'a' || drive > 'z' || path[1] != ':' || !separator(path[2])) return INVALID_PATH~;
    for (usz i = 2; i < path.len; i++)
    {
        char byte = path[i];
        if (byte < 0x20 || byte == ':' || byte == '*' || byte == '?' || byte == '"' || byte == '<' || byte == '>' || byte == '|')
        {
            return INVALID_PATH~;
        }
    }
    usz end = path.len;
    if (allow_trailing && end > 3 && separator(path[end - 1])) end--;
    if (end == 3) { if (allow_trailing) return; return INVALID_PATH~; }
    usz start = 3;
    for (usz i = 3; i <= end; i++)
    {
        if (i < end && !separator(path[i])) continue;
        check_segment(path[start:i - start])!;
        start = i + 1;
    }
}
fn void? check_path(String path) => check_drive_path(path, false);
fn void? check_root(String root)
{
    if (catch check_drive_path(root, true)) return INVALID_ROOT~;
}
