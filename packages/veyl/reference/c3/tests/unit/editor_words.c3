module editor_word_checks;
import text::editing, text::grapheme, input, libc, std::io;
alias e = module text::editing;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("EDITOR WORD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch error = #expression) return error == expected;
    return false;
}
fn input::Event key(input::Key key, input::Modifiers modifiers = input::CONTROL)
{ return {.kind = input::Kind.KEY_DOWN, .key = key, .modifiers = modifiers}; }
fn void run()
{
    e::Buffer value = e::buffer("alpha_beta  gamma... delta")!!;
    ulong revision = value.revision;
    (void)value.command(e::Command.HOME)!!;
    (void)value.command(e::Command.WORD_RIGHT)!!;
    check(value.selection()!!.caret == 12, "Forward word keeps underscore and skips trailing spaces");
    (void)value.command(e::Command.WORD_RIGHT)!!;
    check(value.selection()!!.caret == 17, "Forward word stops at punctuation class");
    (void)value.command(e::Command.WORD_RIGHT)!!;
    check(value.selection()!!.caret == 21, "Forward punctuation run skips trailing whitespace");
    (void)value.command(e::Command.WORD_LEFT)!!;
    check(value.selection()!!.caret == 17, "Backward word skips preceding whitespace and punctuation run");
    (void)value.command(e::Command.WORD_LEFT)!!;
    check(value.selection()!!.caret == 12 && value.revision == revision, "Word movement leaves content revision unchanged");
    (void)value.command(e::Command.WORD_LEFT, true)!!;
    check(value.selection()!!.anchor == 12 && value.selection()!!.caret == 0, "Shift word movement retains directional anchor");
    (void)value.command(e::Command.WORD_RIGHT)!!;
    check(value.selection()!!.anchor == 12 && value.selection()!!.caret == 12, "Unextended word movement collapses selection to its edge");
    (void)value.select(3, 3)!!;
    (void)value.command(e::Command.WORD_RIGHT)!!;
    check(value.selection()!!.caret == 12, "Movement from inside a word reaches next class start");
    (void)value.select(10, 10)!!;
    (void)value.command(e::Command.WORD_RIGHT)!!;
    check(value.selection()!!.caret == 12, "Movement starting in whitespace only skips whitespace");

    // Multi-byte letters, combining clusters, nonbreaking/ideographic spaces,
    // joined emoji and flags must never expose an interior grapheme position.
    String[5] samples = {
        "cafe\u0301 noir", "\u03b1\u03b2_42\u00a0\u03b3", "a\u3000b",
        "go \U0001f468\u200d\U0001f469\u200d\U0001f467 now", "\U0001f1fa\U0001f1f8 \U0001f1e8\U0001f1e6"
    };
    foreach (sample : samples)
    {
        value = e::buffer(sample)!!;
        text::grapheme::Boundaries stops = text::grapheme::boundaries(sample)!!;
        foreach (offset : stops.offsets[:stops.count])
        {
            (void)value.select(offset, offset)!!;
            (void)value.command(e::Command.WORD_LEFT)!!;
            check(stops.contains(value.selection()!!.caret) && value.selection()!!.caret <= offset, "Backward Unicode word result is a grapheme boundary");
            (void)value.select(offset, offset)!!;
            (void)value.command(e::Command.WORD_RIGHT)!!;
            check(stops.contains(value.selection()!!.caret) && value.selection()!!.caret >= offset, "Forward Unicode word result is a grapheme boundary");
        }
    }
    value = e::buffer("cafe\u0301 noir")!!;
    (void)value.select(7, 7)!!;
    (void)value.command(e::Command.DELETE_WORD_LEFT)!!;
    check(value.value()!! == "noir" && !value.selection()!!.caret, "Backward word deletion removes complete combining word and whitespace");
    value = e::buffer("a \U0001f468\u200d\U0001f469\u200d\U0001f467 b")!!;
    (void)value.select(2, 2)!!;
    (void)value.command(e::Command.DELETE_WORD_RIGHT)!!;
    check(value.value()!! == "a b" && value.selection()!!.caret == 2, "Forward word deletion removes joined emoji without splitting it");

    e::History* history = mem::new(e::History); defer mem::free(history);
    value = e::buffer("one two three")!!;
    check(history.dispatch_outcome(&value, key(input::Key.BACKSPACE), true)!!.handled && value.value()!! == "one two ", "Ctrl Backspace dispatch deletes preceding word");
    (void)history.undo(&value)!!;
    check(value.value()!! == "one two three" && value.selection()!!.caret == 13, "Word deletion is one undo step with original selection");
    (void)history.redo(&value)!!;
    check(value.value()!! == "one two ", "Word deletion redo restores committed result");
    (void)history.dispatch_outcome(&value, key(input::Key.HOME, (input::Modifiers)0), true)!!;
    (void)history.dispatch_outcome(&value, key(input::Key.RIGHT, input::CONTROL | input::SHIFT), true)!!;
    check(value.selection()!!.anchor == 0 && value.selection()!!.caret == 4, "Ctrl Shift Right extends selection through dispatcher");
    (void)history.dispatch_outcome(&value, key(input::Key.DELETE), true)!!;
    check(value.value()!! == "two ", "Ctrl Delete removes existing selection without extending deletion");
    (void)history.undo(&value)!!;
    check(value.value()!! == "one two " && value.selection()!!.anchor == 0 && value.selection()!!.caret == 4, "Undo recovers exact directional selection before word deletion");
    (void)value.select(4, 4)!!;
    (void)history.dispatch_outcome(&value, key(input::Key.LEFT), true)!!;
    check(value.selection()!!.caret == 0, "Ctrl Left reaches previous identifier start");
    (void)history.dispatch_outcome(&value, key(input::Key.DELETE), true)!!;
    check(value.value()!! == "two ", "Ctrl Delete removes word and its trailing spaces");
    (void)history.undo(&value)!!;
    (void)value.select(0, 0)!!;
    e::DispatchOutcome edge = history.dispatch_outcome(&value, key(input::Key.BACKSPACE), true)!!;
    check(edge.handled && !edge.change.changed(), "Recognized word deletion at start is handled no-op");
    e::Buffer before = value;
    check(!history.dispatch_outcome(&value, key(input::Key.DELETE), false)!!.handled && value.value()!! == before.value()!!, "Inactive editor ignores word shortcuts");
    check(!history.dispatch_outcome(&value, key(input::Key.DELETE, input::CONTROL | input::ALT), true)!!.handled, "AltGr does not trigger word shortcuts");
    input::Event preferred = key(input::Key.DELETE);
    preferred.key_text = input::key_text(input::KeyTextMode.PREFER_CHARACTER, "")!!;
    preferred.key_ticket = {1, 1};
    check(!history.dispatch_outcome(&value, preferred, true)!!.handled, "Character-preferred keys bypass word shortcuts");
    history.clear(); value = e::buffer("one two")!!; value.revision = ulong::max;
    before = value;
    check(@fault_is(history.command(&value, e::Command.DELETE_WORD_LEFT), e::REVISION_EXHAUSTED), "Revision exhaustion rejects word deletion");
    check(value.value()!! == before.value()!! && value.selection()!!.caret == before.selection()!!.caret && !history.count, "Rejected word edit preserves content, selection and history atomically");
    (void)value.select(0, 0)!!;
    check(!value.command(e::Command.WORD_LEFT)!!.changed(), "Word movement at start is no-op");
    (void)value.command(e::Command.END)!!;
    check(!value.command(e::Command.WORD_RIGHT)!!.changed(), "Word movement at end is no-op");
    value = e::buffer()!!;
    check(!value.command(e::Command.WORD_LEFT)!!.changed() && !value.command(e::Command.WORD_RIGHT)!!.changed() &&
        !value.command(e::Command.DELETE_WORD_LEFT)!!.changed() && !value.command(e::Command.DELETE_WORD_RIGHT)!!.changed(), "Empty word operations remain no-ops");
    io::printn("Editor word checks passed: Unicode/grapheme class movement, Ctrl/Shift dispatch, deletion, undo/redo and atomic failures");
}
