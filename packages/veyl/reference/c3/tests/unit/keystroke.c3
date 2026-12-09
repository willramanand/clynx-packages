module keystroke_checks;
import input, input::keystroke, input::bindings, platform, text::editing, ui, ui::elements, gpui, std::io, libc;
alias ks = module input::keystroke;
alias b = module input::bindings;
alias el = module ui::elements;
const WINDOWS = platform::OperatingSystem.WINDOWS;
const MACOS = platform::OperatingSystem.MACOS;
const LINUX = platform::OperatingSystem.LINUX;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("KEYSTROKE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void expect(String source, String key, input::Modifiers modifiers)
{
    ks::Keystroke result = ks::parse(source)!!;
    check(result.valid() && result.key.value()!! == key && result.modifiers == modifiers, "Logical keystroke normalization");
}
fn void grammar()
{
    expect("ctrl-A", "a", input::CONTROL | input::SHIFT);
    expect("CTRL-ALT-FN-WIN-SHIFT-Tab", "tab", input::ALL_MODIFIERS);
    expect("Ctrl-Ctrl-a", "a", input::CONTROL);
    expect("cmd-super-win-f5", "f5", input::SUPER);
    expect("-", "-", (input::Modifiers)0); expect("ctrl--", "-", input::CONTROL);
    expect("ctrl-shift", "shift", input::CONTROL); expect("ctrl-alt", "control", input::ALT);
    expect("alt-win", "alt", input::SUPER); expect("fn", "function", (input::Modifiers)0);
    expect("cmd", "platform", (input::Modifiers)0); expect("control", "control", (input::Modifiers)0);
    expect("é", "é", (input::Modifiers)0); expect("Γ", "Γ", (input::Modifiers)0);
    check(@fault_is(ks::parse("secondary-a"), ks::OS_REQUIRED), "Secondary alias requires explicit host policy");
    ks::Keystroke win = ks::parse_with_os("secondary-a", WINDOWS)!!;
    ks::Keystroke mac = ks::parse_with_os("secondary-a", MACOS)!!;
    ks::Keystroke linux = ks::parse_with_os("secondary-a", LINUX)!!;
    check(win.modifiers == input::CONTROL && mac.modifiers == input::SUPER && linux.modifiers == input::CONTROL,
        "Secondary resolves by explicit OS without reading or changing host layout");
    char[9] bytes = {'c','t','r','l','-','a','-','>','x'};
    ks::Keystroke copied = ks::parse((String)bytes[..])!!; bytes[5] = 'b'; bytes[8] = 'y';
    check(copied.key.value()!! == "a" && copied.input.value()!! == "x", "Parser owns key and optional test-input bytes");
    ks::Keystroke unicode = ks::parse("ctrl-a->é😀-x")!!;
    check(unicode.input.value()!! == "é😀-x", "Input suffix owns complete multi-scalar text including hyphens");
    char[ks::SOURCE_LIMIT] output;
    check(unicode.format(output[..], WINDOWS)!! == "ctrl-a", "Canonical binding format omits simulation input by default");
    check(unicode.format(output[..], WINDOWS, true)!! == "ctrl-a->é😀-x", "Explicit input formatting preserves copied test suffix");
    ks::Keystroke minus = ks::parse("ctrl--->é")!!;
    check(minus.key.value()!! == "-" && minus.input.value()!! == "é" && minus.format(output[..], WINDOWS, true)!! == "ctrl--->é",
        "Literal hyphen and input-arrow syntax remain unambiguous");
    ks::Keystroke platform_key = ks::parse("cmd-shift-p")!!;
    check(platform_key.format(output[..], WINDOWS)!! == "win-shift-p" && platform_key.format(output[..], MACOS)!! == "cmd-shift-p" &&
        platform_key.format(output[..], LINUX)!! == "super-shift-p", "Canonical platform modifier spelling is OS-specific");
    check(@fault_is(unicode.to_named(), ks::UNSUPPORTED_KEY), "Test metadata cannot be silently dropped by named conversion");
    ks::Keystroke cleaned = unicode.without_input(); check(cleaned.to_named()!!.key == input::Key.A, "Explicit metadata removal permits named conversion");
    ks::Keystroke logical = ks::parse("ctrl-@")!!;
    check(logical.valid() && @fault_is(logical.to_named(), ks::UNSUPPORTED_KEY), "Logical punctuation never assumes a US virtual-key position");
    ks::Sequence sequence = ks::parse_sequence_with_os("\u2003secondary-k\tctrl-r\u00a0oem1 numpadenter", WINDOWS)!!;
    check(sequence.count == 4 && sequence.storage[0].modifiers == input::CONTROL && sequence.storage[3].to_named()!!.key == input::Key.NUMPAD_ENTER,
        "Bounded sequences split Unicode whitespace and retain typed modifier/key identity");
    char[ks::SEQUENCE_SOURCE_LIMIT] text;
    check(sequence.format(text[..], WINDOWS)!! == "ctrl-k ctrl-r oem1 numpadenter", "Sequence formatting is canonical and parseable");
    b::Sequence named = b::parse_keys("ctrl-k ctrl-r oem1 numpadenter", WINDOWS)!!;
    check(named.count == 4 && named.storage[2].key == input::Key.OEM_1, "Logical sequence bridge validates every supported named key");
}
fn void round_trips()
{
    char[ks::SOURCE_LIMIT] output;
    uint successes = 0; uint rejected = 0;
    for (uint code = 1; code <= (uint)input::LAST_KEY; code++)
    {
        for (uint bits = 0; bits <= (uint)input::ALL_MODIFIERS; bits++)
        {
            b::Stroke original = {(input::Key)code, (input::Modifiers)bits};
            ks::Keystroke logical = ks::from_named(original)!!;
            bool ambiguous = (original.key == input::Key.MODIFIER_SHIFT && (bits & (uint)input::SHIFT)) ||
                (original.key == input::Key.MODIFIER_ALT && (bits & (uint)(input::SHIFT | input::CONTROL | input::ALT)));
            if (ambiguous)
            {
                output[0] = 'Q';
                check(@fault_is(logical.format(output[..], WINDOWS), ks::UNREPRESENTABLE) && output[0] == 'Q', "Ambiguous modifier key formatting rejects atomically");
                rejected++; continue;
            }
            String encoded = logical.format(output[..], WINDOWS)!!;
            ks::Keystroke parsed = ks::parse_with_os(encoded, WINDOWS)!!;
            check(parsed.to_named()!!.equals(original), "Every representable named key/modifier round-trips without layout assumptions"); successes++;
        }
    }
    check(successes + rejected == (uint)input::LAST_KEY * 32 && rejected == 44, "Exhaustive named modifier matrix has explicit representability limits");
}
fn void failures()
{
    String[10] invalid = {"", " ", "ctrl-", "a-b", "ctrl---", "-a", "ctrl- ", "a->", "ctrl--a", "ctrl-\n"};
    foreach (source : invalid) check(@fault_is(ks::parse(source), ks::INVALID_KEYSTROKE), "Malformed grammar rejects");
    char[ks::SOURCE_LIMIT + 1] huge; huge[0] = 0xff;
    check(@fault_is(ks::parse((String)huge[..]), ks::CAPACITY), "Source bounds precede malformed UTF8 scanning");
    char[1] malformed = {0xff}; check(@fault_is(ks::parse((String)malformed[..]), ks::INVALID_KEYSTROKE), "Malformed UTF8 rejects within bounds");
    char[ks::KEY_LIMIT + 1] long_key; foreach (&byte : long_key) *byte = 'a';
    check(@fault_is(ks::parse((String)long_key[..]), ks::CAPACITY), "Logical key byte bound rejects before copy");
    char[ks::TEXT_LIMIT + 4] long_text; foreach (&byte : long_text) *byte = 'a';
    long_text[1] = '-'; long_text[2] = '>';
    check(@fault_is(ks::parse((String)long_text[..]), ks::CAPACITY), "Simulation text byte bound rejects before copy");
    check(@fault_is(ks::parse_sequence("a b c d e"), ks::CAPACITY) && @fault_is(ks::parse_sequence(" \t"), ks::INVALID_KEYSTROKE), "Sequence count/empty bounds reject");
    ks::Keystroke key = ks::parse("ctrl-shift-tab")!!;
    char[2] output = {'Q', 'R'};
    check(@fault_is(key.format(output[..], WINDOWS), ks::CAPACITY) && output[0] == 'Q' && output[1] == 'R', "Small caller output is preserved on format failure");
    key.key.length = ks::KEY_LIMIT + 1;
    check(@fault_is(key.to_named(), ks::INVALID_KEYSTROKE), "Forged key size rejects before string access");
    key = ks::parse("a")!!; key.input.length = ks::TEXT_LIMIT + 1;
    check(@fault_is(key.format(output[..], WINDOWS), ks::INVALID_KEYSTROKE), "Forged input text rejects before formatting");
    ks::Sequence sequence = ks::parse_sequence("a b")!!; sequence.storage[0] = ks::parse("a->x y")!!;
    char[ks::SEQUENCE_SOURCE_LIMIT] large; large[0] = 'Q';
    check(@fault_is(sequence.format(large[..], WINDOWS, true), ks::UNREPRESENTABLE) && large[0] == 'Q', "Ambiguous whitespace test suffix cannot corrupt sequence serialization");
    b::NamedKeymap* map = mem::new(b::NamedKeymap); defer mem::free(map);
    (void)map.add_binding_text("ctrl-k ctrl-r", {.action = (ui::Action)1}, WINDOWS)!!;
    ulong revision = map.revision;
    check(@fault_is(map.add_binding_text("ctrl-@", {.action = (ui::Action)2}, WINDOWS), ks::UNSUPPORTED_KEY) && map.revision == revision && map.count == 1,
        "Unsupported logical-to-named conversion leaves existing map untouched");
}
fn void defaults()
{
    text::editing::History* history = mem::new(text::editing::History); defer mem::free(history);
    text::editing::Buffer value = text::editing::buffer("abc")!!;
    check(!history.dispatch(&value, {.kind = input::Kind.KEY_DOWN, .key = input::Key.A, .modifiers = input::FUNCTION | input::CONTROL}, true)!!.changed() &&
        value.selection()!!.caret == value.length, "Function-modified keys cannot invoke editor select-all");
    gpui::App app; app.init()!!; el::Tree tree; tree.init(&app)!!;
    tree.@frame({0, 0, 100, 50}, el::box((el::Key)1, 0).column(0, 0).on_action((ui::Action)1); el::Frame frame)
    {
        (void)frame.add(frame.root()!!, el::box((el::Key)2, 25).on_click((ui::Action)1))!!; frame.finish()!!;
    }!!;
    el::Key[2] path = {(el::Key)1, (el::Key)2}; tree.focus(tree.find(path[..])!!)!!;
    (void)tree.key(input::Key.NUMPAD_ENTER, true)!!;
    check(tree.key(input::Key.NUMPAD_ENTER, false)!! == (ui::Action)1, "Numpad Enter has ordinary button activation semantics");
    (void)tree.key(input::Key.NUMPAD_ENTER, true, false, input::FUNCTION)!!;
    check(!tree.key(input::Key.NUMPAD_ENTER, false, false, input::FUNCTION)!!, "Function modifier blocks default button activation");
    b::NamedKeymap* map = mem::new(b::NamedKeymap); defer mem::free(map);
    (void)map.add_binding_text("oem1", {.action = (ui::Action)1}, WINDOWS)!!;
    el::ChordResult* result = mem::new(el::ChordResult); defer mem::free(result);
    input::Event event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.OEM_1};
    tree.key_chords_when(map, event, 0, result)!!;
    check(!result.consumed, "Uncorrelated OEM packet cannot be mistaken for nontext command");
    event.key_text = input::key_text(input::KeyTextMode.PREVIEW, "ö")!!; event.key_ticket = {1, 1};
    tree.key_chords_when(map, event, 1, result)!!;
    check(result.count == 1 && result.storage[0].command.action == (ui::Action)1, "Correlated OEM preview admits explicit slot binding without assuming its character");
    tree.close()!!; app.close()!!;
}
fn void run()
{
    grammar(); round_trips(); failures(); defaults();
    io::printn("Keystroke checks passed: copied logical grammar/test suffix, explicit OS aliases, all named modifier round-trips, atomic format/unsupported conversion, Unicode chord parsing, OEM preview gate and Numpad Enter/Function defaults");
}
