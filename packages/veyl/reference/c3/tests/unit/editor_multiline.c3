// Original bounded editor policy over the same LF paragraphs as shaped text.
// GPUI's InputHandler permits application-owned editors; it supplies no widget.
module editor_multiline_checks;
import text::editing, text::composition, text::unicode, text::grapheme, input, libc, std::io;
alias e = module text::editing;
alias c = module text::composition;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("EDITOR MULTILINE CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch error = #expression) return error == expected;
    return false;
}
fn input::Event key(input::Key key, input::Modifiers modifiers = (input::Modifiers)0)
{ return {.kind = input::Kind.KEY_DOWN, .key = key, .modifiers = modifiers}; }
fn void run()
{
    check(@fault_is(e::buffer("one\ntwo"), e::INVALID_TEXT), "Default buffer preserves single-line admission");
    e::Buffer value = e::multiline_buffer("\nalpha\n\ncafe\u0301\n")!!;
    check(value.multiline && value.value()!! == "\nalpha\n\ncafe\u0301\n", "LF paragraphs preserve leading, empty and trailing physical lines");
    e::Range range = value.line_range(0)!!;
    check(!range.start && !range.end, "Leading LF has an empty physical line");
    range = value.line_range(6)!!;
    check(range.start == 1 && range.end == 6, "Separator caret belongs to previous physical line");
    range = value.line_range(7)!!;
    check(range.start == 7 && range.end == 7, "Consecutive LF has an empty physical line");
    range = value.line_range(value.length)!!;
    check(range.start == value.length && range.end == value.length, "Trailing LF has an empty final physical line");
    check(@fault_is(value.line_range(12), e::INVALID_SELECTION), "Line query rejects an interior combining grapheme boundary");
    check(@fault_is(value.line_range(value.length + 1), e::INVALID_SELECTION), "Line query rejects out-of-range offsets");

    String[7] invalid = {"\r\n", "\r", "\t", "\u0085", "\u2028", "\u2029", "\xFF"};
    foreach (sample : invalid)
    {
        e::Buffer before = value;
        check(@fault_is(value.replace(sample), e::INVALID_TEXT), "Multiline admission rejects unsupported controls and malformed UTF8");
        check(value.value()!! == before.value()!! && value.revision == before.revision && value.selection()!!.caret == before.selection()!!.caret,
            "Rejected insertion preserves buffer and selection");
    }
    value = e::multiline_buffer("first\nsecond\nthird")!!;
    (void)value.select(9, 9)!!;
    ulong revision = value.revision;
    (void)value.command(e::Command.HOME)!!;
    check(value.selection()!!.caret == 6, "Home reaches current physical line start");
    (void)value.command(e::Command.END, true)!!;
    check(value.selection()!!.anchor == 6 && value.selection()!!.caret == 12 && value.revision == revision, "Shift End extends across the current physical line only");
    (void)value.command(e::Command.DOCUMENT_HOME, true)!!;
    check(value.selection()!!.anchor == 6 && !value.selection()!!.caret, "Document Home retains directional anchor");
    (void)value.command(e::Command.DOCUMENT_END)!!;
    check(value.selection()!!.caret == value.length, "Document End reaches final line end");

    e::History* history = mem::new(e::History); defer mem::free(history);
    (void)value.select(6, 6)!!;
    (void)history.command(&value, e::Command.BACKSPACE)!!;
    check(value.value()!! == "firstsecond\nthird" && value.selection()!!.caret == 5, "Backspace joins adjacent physical lines atomically");
    (void)history.undo(&value)!!;
    check(value.value()!! == "first\nsecond\nthird" && value.multiline && value.selection()!!.caret == 6, "Undo restores newline, mode and previous caret");
    (void)history.redo(&value)!!;
    check(value.value()!! == "firstsecond\nthird", "Redo repeats line join");
    (void)history.undo(&value)!!;
    (void)value.select(5, 5)!!;
    (void)history.command(&value, e::Command.DELETE)!!;
    check(value.value()!! == "firstsecond\nthird", "Delete at line end removes one hard separator");
    (void)history.undo(&value)!!;
    (void)value.select(4, 14)!!;
    (void)history.replace(&value, "X\nY")!!;
    check(value.value()!! == "firsX\nYhird", "Replacement spans several physical lines");
    (void)history.undo(&value)!!;
    check(value.value()!! == "first\nsecond\nthird" && value.selection()!!.anchor == 4 && value.selection()!!.caret == 14,
        "Multiline replacement undo restores exact directional selection");

    history.clear(); value = e::multiline_buffer("one\ntwo")!!;
    (void)value.select(4, 4)!!;
    (void)value.command(e::Command.WORD_LEFT)!!;
    check(!value.selection()!!.caret, "Word movement treats LF as whitespace");
    (void)value.command(e::Command.WORD_RIGHT)!!;
    check(value.selection()!!.caret == 4, "Word forward reaches next physical line");
    check(history.dispatch_outcome(&value, key(input::Key.ENTER), true)!!.handled && value.value()!! == "one\n\ntwo", "Enter inserts exactly one LF in multiline mode");
    (void)history.undo(&value)!!;
    check(value.value()!! == "one\ntwo" && value.selection()!!.caret == 4, "Enter is one undo step");
    (void)history.dispatch_outcome(&value, key(input::Key.END, input::CONTROL | input::SHIFT), true)!!;
    check(value.selection()!!.anchor == 4 && value.selection()!!.caret == value.length, "Ctrl Shift End selects to document end");
    (void)history.dispatch_outcome(&value, key(input::Key.HOME, input::CONTROL), true)!!;
    check(!value.selection()!!.caret, "Ctrl Home reaches document start");
    e::Buffer before = value;
    check(!history.dispatch_outcome(&value, key(input::Key.ENTER), false)!!.handled && value.value()!! == before.value()!!, "Inactive editor ignores Enter");
    history.clear(); value = e::buffer("one")!!;
    check(!history.dispatch_outcome(&value, key(input::Key.ENTER), true)!!.handled && value.value()!! == "one", "Single-line Enter remains available to application actions");
    check(!history.dispatch_outcome(&value, {.kind = input::Kind.TEXT, .scalar = (input::Scalar)'\n'}, true)!!.handled, "Single-line TEXT LF remains ignored");
    check(@fault_is(history.dispatch_outcome(null, key(input::Key.ENTER), true), e::INVALID_BUFFER), "Enter rejects a null buffer in unchecked builds too");

    // LF separates combining sequences, and every logical navigation stop is
    // still admitted by the shared Unicode grapheme engine.
    history.clear(); value = e::multiline_buffer("e\u0301\n\U0001f469\u200d\U0001f4bb\n\u0301x")!!;
    String sample = value.value()!!;
    text::grapheme::Boundaries stops = text::grapheme::boundaries(sample)!!;
    foreach (offset : stops.offsets[:stops.count])
    {
        (void)value.select(offset, offset)!!;
        (void)value.command(e::Command.LEFT)!!;
        check(stops.contains(value.selection()!!.caret), "Multiline Left preserves extended grapheme boundaries");
        (void)value.select(offset, offset)!!;
        (void)value.command(e::Command.RIGHT)!!;
        check(stops.contains(value.selection()!!.caret), "Multiline Right preserves extended grapheme boundaries");
    }
    char[e::LIMIT] full;
    foreach (index, &byte : full) *byte = index % 2 ? '\n' : 'x';
    value = e::multiline_buffer((String)full[..])!!;
    before = value;
    check(@fault_is(history.replace(&value, "\n"), e::CAPACITY) && value.value()!! == before.value()!! && !history.count,
        "LF capacity exhaustion preserves current text and empty history");

    history.clear(); value = e::multiline_buffer("a\n\U0001f600b\nc")!!;
    (void)value.select(6, 7)!!;
    c::Session session;
    session.begin(&value)!!;
    session.update(&value, "pre", 1, 2)!!;
    c::Preview preview = session.preview(&value)!!;
    check(preview.multiline && preview.value()!! == "a\n\U0001f600pre\nc" && preview.selected.anchor == 7 && preview.selected.caret == 8,
        "Composition preview retains surrounding hard lines and scalar preedit selection");
    check(value.value()!! == "a\n\U0001f600b\nc" && !history.count, "Composition preview preserves committed text and history");
    (void)session.commit(&value, history, "done")!!;
    check(value.value()!! == "a\n\U0001f600done\nc" && !session.active, "Composition commits into multiline buffer through checked history");
    (void)history.undo(&value)!!;
    check(value.value()!! == "a\n\U0001f600b\nc" && value.selection()!!.anchor == 6 && value.selection()!!.caret == 7, "Undo restores multiline composition selection");
    check(text::unicode::utf16_offset(value.value()!!, 7)!! == 5 && text::unicode::utf8_offset(value.value()!!, 5)!! == 7,
        "Generic input handler UTF16 ranges include LF and supplementary scalars");

    // Borrowed replacement bytes still refer to the original copied buffer.
    history.clear(); value = e::multiline_buffer("ab\ncd")!!;
    String borrowed = value.value()!!;
    (void)value.select(0, 0)!!;
    (void)history.replace(&value, borrowed)!!;
    check(value.value()!! == "ab\ncdab\ncd", "Aliased multiline insertion stages original bytes");
    e::Buffer valid = value;
    value.multiline = false;
    check(@fault_is(value.value(), e::INVALID_BUFFER), "Single-line validation rejects LF even when caller tampers with mode");
    value = valid;
    history.clear(); value = e::multiline_buffer("plain")!!;
    (void)history.replace(&value, "x")!!;
    value.multiline = false;
    check(@fault_is(history.undo(&value), e::HISTORY_DIVERGED), "History detects mode changes even without any LF");
    history.clear(); value = e::multiline_buffer("x\ny")!!; value.revision = ulong::max;
    before = value;
    check(@fault_is(history.replace(&value, "\n"), e::REVISION_EXHAUSTED) && value.value()!! == before.value()!! && !history.count, "Exhausted revision preserves multiline edit and history atomically");
    io::printn("Editor multiline checks passed: LF admission, physical/document edges, cross-line edits/history, Enter, composition and UTF16");
}
