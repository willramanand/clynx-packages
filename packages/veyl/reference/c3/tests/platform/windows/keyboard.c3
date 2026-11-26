module native_keyboard_checks;
import input, input::keyboard, platform::windows::keyboard @public, platform, std::core::mem, std::io, libc;
alias kb = module input::keyboard;
alias win = module platform::windows::keyboard;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("NATIVE KEYBOARD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void run()
{
    foreach (index, expected : win::FACTS) { check(win::fact((uint)index) == expected, "Independent snapshot ABI facts"); }
    check(win::fact((uint)win::FACTS.len) == 0xffffffffu, "ABI fact sentinel");
    win::Snapshot* source = mem::new(win::Snapshot); defer mem::free(source);
    kb::Snapshot* output = mem::new(kb::Snapshot); defer mem::free(output);
    kb::Snapshot* saved = mem::new(kb::Snapshot); defer mem::free(saved);
    source.id.length = 8; String id = "00000409";
    foreach (index, byte : id) source.id.storage[index] = byte;
    source.count = 1; source.entries[0] = {.key = (uint)input::Key.DIGIT_2, .flags = 1,
        .plain = {.length = 2}, .shifted = {.length = 1}};
    source.entries[0].plain.storage[0] = 0xc3; source.entries[0].plain.storage[1] = 0xa9;
    source.entries[0].shifted.storage[0] = '2';
    win::normalize(source, output)!!; *saved = *output;
    check(output.valid() && output.storage[0].plain.value()!! == "é" && output.storage[0].plain_dead,
        "Raw UTF8 labels/dead metadata normalize into copied C3 values");
    source.entries[0].plain.storage[1] = 0xa8;
    check(output.storage[0].plain.value()!! == "é", "Native buffer reuse cannot mutate published labels");
    source.entries[0].plain.storage[1] = 0xa9;
    for (uint failure = 0; failure < 11; failure++)
    {
        win::Snapshot original = *source;
        switch (failure)
        {
            case 0: source.count = kb::LIMIT + 1;
            case 1: source.id.length = 65;
            case 2: source.id.storage[0] = 'g';
            case 3: source.entries[0].key = (uint)input::LAST_KEY + 1;
            case 4: source.entries[0].flags = 4;
            case 5: source.entries[0].plain.length = 65;
            case 6: source.entries[0].shifted.length = 65;
            case 7: source.entries[0].plain.storage[1] = 0xff;
            case 8: source.entries[0].key = (uint)input::Key.F1;
            case 9: source.count = 2; source.entries[1] = source.entries[0];
            case 10: source.entries[0].plain.length = 0;
        }
        check(@fault_is(win::normalize(source, output), kb::INVALID_LAYOUT) && saved.same(output)!!,
            "Malformed raw capture rejects before access/enum conversion and preserves output");
        *source = original;
    }
    check(@fault_is(win::normalize(null, output), kb::INVALID_LAYOUT) && saved.same(output)!!, "Null native capture rejected atomically");
    if (platform::capabilities().key_text_preview)
    {
        kb::capture(output)!!;
        check(output.valid() && output.count == 24 && output.id.length == 8, "Read-only current caller-thread Windows snapshot executes");
        io::printfn("Current Windows keyboard snapshot captured read-only: %s, %d candidates; no layout activation/input injection", output.id.value()!!, output.count);
    }
    io::printn("Native keyboard normalization checks passed: independent ABI, copied labels, malformed raw/enum/UTF8/dead metadata and atomic publication");
}
