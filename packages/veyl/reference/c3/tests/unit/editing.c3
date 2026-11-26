module editing_checks;
import text::editing, std::io, libc;
alias e = module text::editing;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("EDIT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void run()
{
    e::Buffer value = e::buffer("Aé😀Z")!!;
    check(value.value()!! == "Aé😀Z" && value.selection()!!.caret == 8, "Initial text copied with byte-index selection");
    ulong revision = value.revision;
    (void)value.command(e::Command.LEFT)!!;
    check(value.selection()!!.caret == 7 && value.revision == revision, "Navigation preserves content revision");
    (void)value.command(e::Command.LEFT, true)!!;
    check(value.range()!!.start == 3 && value.range()!!.end == 7 && value.selection()!!.anchor == 7, "Shift extends a directional scalar selection");
    (void)value.replace("中")!!;
    check(value.value()!! == "Aé中Z" && value.selection()!!.caret == 6, "Replace entire supplementary scalar with another encoded scalar");
    (void)value.command(e::Command.BACKSPACE)!!;
    check(value.value()!! == "AéZ" && value.selection()!!.caret == 3, "Backspace removes complete scalar");
    (void)value.command(e::Command.DELETE)!!;
    check(value.value()!! == "Aé", "Forward delete respects caret");
    check(@fault_is(value.select(2, 2), e::INVALID_SELECTION), "Cannot place caret inside UTF8 encoding");
    e::Buffer before = value;
    char[2] invalid = {0xc0, 0x80};
    check(@fault_is(value.replace((String)invalid[..]), e::INVALID_TEXT), "Malformed insertion rejects");
    check(@fault_is(value.replace("a b"), e::INVALID_TEXT), "Unicode line separator rejects in single-line model");
    check(value.value()!! == before.value()!! && value.revision == before.revision && value.selection()!!.caret == before.selection()!!.caret,
        "Rejected edit preserves text/revision/selection");
    value = e::buffer("abcdef")!!;
    String borrowed = value.value()!!;
    (void)value.select(1, 3)!!;
    (void)value.replace(borrowed)!!;
    check(value.value()!! == "aabcdefdef", "Aliased insertion snapshots bytes before shifting tail");
    e::Buffer copied = value;
    (void)copied.command(e::Command.SELECT_ALL)!!;
    (void)copied.replace("copy")!!;
    check(value.value()!! == "aabcdefdef" && copied.value()!! == "copy", "Value copy has independent text state");
    char[e::LIMIT] full;
    foreach (&c : full) *c = 'x';
    value = e::buffer((String)full[..])!!;
    before = value;
    check(@fault_is(value.replace("a"), e::CAPACITY) && value.length == e::LIMIT && value.revision == before.revision, "Capacity failure is atomic");
    value = e::buffer("end")!!;
    value.revision = ulong::max;
    check(@fault_is(value.command(e::Command.BACKSPACE), e::REVISION_EXHAUSTED) && value.value()!! == "end" && value.selection()!!.caret == 3,
        "Deletion failure cannot publish candidate selection");
    (void)value.select(0, 3)!!;
    e::Change same = value.replace("end")!!;
    check(!same.text_changed && same.selection_changed && value.revision == ulong::max, "Identical replacement changes selection without advancing revision");
    (void)value.command(e::Command.HOME)!!;
    check(!value.command(e::Command.BACKSPACE)!!.changed(), "Backspace at start is a no-op");
    value.length = e::LIMIT + 1;
    check(@fault_is(value.value(), e::INVALID_BUFFER), "Forged buffer length rejects before slice access");
    e::History* history = mem::new(e::History);
    defer mem::free(history);
    value = e::buffer("a")!!;
    check(!history.undo(&value)!!.changed(), "Empty history undo is a no-op");
    (void)history.replace(&value, "b")!!;
    (void)history.replace(&value, "c")!!;
    revision = value.revision;
    (void)history.undo(&value)!!;
    check(value.value()!! == "ab" && value.revision == revision + 1, "Undo restores previous text with a new revision");
    (void)history.redo(&value)!!;
    check(value.value()!! == "abc" && value.revision == revision + 2, "Redo restores recorded text with monotonic revision");
    (void)history.undo(&value)!!;
    (void)history.replace(&value, "x")!!;
    check(value.value()!! == "abx" && !history.redo(&value)!!.changed(), "New edit replaces redo branch");
    (void)value.select(0, 2)!!;
    (void)history.replace(&value, "q")!!;
    (void)history.undo(&value)!!;
    check(value.value()!! == "abx" && value.selection()!!.anchor == 0 && value.selection()!!.caret == 2, "Undo restores pre-edit directional selection");
    before = value;
    check(@fault_is(history.replace(&value, (String)invalid[..]), e::INVALID_TEXT) && value.value()!! == before.value()!!,
        "Invalid edit cannot alter history or buffer");
    (void)value.replace("outside")!!;
    check(@fault_is(history.undo(&value), e::HISTORY_DIVERGED), "History cannot overwrite an untracked content edit");
    history.clear(); value = e::buffer()!!;
    for (uint i = 0; i < 20; i++) (void)history.replace(&value, "x")!!;
    uint undos = 0;
    while (history.undo(&value)!!.changed()) undos++;
    check(undos == e::HISTORY_LIMIT - 1 && value.length == 5, "Bounded history evicts oldest snapshots deterministically");
    history.count = e::HISTORY_LIMIT + 1;
    check(@fault_is(history.undo(&value), e::INVALID_HISTORY), "Forged history count rejects before array access");
    history.clear();
    value = e::buffer("áb")!!;
    check(@fault_is(value.select(1, 1), e::INVALID_SELECTION), "Caret cannot split base and combining accent");
    (void)value.command(e::Command.HOME)!!;
    (void)value.command(e::Command.RIGHT)!!;
    check(value.selection()!!.caret == 3, "Right moves across whole combining cluster");
    (void)value.command(e::Command.BACKSPACE)!!;
    check(value.value()!! == "b", "Backspace deletes base and accent together");
    value = e::buffer("👨‍👩‍👧‍👦")!!;
    check(value.snap(4, false)!! == 0 && value.snap(4, true)!! == value.length, "Native scalar hits snap to complete family cluster");
    (void)value.command(e::Command.BACKSPACE)!!;
    check(!value.length, "Joined emoji family deletes as one grapheme");
    value = e::buffer("🇺🇸🇨🇦")!!;
    (void)value.command(e::Command.LEFT)!!;
    check(value.selection()!!.caret == 8, "Flag pairs form separate editing units");
    (void)value.command(e::Command.BACKSPACE)!!;
    check(value.value()!! == "🇨🇦", "Deleting a flag retains the adjacent flag");
    value = e::buffer("́")!!;
    (void)value.select(0, 0)!!;
    (void)value.replace("a")!!;
    check(value.value()!! == "á" && value.selection()!!.caret == 3, "Insertion that merges a trailing mark snaps caret before publication");
    value = e::buffer("👨👩")!!;
    (void)value.select(4, 4)!!;
    (void)history.replace(&value, "‍")!!;
    check(value.value()!! == "👨‍👩" && value.selection()!!.caret == 11, "Inserted ZWJ merges neighboring emoji and relocates caret");
    (void)history.undo(&value)!!;
    check(value.value()!! == "👨👩" && value.selection()!!.caret == 4, "Undo restores pre-merge cluster boundary");
    value = e::buffer("क्ष")!!;
    (void)value.command(e::Command.BACKSPACE)!!;
    check(!value.length, "Indic consonant/linker sequence deletes as one extended cluster");
    io::printn("UTF8 editing checks passed: grapheme selections/navigation/delete, merged insertion, aliasing, atomic failures, bounded undo/redo and divergence");
}
