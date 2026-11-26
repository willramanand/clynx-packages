// W1.5F keymap API gaps: KeyContext editing, Modifiers helpers, Keystroke
// modifier/IME helpers, KeybindingKeystroke, KeyBinding load/meta/action_input,
// Action::name_for_type. Pinned upstream: Zed f0d896f2 keymap/, platform/keystroke.rs.
module keymap_gap_checks;
import input, input::context, input::keystroke, input::keyboard, input::key_binding, gpui, gpui::action, gpui::typed_action, platform, std::core::mem, std::io, libc;
alias kc = module input::context;
alias ks = module input::keystroke;
alias kb = module input::keyboard;
alias kbind = module input::key_binding;
const WINDOWS = platform::OperatingSystem.WINDOWS;
const MACOS = platform::OperatingSystem.MACOS;
const LINUX = platform::OperatingSystem.LINUX;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("KEYMAP GAP CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn bool word_is(kc::Value value, String expected) => value.present && value.word.value()!! == expected;
fn void key_context()
{
    kc::KeyContext defaults = kc::new_with_defaults(WINDOWS)!!;
    check(defaults.count == 1 && word_is(defaults.get("os")!!, "windows"), "Windows defaults set os=windows");
    check(word_is(kc::new_with_defaults(MACOS)!!.get("os")!!, "macos") && word_is(kc::new_with_defaults(LINUX)!!.get("os")!!, "linux"), "Other OS defaults");
    check(!defaults.primary()!!.present, "Key/value only context has no primary");

    kc::KeyContext context = kc::parse_context("mode = insert Editor Pane extra = 1")!!;
    check(word_is(context.primary()!!, "Editor"), "Primary is first identifier without value, not first entry");
    kc::KeyContext rest = context.secondary()!!;
    check(rest.count == 3 && !rest.contains("Editor")!! && rest.contains("Pane")!! && word_is(rest.get("mode")!!, "insert") &&
        word_is(rest.get("extra")!!, "1"), "Secondary keeps every entry except the primary, in order");
    check(rest.storage[0].key.value()!! == "mode" && rest.storage[1].key.value()!! == "Pane", "Secondary preserves order");

    kc::KeyContext base = kc::parse_context("Editor mode = normal")!!;
    kc::KeyContext other = kc::parse_context("mode = insert Vim Editor")!!;
    base.extend(&other)!!;
    check(base.count == 3 && word_is(base.get("mode")!!, "normal") && base.contains("Vim")!!, "Extend appends absent keys; existing keys keep first value");
    check(base.storage[2].key.value()!! == "Vim", "Extend appends in other order");
    base.extend(&base)!!;
    check(base.count == 3, "Self extend is a no-op");

    kc::KeyContext full;
    for (uint i = 0; i < kc::ENTRY_LIMIT; i++)
    {
        char[3] name = {'k', 'a' + (char)(i / 10), 'a' + (char)(i % 10)};
        (void)full.add((String)name[:3])!!;
    }
    kc::KeyContext small = kc::parse_context("Editor Pane")!!;
    kc::KeyContext overflow = kc::parse_context("New")!!;
    full.count--; // room for one entry only
    kc::KeyContext before = full;
    kc::KeyContext two = kc::parse_context("X Y")!!;
    check(@fault_is(full.extend(&two), kc::CAPACITY) && full.same(&before), "Extend over capacity fails and leaves self unchanged");
    full.extend(&overflow)!!;
    check(full.count == kc::ENTRY_LIMIT && full.contains("New")!!, "Extend fills the final slot");
    check(@fault_is(full.extend(null), kc::INVALID_CONTEXT), "Null other rejected");

    check(!small.is_empty()!!, "Non-empty context");
    small.clear()!!;
    check(small.is_empty()!! && small.count == 0 && !small.primary()!!.present, "Clear empties the context");
    small.count = kc::ENTRY_LIMIT + 1;
    check(@fault_is(small.clear(), kc::INVALID_CONTEXT) && @fault_is(small.is_empty(), kc::INVALID_CONTEXT) &&
        @fault_is(small.primary(), kc::INVALID_CONTEXT) && @fault_is(small.secondary(), kc::INVALID_CONTEXT), "Invalid context rejected");
}
fn void modifiers()
{
    input::Modifiers none = (input::Modifiers)0;
    input::Modifiers ctrl_shift = input::CONTROL | input::SHIFT;
    check(!none.modified() && ctrl_shift.modified() && input::FUNCTION.modified(), "modified reports any held modifier");
    check(none.number_of_modifiers() == 0 && ctrl_shift.number_of_modifiers() == 2 && input::ALL_MODIFIERS.number_of_modifiers() == 5,
        "number_of_modifiers counts each flag");
    check(input::secondary_key(WINDOWS) == input::CONTROL && input::secondary_key(LINUX) == input::CONTROL && input::secondary_key(MACOS) == input::SUPER,
        "secondary_key is Control on Windows/Linux, platform on macOS");
    check(ctrl_shift.secondary(WINDOWS) && !ctrl_shift.secondary(MACOS) && input::SUPER.secondary(MACOS) && !input::SUPER.secondary(WINDOWS),
        "secondary follows the OS secondary key");
    check(input::CONTROL.is_subset_of(ctrl_shift) && none.is_subset_of(input::SHIFT) && ctrl_shift.is_subset_of(ctrl_shift) &&
        !ctrl_shift.is_subset_of(input::CONTROL) && !input::ALT.is_subset_of(ctrl_shift), "is_subset_of is a bitwise subset");
}
fn bool input_is(ks::Keystroke keystroke, String expected) => keystroke.input.present && keystroke.input.value()!! == expected;
fn void keystrokes()
{
    foreach (name : (String[]){"shift", "control", "alt", "platform", "function"})
    {
        check(ks::parse(name)!!.is_modifier_key(), "Bare modifier keystroke is a modifier key");
    }
    check(!ks::parse("ctrl-a")!!.is_modifier_key() && !ks::parse("a")!!.is_modifier_key(), "Ordinary keys are not modifier keys");
    check(ks::parse("ctrl-shift")!!.is_modifier_key(), "Modifier key keeps other held modifiers");

    check(input_is(ks::parse("a")!!.with_simulated_ime()!!, "a"), "Printable key types itself");
    check(input_is(ks::parse("shift-a")!!.with_simulated_ime()!!, "A") && input_is(ks::parse("A")!!.with_simulated_ime()!!, "A"), "Shift upper-cases");
    check(input_is(ks::parse("space")!!.with_simulated_ime()!!, " ") && input_is(ks::parse("tab")!!.with_simulated_ime()!!, "\t") &&
        input_is(ks::parse("shift-enter")!!.with_simulated_ime()!!, "\n"), "space/tab/enter map to text");
    check(!ks::parse("f5")!!.with_simulated_ime()!!.input.present && !ks::parse("escape")!!.with_simulated_ime()!!.input.present &&
        !ks::parse("pageup")!!.with_simulated_ime()!!.input.present, "Non-printable keys stay without text");
    check(!ks::parse("ctrl-a")!!.with_simulated_ime()!!.input.present && !ks::parse("alt-a")!!.with_simulated_ime()!!.input.present &&
        !ks::parse("win-a")!!.with_simulated_ime()!!.input.present && !ks::parse("fn-a")!!.with_simulated_ime()!!.input.present,
        "Command modifiers block simulated text");
    check(input_is(ks::parse("a->x")!!.with_simulated_ime()!!, "x"), "Existing input text kept");
    check(input_is(ks::parse("é")!!.with_simulated_ime()!!, "é") && !ks::parse("shift-é")!!.with_simulated_ime()!!.input.present,
        "Non-ASCII shifted key keeps no guessed case mapping");
    ks::Keystroke broken = ks::parse("a")!!; broken.modifiers = (input::Modifiers)64;
    check(@fault_is(broken.with_simulated_ime(), ks::INVALID_KEYSTROKE) && !broken.is_modifier_key() && !broken.is_ime_in_progress(), "Invalid keystroke rejected");
    check(ks::parse("a")!!.is_ime_in_progress() && !ks::parse("a->a")!!.is_ime_in_progress() && !ks::parse("ctrl-a")!!.is_ime_in_progress() &&
        !ks::parse("left")!!.is_ime_in_progress() && ks::parse("shift-a")!!.is_ime_in_progress(), "is_ime_in_progress");
}
fn void keybinding_keystroke()
{
    ks::KeybindingKeystroke plain = ks::from_keystroke(ks::parse("ctrl-a->x")!!)!!;
    check(plain.key()!! == "a" && plain.modifiers()!! == input::CONTROL && plain.inner()!!.input.present, "from_keystroke uses inner as display");
    ks::KeybindingKeystroke mapped = ks::new_keybinding(ks::parse("ctrl-@")!!, input::CONTROL | input::SHIFT, "2")!!;
    check(mapped.key()!! == "2" && mapped.modifiers()!! == (input::CONTROL | input::SHIFT) && mapped.inner()!!.key.value()!! == "@" &&
        mapped.inner()!!.modifiers == input::CONTROL, "Windows key/modifiers return the display pair; inner keeps logical pair");
    char[64] buffer;
    check(mapped.unparse(buffer[..], WINDOWS)!! == "ctrl-shift-2", "unparse renders the display pair");
    mapped.set_key("b")!!;
    check(mapped.key()!! == "b" && mapped.inner()!!.key.value()!! == "b", "set_key updates inner and display");
    mapped.set_modifiers(input::ALT)!!;
    check(mapped.modifiers()!! == input::ALT && mapped.inner()!!.modifiers == input::ALT, "set_modifiers updates inner and display");
    check(@fault_is(mapped.set_key("B"), ks::INVALID_KEYSTROKE) && @fault_is(mapped.set_key(""), ks::INVALID_KEYSTROKE) &&
        @fault_is(mapped.set_modifiers((input::Modifiers)64), ks::INVALID_KEYSTROKE) && mapped.key()!! == "b" && mapped.modifiers()!! == input::ALT,
        "Rejected setters leave both pairs unchanged");
    char[ks::KEY_LIMIT + 1] long_key; foreach (&byte : long_key) *byte = 'k';
    check(@fault_is(mapped.set_key((String)long_key[..]), ks::CAPACITY), "Display key capped");
    plain.remove_key_char()!!;
    check(!plain.inner()!!.input.present, "remove_key_char clears inner input");
    check(@fault_is(ks::new_keybinding(ks::parse("a")!!, input::CONTROL, "A"), ks::INVALID_KEYSTROKE), "Invalid display key rejected");
    ks::KeybindingKeystroke bad = plain; bad.display_modifiers = (input::Modifiers)64;
    check(@fault_is(bad.key(), ks::INVALID_KEYSTROKE) && @fault_is(bad.inner(), ks::INVALID_KEYSTROKE), "Invalid wrapper rejected");
}
fn kb::Entry entry(input::Key key, String plain, String shifted) => {.key = key, .plain = kb::label(plain)!!, .shifted = kb::label(shifted)!!};
fn void key_binding_load()
{
    kbind::LoadTrace trace;
    kbind::KeyBinding binding = kbind::load({.keystrokes = "  secondary-k  ctrl-w ", .action = (action::Id)7}, WINDOWS, null, &trace)!!;
    check(trace.stage == kbind::LoadStage.NONE && binding.count == 2, "Load parses whitespace-separated sequence");
    ks::KeybindingKeystroke[] strokes = binding.keystrokes()!!;
    check(strokes.len == 2 && strokes[0].key()!! == "k" && strokes[0].modifiers()!! == input::CONTROL && strokes[1].key()!! == "w", "secondary resolves to Control on Windows");
    check(kbind::load({.keystrokes = "secondary-k", .action = (action::Id)7}, MACOS)!!.keystrokes()!![0].modifiers()!! == input::SUPER, "secondary resolves to platform on macOS");
    check(binding.action()!! == (action::Id)7 && @fault_is(binding.predicate(), kbind::NOT_PRESENT) && @fault_is(binding.meta(), kbind::NOT_PRESENT) &&
        @fault_is(binding.action_input(), kbind::NOT_PRESENT), "Absent optional fields are NOT_PRESENT");

    kc::Predicate predicate = kc::parse_predicate("Editor && mode == insert")!!;
    binding = kbind::load({.keystrokes = "ctrl-s", .action = (action::Id)3, .predicate = &predicate, .action_input = "{\"save\": true}", .has_action_input = true}, WINDOWS)!!;
    check(binding.predicate()!!.same(&predicate) && binding.action_input()!! == "{\"save\": true}", "Predicate and action input stored");
    kbind::KeyBinding empty_input = kbind::load({.keystrokes = "ctrl-s", .action = (action::Id)3, .has_action_input = true}, WINDOWS)!!;
    check(empty_input.action_input()!! == "", "Present empty action input differs from absent");
    binding.set_meta((kbind::MetaIndex)0)!!;
    check(binding.meta()!! == (kbind::MetaIndex)0, "set_meta stores index zero as present");
    kbind::KeyBinding tagged = binding.with_meta((kbind::MetaIndex)42)!!;
    check(tagged.meta()!! == (kbind::MetaIndex)42 && binding.meta()!! == (kbind::MetaIndex)0, "with_meta returns a tagged copy");

    // Parse trace: failing keystroke index plus byte span.
    check(@fault_is(kbind::load({.keystrokes = "ctrl-a  ctrl-bogus-x b", .action = (action::Id)1}, WINDOWS, null, &trace), ks::INVALID_KEYSTROKE) &&
        trace.stage == kbind::LoadStage.KEYSTROKE && trace.cause == ks::INVALID_KEYSTROKE && trace.keystroke_index == 1 && trace.offset == 8 && trace.length == 12,
        "Invalid keystroke reports index and byte span");
    check(@fault_is(kbind::load({.keystrokes = "é secondary-", .action = (action::Id)1}, WINDOWS, null, &trace), ks::INVALID_KEYSTROKE) &&
        trace.keystroke_index == 1 && trace.offset == 3 && trace.length == 10, "Span offsets are byte offsets after multibyte keys");
    check(@fault_is(kbind::load({.keystrokes = "a b c d e", .action = (action::Id)1}, WINDOWS, null, &trace), ks::CAPACITY) &&
        trace.stage == kbind::LoadStage.KEYSTROKE && trace.keystroke_index == 4 && trace.offset == 8 && trace.length == 1, "Keystroke count capped with trace");
    check(@fault_is(kbind::load({.keystrokes = "   ", .action = (action::Id)1}, WINDOWS, null, &trace), ks::INVALID_KEYSTROKE) &&
        trace.stage == kbind::LoadStage.SOURCE, "Empty source is a whole-source failure");
    char[kbind::SOURCE_LIMIT + 1] huge; foreach (&byte : huge) *byte = ' ';
    check(@fault_is(kbind::load({.keystrokes = (String)huge[..], .action = (action::Id)1}, WINDOWS, null, &trace), kbind::CAPACITY) &&
        trace.stage == kbind::LoadStage.SOURCE && trace.offset == kbind::SOURCE_LIMIT, "Source length capped");
    check(@fault_is(kbind::load({.keystrokes = (String)huge[:kbind::SOURCE_LIMIT], .action = (action::Id)1}, WINDOWS, null, &trace), ks::INVALID_KEYSTROKE) &&
        trace.stage == kbind::LoadStage.SOURCE, "Source exactly at cap is parsed, not capped");
    char[kbind::ACTION_INPUT_LIMIT + 1] big_input; foreach (&byte : big_input) *byte = 'x';
    check(@fault_is(kbind::load({.keystrokes = "a", .action = (action::Id)1, .action_input = (String)big_input[..], .has_action_input = true}, WINDOWS, null, &trace), kbind::CAPACITY) &&
        trace.stage == kbind::LoadStage.ACTION_INPUT && trace.offset == kbind::ACTION_INPUT_LIMIT, "Action input capped");
    check(kbind::load({.keystrokes = "a", .action = (action::Id)1, .action_input = (String)big_input[:kbind::ACTION_INPUT_LIMIT], .has_action_input = true}, WINDOWS)!!
        .action_input()!!.len == kbind::ACTION_INPUT_LIMIT, "Action input at cap accepted");
    char[2] invalid_utf8 = {0xff, 'a'};
    check(@fault_is(kbind::load({.keystrokes = "a", .action = (action::Id)1, .action_input = (String)invalid_utf8[..], .has_action_input = true}, WINDOWS, null, &trace), kbind::INVALID_BINDING) &&
        trace.stage == kbind::LoadStage.ACTION_INPUT, "Action input must be UTF-8");
    check(@fault_is(kbind::load({.keystrokes = (String)invalid_utf8[..], .action = (action::Id)1}, WINDOWS, null, &trace), ks::INVALID_KEYSTROKE) &&
        trace.stage == kbind::LoadStage.SOURCE, "Keystroke source must be UTF-8");
    check(@fault_is(kbind::load({.keystrokes = "a", .action = (action::Id)0}, WINDOWS, null, &trace), kbind::INVALID_BINDING) && trace.stage == kbind::LoadStage.ACTION, "Zero action rejected");
    check(@fault_is(kbind::load({.keystrokes = "a", .action = (action::Id)1, .action_input = "x"}, WINDOWS, null, &trace), kbind::INVALID_BINDING) &&
        trace.stage == kbind::LoadStage.ACTION_INPUT, "Action input text without presence flag rejected");
    kc::Predicate broken_predicate = predicate; broken_predicate.root = 99;
    check(@fault_is(kbind::load({.keystrokes = "a", .action = (action::Id)1, .predicate = &broken_predicate}, WINDOWS, null, &trace), kbind::INVALID_BINDING) &&
        trace.stage == kbind::LoadStage.PREDICATE, "Invalid predicate rejected");

    // Keyboard mapper: Windows display pair, key equivalents and mapping trace.
    kb::Snapshot* layout = mem::new(kb::Snapshot); defer mem::free(layout);
    kb::Entry[2] entries = {entry(input::Key.DIGIT_2, "é", "2"), entry(input::Key.OEM_3, "^", "@")};
    kb::snapshot("0000040c", entries[..], layout)!!;
    binding = kbind::load({.keystrokes = "ctrl-2", .action = (action::Id)1}, WINDOWS, layout)!!;
    ks::KeybindingKeystroke stroke = binding.keystrokes()!![0];
    check(stroke.key()!! == "é" && stroke.modifiers()!! == (input::CONTROL | input::SHIFT) && stroke.inner()!!.key.value()!! == "2" &&
        stroke.inner()!!.modifiers == input::CONTROL, "Current-layout mapper sets display pair");
    binding = kbind::load({.keystrokes = "ctrl-@", .action = (action::Id)1, .use_key_equivalents = true}, WINDOWS, layout)!!;
    stroke = binding.keystrokes()!![0];
    check(stroke.key()!! == "é" && stroke.modifiers()!! == (input::CONTROL | input::SHIFT), "Key equivalents map through US positions");
    check(@fault_is(kbind::load({.keystrokes = "a ctrl-x->y", .action = (action::Id)1}, WINDOWS, layout, &trace), kb::INVALID_MAPPING) &&
        trace.stage == kbind::LoadStage.MAPPING && trace.keystroke_index == 1 && trace.offset == 2 && trace.length == 9, "Mapping failure reports keystroke span");
    binding.count = 0;
    check(@fault_is(binding.keystrokes(), kbind::INVALID_BINDING) && @fault_is(binding.set_meta((kbind::MetaIndex)1), kbind::INVALID_BINDING), "Invalid binding rejected");
}
struct Named { long value; }
struct Unregistered { long value; }
struct Undeclared { long value; }
fn bool Named.equals(self, Named other) => self.value == other.value;
fn bool Unregistered.equals(self, Unregistered other) => self.value == other.value;
fn bool Undeclared.equals(self, Undeclared other) => self.value == other.value;
fn void name_for_type()
{
    gpui::App* app = mem::new(gpui::App); defer mem::free(app); app.init()!!;
    gpui::ActionType named = typed_action::declare{Named}(app, {.name = "Save", .namespace_name = "editor", .deprecated_aliases = {"OldSave"}})!!;
    (void)typed_action::declare{Unregistered}(app, {.name = "Hidden", .no_register = true})!!;
    String name = typed_action::name_for_type{Named}(app, mem)!!; defer mem::free(name);
    check(name == "editor::Save", "name_for_type returns the canonical namespaced name, not an alias");
    String hidden = typed_action::name_for_type{Unregistered}(app, mem)!!; defer mem::free(hidden);
    check(hidden == "Hidden", "name_for_type covers no_register declarations");
    String by_type = named.name_copy(mem)!!; defer mem::free(by_type);
    check(by_type == "editor::Save", "ActionType.name_copy");
    check(@fault_is(typed_action::name_for_type{Undeclared}(app, mem), gpui::ACTION_NOT_FOUND), "Undeclared type not found");
    check(@fault_is(typed_action::name_for_type{Named}(null, mem), gpui::INVALID_CALLBACK), "Null App rejected");
    app.close_action_catalog()!!;
    check(@fault_is(typed_action::name_for_type{Named}(app, mem), gpui::ACTION_CATALOG_CLOSED), "Closed catalog rejected");
    app.close()!!;
}
fn void run()
{
    key_context(); modifiers(); keystrokes(); keybinding_keystroke(); key_binding_load(); name_for_type();
    io::printn("Keymap gap checks passed.");
}
