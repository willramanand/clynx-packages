module backend_input_checks;
import platform::windows::raw @public, platform, input, std::io, std::math, libc;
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
    check(platform::capabilities().key_text_preview == (raw::key_text_supported() != 0), "Preview capability follows the native nonmutating-flag requirement");
    check(platform::capabilities().ime && platform::capabilities().text_input, "Windows reports the implemented IMM adapter; per-window availability is separate");
    raw::Input* native = mem::new(raw::Input);
    defer mem::free(native);
    input::Batch* batch = mem::new(input::Batch);
    defer mem::free(batch);
    native.width = 100; native.height = 120;
    native.count = 3;
    native.events[0] = {.kind = 2, .x = 1, .y = 10};
    native.events[1] = {.kind = 3, .x = 50, .y = 70};
    native.events[2] = {.kind = 4, .x = 5, .y = 20, .delta = -0.25f};
    raw::normalize(native, batch)!!;
    check(batch.events()!!.len == 3 && batch.storage[0].kind == input::Kind.PRESS && batch.storage[1].y == 70 && batch.storage[2].delta == -0.25f, "Owned typed batch preserves per-event data");
    native.events[1].kind = 999;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Invalid later packet rejects whole batch");
    native.events[1].kind = 3;
    native.events[1].modifiers = 32;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Unknown modifiers reject");
    native.events[1].modifiers = 0;
    native.events[1].kind = 6; native.events[1].key = (uint)input::LAST_KEY + 1;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Unknown key rejects before enum conversion");
    native.count = 129;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Raw count is checked before array access");
    native.overflow = 1;
    check(@fault_is(raw::normalize(native, batch), input::OVERFLOW), "Overflow cannot publish partial batch");
    batch.count = 129;
    check(@fault_is(batch.events(), input::INVALID_EVENT), "Public batch slice count checked");
    native.overflow = 0; native.count = 0;
    float infinity = (float)math::FLOAT_MAX; infinity *= 2;
    native.mouse_x = infinity;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Batch summary coordinates must also be finite");
    native.mouse_x = 0; native.count = 2;
    native.events[0] = {.kind = (uint)input::Kind.TEXT, .scalar = 0x1f600};
    native.events[1] = {.kind = (uint)input::Kind.KEY_DOWN, .key = (uint)input::Key.BACKSPACE};
    raw::normalize(native, batch)!!;
    check(batch.storage[0].scalar == (input::Scalar)0x1f600 && batch.storage[1].key == input::Key.BACKSPACE, "Text and editing keys preserve packet order");
    native.events[0].scalar = 0xd800;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Native surrogate scalar rejects before typed publication");
    native.count = 2;
    native.events[0] = {.kind = (uint)input::Kind.COMPOSITION_UPDATE, .composition = {.length = 3, .anchor = 3, .caret = 3}};
    native.events[0].composition.storage[0] = 0xe3; native.events[0].composition.storage[1] = 0x81; native.events[0].composition.storage[2] = 0xab;
    native.events[1] = {.kind = (uint)input::Kind.COMPOSITION_END};
    raw::normalize(native, batch)!!;
    check(batch.storage[0].composition.value()!! == "に" && batch.storage[1].kind == input::Kind.COMPOSITION_END, "Composition bytes and lifecycle order copied into owned public events");
    native.events[0].composition.storage[0] = 'x';
    check(batch.storage[0].composition.value()!! == "に", "Native buffer reuse cannot change published composition text");
    native.events[0].composition.storage[0] = 0xe3;
    native.events[1].composition.length = input::COMPOSITION_LIMIT + 1;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT) && batch.storage[0].composition.value()!! == "に" && batch.count == 2,
        "Malformed later composition packet preserves the entire previously published batch");
    native.count = 1;
    native.events[0] = {.kind = (uint)input::Kind.KEY_DOWN, .key = (uint)input::Key.A,
        .key_text = {.mode = (uint)input::KeyTextMode.PREVIEW, .length = 2}, .key_ticket = {9, 2}};
    native.events[0].key_text.storage[0] = 0xc3; native.events[0].key_text.storage[1] = 0xa9;
    raw::normalize(native, batch)!!;
    native.events[0].key_text.storage[0] = 'x';
    check(batch.storage[0].key_text.value()!! == "é" && batch.storage[0].key_ticket.window == 9,
        "Preview and ticket publish as copied C3 values");
    native.events[0].key_text.length = input::KEY_TEXT_LIMIT + 1;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT) && batch.storage[0].key_text.value()!! == "é",
        "Malformed later native preview preserves the previous batch");
    native.events[0].key_text.length = 0; native.events[0].key_text.mode = (uint)input::KeyTextMode.REPLAY;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Native producer cannot forge a replay packet");
    native.count = 1; native.events[0] = {.kind = (uint)input::Kind.KEYBOARD_LAYOUT};
    raw::normalize(native, batch)!!;
    check(batch.storage[0].kind == input::Kind.KEYBOARD_LAYOUT && batch.storage[0].valid(), "Layout notification is distinct from dead/text boundary");
    native.events[0].key = (uint)input::Key.A;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT) && batch.storage[0].kind == input::Kind.KEYBOARD_LAYOUT,
        "Malformed layout notification cannot publish a partial batch");
    native.events[0] = {.kind = (uint)input::Kind.MODIFIERS_CHANGED, .modifiers = (uint)input::SHIFT, .scalar = 1};
    raw::normalize(native, batch)!!;
    check(batch.storage[0].kind == input::Kind.MODIFIERS_CHANGED && batch.storage[0].modifiers == input::SHIFT &&
        batch.storage[0].caps_lock && !batch.storage[0].scalar && !batch.storage[0].key_ticket.present(),
        "Private Caps Lock flag normalizes to public bool without text or ticket");
    native.events[0].scalar = 2;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT) && batch.storage[0].caps_lock,
        "Malformed Caps Lock flag rejects before boolean conversion and preserves batch");
    native.events[0].scalar = 0; native.events[0].kind = (uint)input::Kind.MODIFIERS_SYNC;
    raw::normalize(native, batch)!!;
    check(batch.storage[0].kind == input::Kind.MODIFIERS_SYNC && !batch.storage[0].caps_lock, "Focus sync stays distinct from a modifier transition");
    native.events[0].repeat = 1;
    check(@fault_is(raw::normalize(native, batch), input::INVALID_EVENT), "Modifier packet cannot borrow key repeat semantics");
    native.count=2;
    native.events[0]={.kind=(uint)input::Kind.WHEEL,.x=-3,.y=4,.delta=-0.25};
    native.events[1]={.kind=(uint)input::Kind.WHEEL_HORIZONTAL,.x=9,.y=10,.delta=0.125,.modifiers=(uint)input::CONTROL};
    raw::normalize(native,batch)!!;
    check(batch.storage[0].kind == input::Kind.WHEEL && batch.storage[1].kind == input::Kind.WHEEL_HORIZONTAL &&
        batch.storage[1].delta == 0.125 && batch.storage[1].x == 9 && batch.storage[1].modifiers == input::CONTROL,
        "Independent wheel axes retain fractional detents, positions, modifiers and order");
    native.events[1].delta=infinity;
    check(@fault_is(raw::normalize(native,batch),input::INVALID_EVENT) && batch.storage[1].delta == 0.125,
        "Malformed later horizontal wheel preserves previously published batch");
}

fn void run() { normalization(); io::printn("Windows input ABI/normalization checks passed"); }
