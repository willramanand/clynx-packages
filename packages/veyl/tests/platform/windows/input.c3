module backend_input_checks;
import platform::windows::raw @public, input, std::io, std::math, libc;
fn void check(bool condition, String message)
{
    if (!condition) { io::eprintfn("INPUT/FOCUS CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void normalization()
{
    check(raw::verify_input_abi(), "Independent native/C3 facts must match");
    raw::Input native;
    native.width = 100; native.height = 120;
    native.count = 3;
    native.events[0] = {.kind = 2, .x = 1, .y = 10};
    native.events[1] = {.kind = 3, .x = 50, .y = 70};
    native.events[2] = {.kind = 4, .x = 5, .y = 20, .delta = -0.25f};
    input::Batch batch = raw::normalize(&native)!!;
    check(batch.events()!!.len == 3 && batch.storage[0].kind == input::Kind.PRESS && batch.storage[1].y == 70 && batch.storage[2].delta == -0.25f, "Owned typed batch preserves per-event data");
    native.events[1].kind = 999;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Invalid later packet rejects whole batch");
    native.events[1].kind = 3;
    native.events[1].modifiers = 8;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Unknown modifiers reject");
    native.events[1].modifiers = 0;
    native.events[1].kind = 6; native.events[1].key = 99;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Unknown key rejects before enum conversion");
    native.count = 129;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Raw count is checked before array access");
    native.overflow = 1;
    check(@fault_is(raw::normalize(&native), input::OVERFLOW), "Overflow cannot publish partial batch");
    batch.count = 129;
    check(@fault_is(batch.events(), input::INVALID_EVENT), "Public batch slice count checked");
    native.overflow = 0; native.count = 0;
    float infinity = (float)math::FLOAT_MAX; infinity *= 2;
    native.mouse_x = infinity;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Batch summary coordinates must also be finite");
    native.mouse_x = 0; native.count = 2;
    native.events[0] = {.kind = (uint)input::Kind.TEXT, .scalar = 0x1f600};
    native.events[1] = {.kind = (uint)input::Kind.KEY_DOWN, .key = (uint)input::Key.BACKSPACE};
    batch = raw::normalize(&native)!!;
    check(batch.storage[0].scalar == (input::Scalar)0x1f600 && batch.storage[1].key == input::Key.BACKSPACE, "Text and editing keys preserve packet order");
    native.events[0].scalar = 0xd800;
    check(@fault_is(raw::normalize(&native), input::INVALID_EVENT), "Native surrogate scalar rejects before typed publication");
}

fn void run() { normalization(); io::printn("Windows input ABI/normalization checks passed"); }
