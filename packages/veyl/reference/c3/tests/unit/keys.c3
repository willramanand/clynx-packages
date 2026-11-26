module key_checks;
import input, text::editing, std::io, libc;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("KEY CHECK FAILED: %s", message); libc::exit(1); }
}
fn void run()
{
    for (uint code = 1; code <= (uint)input::LAST_KEY; code++)
    {
        input::Event event = {.kind = input::Kind.KEY_DOWN, .key = (input::Key)code};
        check(event.valid(), "Every admitted named key supports key events");
    }
    for (uint bits = 0; bits < 32; bits++) check(input::valid_modifiers((input::Modifiers)bits), "All known modifier combinations admitted");
    check(!input::valid_modifiers((input::Modifiers)32), "Unknown modifier bits rejected; raw key bounds checked before enum conversion");
    input::Event none = {.kind = input::Kind.KEY_DOWN};
    check(!none.valid(), "Key events cannot carry the none key");
    text::editing::History* history = mem::new(text::editing::History);
    defer mem::free(history);
    text::editing::Buffer value = text::editing::buffer("abc")!!;
    check(!history.dispatch(&value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.B}, true)!!.changed() && value.value()!! == "abc",
        "Named letter packet does not synthesize text");
    check(!history.dispatch(&value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.LEFT, .modifiers = input::SUPER}, true)!!.changed() && value.selection()!!.caret == 3,
        "Super navigation cannot invoke an editor command");
    check(!history.dispatch(&value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.A, .modifiers = input::SUPER | input::CONTROL}, true)!!.changed(),
        "Super Control shortcut cannot invoke editor select-all");
    check(history.dispatch(&value, {.kind = input::Kind.TEXT, .scalar = (input::Scalar)'B'}, true)!!.text_changed && value.value()!! == "abcB",
        "Text arrives only through an independent scalar packet");
    io::printn("Named key checks passed: extended named keys, all modifier combinations, unknown rejection, key/text separation and Super command isolation");
}
