// W3B step 2: portable path rules and encoded cap of the bounded file read.
// Every rejected path must fail INVALID_PATH before the native reader runs.
module file_read_checks;
import platform::files, image, std::io, libc;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("FILE READ CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
uint native_calls;
usz native_cap;
fn char[]? fake_native(String path, String root, usz cap, image::Cancel* cancel, Allocator allocator)
{
    native_calls++; native_cap = cap;
    return files::NOT_FOUND~;
}
const String[] REJECTED = {
    "", "C:", "C:\\", "a.png", "dir\\a.png", ".\\a.png", "..\\a.png", "C:a.png", "\\a.png", "/a.png",
    "C:\\dir\\..\\a.png", "C:\\dir\\.\\a.png", "C:\\..\\a.png", "C:\\dir\\..", "C:\\dir\\.",
    "\\\\?\\C:\\a.png", "\\\\.\\C:\\a.png", "\\\\.\\pipe\\x", "//?/C:/a.png", "\\\\server\\share\\a.png", "//server/share/a.png",
    "C:\\a.png:stream", "C:\\a.png::$DATA", "C:\\dir:x\\a.png",
    "C:\\CON", "C:\\dir\\con", "C:\\dir\\NUL.png", "C:\\dir\\nul.tar.gz", "C:\\dir\\NUL .png", "C:\\AUX", "C:\\PRN.txt",
    "C:\\COM1", "C:\\com9.png", "C:\\LPT1", "C:\\lpt0.bmp", "C:\\COM0", "C:\\dir\\CONIN$", "C:\\CONOUT$.x",
    "C:\\COM\u00B9", "C:\\LPT\u00B2.png", "C:\\com\u00B3", "C:\\dir\\CON\\a.png",
    "C:\\a.png.", "C:\\a.png ", "C:\\dir.\\a.png", "C:\\dir \\a.png", "C:\\a.png\\", "C:\\dir\\\\a.png", "C:\\dir//a.png",
    "C:\\a*.png", "C:\\a?.png", "C:\\a<b", "C:\\a>b", "C:\\a|b", "C:\\a\"b", "C:\\a\tb", "C:\\a\nb",
    "1:\\a.png", "\\\\?\\UNC\\server\\share\\a.png",
};
const String[] ACCEPTED = {
    "C:\\a.png", "c:/dir/a.png", "Z:\\dir\\sub\\image.final.png", "C:\\dir\\CONSOLE.png", "C:\\dir\\COM10.png",
    "C:\\dir\\LPT.png", "C:\\dir\\nul_x.png", "C:\\dir\\ a.png", "C:\\dir\\..a.png", "C:\\dir\\.hidden",
    "C:\\dir\\caf\u00E9.png", "C:\\dir\\COMx.png",
};
fn void run()
{
    // Cap: zero -> 32 MiB default; non-zero only tightens the 80 MiB ceiling.
    check(files::encoded_cap({}) == 32 * 1024 * 1024, "default encoded cap is 32 MiB");
    check(files::encoded_cap({ .max_encoded = 1024 }) == 1024, "Limits tighten the encoded cap");
    check(files::encoded_cap({ .max_encoded = 64 * 1024 * 1024 }) == 64 * 1024 * 1024, "cap up to the ceiling is honoured");
    check(files::encoded_cap({ .max_encoded = 500 * 1024 * 1024 }) == image::MAX_ENCODED, "cap never exceeds 80 MiB");

    files::Reader fake = { &fake_native };
    foreach (path : REJECTED)
    {
        native_calls = 0;
        if (!@fault_is(fake.read(path), files::INVALID_PATH) || native_calls)
        {
            io::eprintfn("path not rejected before native read: '%s'", path);
            check(false, "path rule rejects");
        }
    }
    char[PATH_LIMIT_PLUS] long_path;
    long_path[0] = 'C'; long_path[1] = ':'; long_path[2] = '\\';
    for (usz i = 3; i < long_path.len; i++) long_path[i] = (i % 64) ? 'a' : '\\';
    check(@fault_is(fake.read((String)long_path[..]), files::INVALID_PATH), "path over 4096 bytes rejected");
    check(@fault_is(fake.read("C:\\a\xFF.png"), files::INVALID_PATH), "invalid UTF-8 rejected");
    foreach (path : ACCEPTED)
    {
        native_calls = 0;
        if (!@fault_is(fake.read(path, limits: { .max_encoded = 4096 }), files::NOT_FOUND) || native_calls != 1 || native_cap != 4096)
        {
            io::eprintfn("valid path not passed to native read with cap: '%s'", path);
            check(false, "path rule accepts");
        }
    }
    // Roots follow the same rules but admit a drive root and one trailing separator.
    native_calls = 0;
    foreach (root : (String[]){ "C:\\", "C:\\images", "C:\\images\\", "d:/data/" })
    {
        check(@fault_is(fake.read("C:\\images\\a.png", root), files::NOT_FOUND), "valid root accepted");
    }
    check(native_calls == 4, "valid roots reach native read");
    native_calls = 0;
    foreach (root : (String[]){ "images", "C:", "C:\\images\\\\", "\\\\server\\share", "C:\\images\\..", "C:\\NUL", "C:\\a:b", "\\\\?\\C:\\" })
    {
        check(@fault_is(fake.read("C:\\images\\a.png", root), files::INVALID_ROOT), "invalid root rejected");
    }
    check(native_calls == 0, "invalid roots never reach native read");
    // No backend (non-Windows targets until a POSIX reader lands).
    files::Reader none;
    check(@fault_is(none.read("C:\\a.png"), files::UNSUPPORTED), "missing backend reports UNSUPPORTED");
    check(@fault_is(none.read("a.png"), files::INVALID_PATH), "rules run before backend dispatch");
    check(files::dos_device("nul") && files::dos_device("Com7.txt") && !files::dos_device("nul_") && !files::dos_device("com"),
        "dos_device names");
}
const usz PATH_LIMIT_PLUS = files::PATH_LIMIT + 1;
