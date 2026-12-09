module native_image_checks;
import image, image_fixtures, ownership, platform, platform::windows::wic @public, platform::windows::wic::slots @public, std::io, libc;
alias w = module platform::windows::wic;
alias slots = module platform::windows::wic::slots;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("NATIVE IMAGE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void? fixture(image::Registry* registry, image_fixtures::Case test)
{
    image::Owner owner = image::decode(registry, test.encoded)!;
    defer owner.release()!!;
    image::Size size = owner.size()!;
    check(size.width == test.width && size.height == test.height, "Native dimensions match original fixture");
    char[] actual = mem::new_array(char, test.pixels.len);
    defer mem::free(actual);
    (void)owner.copy_rgba(actual)!;
    foreach (i, byte : test.pixels)
    {
        if (actual[i] == byte) continue;
        io::eprintfn("Native image %s byte %d: expected %d, got %d", test.name, i, byte, actual[i]);
        check(false, "Decoded RGBA matches independently generated source pixels");
    }
}
fn void run()
{
    check(slots::verify(), "66 independent WIC SDK layout/slot/GUID/enum facts match C3");
    check(platform::capabilities().native_image_decode, "Windows reports its implemented codec adapter");
    image::Registry registry; registry.init()!!;
    foreach (test : image_fixtures::CASES)
    {
        if (catch err = fixture(&registry, test))
        {
            io::eprintfn("Native image fixture %s failed: %s", test.name, err);
            libc::exit(1);
        }
        check(!w::live_objects && !w::live_com_scopes, "Native codec releases all COM objects and owned initialization scopes");
    }
    image_fixtures::Case sample = image_fixtures::CASES[0];
    for (uint point = 1; point <= 11; point++)
    {
        w::fail_at = point;
        check(@fault_is(image::decode(&registry, sample.encoded), image::DECODE_FAILED), "Injected codec failure returns without admitting an image");
        check(!w::live_objects && !w::live_com_scopes, "Each injected native stage balances object/COM cleanup");
    }
    w::fail_at = 0;
    image_fixtures::Case jpeg = image_fixtures::CASES[image_fixtures::CASES.len - 2];
    check(@fault_is(image::decode(&registry, jpeg.encoded[:12]), image::DECODE_FAILED), "Truncated JPEG native failure returns without image admission");
    check(!w::live_objects && !w::live_com_scopes, "Rejected JPEG balances native resources");
    char[] oversized = mem::new_array(char, jpeg.encoded.len);
    defer mem::free(oversized);
    foreach (i, byte : jpeg.encoded) oversized[i] = byte;
    bool found;
    for (sz i = 0; i + 9 < oversized.len; i++)
    {
        if (oversized[i] != 255 || oversized[i + 1] != 192) continue;
        oversized[i + 7] = (char)((image::MAX_DIMENSION+1)>>8); oversized[i + 8] = (char)(image::MAX_DIMENSION+1); found = true; break;
    }
    check(found && @fault_is(image::decode(&registry, oversized), image::INVALID_IMAGE), "Native JPEG dimensions reject before RGBA conversion allocation");
    image::Owner[64] owners;
    foreach (&owner : owners) *owner = image::rgba(&registry, jpeg.width, jpeg.height, jpeg.pixels)!!;
    check(@fault_is(image::decode(&registry, sample.encoded), ownership::CAPACITY) && !w::live_objects && !w::live_com_scopes,
        "Resource admission failure retires all decoder scopes while preserving existing owners");
    foreach (&owner : owners) owner.release()!!;
    // Existing MTA forces our STA request down RPC_E_CHANGED_MODE. Existing STA
    // produces S_FALSE. Both must remain initialized until this caller releases.
    for (uint mode = 0; mode <= 2; mode += 2)
    {
        int status = w::initialize_com(null, mode);
        check(status >= 0, "Regression owns an outer COM initialization in its own test process");
        fixture(&registry, sample)!!;
        check(!w::live_objects && !w::live_com_scopes, "Decoder does not retire caller-owned COM initialization");
        int repeated = w::initialize_com(null, mode);
        check(repeated == 1, "Caller apartment remains initialized after decoding");
        w::uninitialize_com(); w::uninitialize_com();
    }
    registry.close()!!;
    io::printfn("Native image checks passed: %d original PNG/JPEG fixtures, 66 SDK facts, scoped COM conversion, injected failures and existing apartment preservation", image_fixtures::CASES.len);
}
