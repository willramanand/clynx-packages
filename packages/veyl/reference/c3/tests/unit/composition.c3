module composition_checks;
import text::composition, text::editing, std::io, libc;
alias c = module text::composition;
alias e = module text::editing;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("COMPOSITION CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void run()
{
    e::History* history = mem::new(e::History);
    defer mem::free(history);
    e::Buffer value = e::buffer("before SELECT after")!!;
    (void)value.select(13, 7)!!;
    e::Buffer original = value;
    c::Session session;
    check(@fault_is(session.preview(&value), c::INACTIVE), "Inactive sessions cannot produce provisional text");
    session.begin(&value)!!;
    check(@fault_is(session.begin(&value), c::ALREADY_ACTIVE), "Starting twice cannot silently replace the captured target");
    session.update(&value, "ni", 2, 2)!!;
    session.update(&value, "に", 3, 3)!!;
    c::Preview preview = session.preview(&value)!!;
    check(preview.value()!! == "before に after" && preview.marked.start == 7 && preview.marked.end == 10 && preview.selected.caret == 10,
        "Preedit replaces the captured directional selection only in presentation data");
    check(value.value()!! == original.value()!! && value.revision == original.revision && value.selection()!!.anchor == 13 && !history.count,
        "Repeated preedit updates leave committed text, selection, revision and undo history untouched");
    c::Session copied = session;
    copied.update(&value, "copy", 0, 4)!!;
    check(session.preedit()!! == "に" && copied.preedit()!! == "copy", "Copied sessions own independent provisional bytes");
    session.cancel();
    check(!session.active && value.value()!! == original.value()!! && !history.count, "Cancellation discards only provisional state");

    session.begin(&value)!!;
    session.update(&value, "かな", 6, 6)!!;
    (void)session.commit(&value, history, "仮名")!!;
    check(!session.active && value.value()!! == "before 仮名 after", "Final text may differ from the last preedit and commits once");
    check(history.count == 2 && history.cursor == 1, "All composition updates produce a single undo edit");
    (void)history.undo(&value)!!;
    check(value.value()!! == original.value()!! && value.selection()!!.anchor == 13 && value.selection()!!.caret == 7,
        "Undo restores original text and directional selection");
    (void)history.redo(&value)!!;
    check(value.value()!! == "before 仮名 after", "Redo restores the finalized composition");

    history.clear(); value = e::buffer("base")!!;
    session.begin(&value)!!;
    session.update(&value, "á", 1, 1)!!;
    preview = session.preview(&value)!!;
    check(preview.selected.caret == 5 && preview.value()!! == "baseá", "Provisional caret may split a grapheme at an encoded scalar boundary");
    char[2] malformed = {0xc0, 0x80};
    check(@fault_is(session.update(&value, (String)malformed[..], 0, 0), c::INVALID_PREEDIT), "Malformed preedit rejects");
    check(@fault_is(session.update(&value, "😀", 1, 1), c::INVALID_PREEDIT), "Provisional caret cannot split a UTF8 scalar");
    check(@fault_is(session.update(&value, "a\nb", 0, 0), c::INVALID_PREEDIT), "Multiline preedit rejects before publication");
    check(session.preedit()!! == "á" && value.value()!! == "base" && !history.count, "Failed updates preserve the previous session and model");
    String aliased = session.preedit()!!;
    session.update(&value, aliased[1:2], 2, 2)!!;
    check(session.preedit()!! == "́", "Updating from an overlapping provisional slice snapshots its source");
    check(@fault_is(session.commit(&value, history, (String)malformed[..]), e::INVALID_TEXT) && session.active && !history.count,
        "Rejected final text preserves the active session and undo history");
    session.cancel();

    char[e::LIMIT] full;
    foreach (&byte : full) *byte = 'x';
    value = e::buffer((String)full[..])!!;
    session.begin(&value)!!;
    check(@fault_is(session.update(&value, "y", 1, 1), e::CAPACITY) && !session.preedit()!!.len,
        "Preedit capacity includes the surrounding committed text");
    check(@fault_is(session.commit(&value, history, "y"), e::CAPACITY) && session.active && value.length == e::LIMIT && !history.count,
        "Final capacity failure cannot consume the session or alter history");
    session.cancel();
    (void)value.command(e::Command.SELECT_ALL)!!;
    session.begin(&value)!!;
    session.update(&value, (String)full[..], e::LIMIT, e::LIMIT)!!;
    check(session.preview(&value)!!.length == e::LIMIT, "Replacing a full selection admits a full-capacity preedit");
    session.cancel();

    value = e::buffer("old")!!; value.revision = ulong::max;
    session.begin(&value)!!;
    session.update(&value, "new", 3, 3)!!;
    check(@fault_is(session.commit(&value, history, "new"), e::REVISION_EXHAUSTED) && session.active && value.value()!! == "old" && !history.count,
        "Exhausted committed revision cannot consume provisional input");
    session.cancel();
    value = e::buffer("abc")!!;
    session.begin(&value)!!;
    (void)value.select(0, 0)!!;
    check(@fault_is(session.preview(&value), c::DIVERGED) && @fault_is(session.update(&value, "x", 1, 1), c::DIVERGED) &&
        @fault_is(session.commit(&value, history, "x"), c::DIVERGED), "Selection movement invalidates the captured replacement target");
    session.cancel();
    session.begin(&value)!!;
    (void)value.replace("changed")!!;
    check(@fault_is(session.commit(&value, history, "x"), c::DIVERGED) && value.value()!! == "changedabc", "External content edits cannot be overwritten by stale final input");
    session.cancel();
    session.begin(&value)!!;
    value.revision++;
    check(@fault_is(session.preview(&value), c::DIVERGED), "Same-text revision changes also invalidate composition");
    session.cancel();

    history.clear(); value = e::buffer("a")!!;
    (void)history.replace(&value, "b")!!;
    (void)value.replace("outside")!!;
    session.begin(&value)!!;
    check(@fault_is(session.commit(&value, history, "final"), e::HISTORY_DIVERGED) && session.active && value.value()!! == "aboutside",
        "Divergent undo history rejects final input without consuming the session");
    session.cancel(); history.clear();
    value = e::buffer("👨👩")!!; (void)value.select(4, 4)!!;
    session.begin(&value)!!;
    session.update(&value, "‍", 3, 3)!!;
    (void)session.commit(&value, history, session.preedit()!!)!!;
    check(value.value()!! == "👨‍👩" && value.selection()!!.caret == 11, "Final aliased preedit uses grapheme-aware committed caret snapping");
    (void)history.undo(&value)!!;
    check(value.value()!! == "👨👩" && value.selection()!!.caret == 4, "Undo restores the pre-composition cluster boundary");
    (void)value.command(e::Command.SELECT_ALL)!!;
    session.begin(&value)!!;
    (void)session.commit(&value, history, "")!!;
    check(!value.length && !session.active, "An explicit empty final result deletes the captured selection; cancellation is separate");
    check(@fault_is(session.begin(&session.base), c::INVALID_SESSION), "An embedded snapshot cannot be used as the live model");
    io::printn("Portable composition checks passed: provisional isolation, scalar cursors, copied/aliased data, cancellation, one-step undo, divergence and atomic failure");
}
