module clipboard_checks;
import platform, platform::clipboard, text::editing, input, std::io, libc;
alias e = module text::editing;
char[clipboard::LIMIT] data;
sz length;
uint reads, writes;
bool fail_read, fail_write;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("CLIPBOARD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void reset()
{
    length = 0; reads = 0; writes = 0; fail_read = false; fail_write = false;
}
fn sz? fake_read(char[] output)
{
    reads++;
    if (fail_read) return clipboard::UNAVAILABLE~;
    if (length > output.len) return clipboard::CAPACITY~;
    foreach (index, c : data[:length]) output[index] = c;
    return length;
}
fn void? fake_write(String value)
{
    writes++;
    if (fail_write) return clipboard::UNAVAILABLE~;
    if (value.len > data.len) return clipboard::CAPACITY~;
    foreach (index, c : value) data[index] = c;
    length = value.len;
}
fn clipboard::Service service() => {&fake_read, &fake_write, platform::thread_id()};
fn void run()
{
    reset();
    e::History* history = mem::new(e::History);
    defer mem::free(history);
    e::Buffer value = e::buffer("Aé😀Z")!!;
    (void)value.select(1, 7)!!;
    clipboard::Service host = service();
    check(!history.clipboard(&value, input::Key.C, host)!!.changed() && (String)data[:length] == "é😀" && history.count == 0,
        "Copy sends exactly selected encoded bytes without model/history mutation");
    (void)history.clipboard(&value, input::Key.X, host)!!;
    check(value.value()!! == "AZ" && (String)data[:length] == "é😀", "Cut copies before committing model deletion");
    (void)history.undo(&value)!!;
    check(value.value()!! == "Aé😀Z" && value.selection()!!.anchor == 1 && value.selection()!!.caret == 7, "Cut participates in undo/selection history");
    e::Buffer before = value;
    uint cursor = history.cursor;
    fail_write = true;
    check(@fault_is(history.clipboard(&value, input::Key.X, host), clipboard::UNAVAILABLE) &&
        value.value()!! == before.value()!! && value.revision == before.revision && history.cursor == cursor,
        "Failed copy cannot delete text or advance history");
    fail_write = false; fail_read = true;
    check(@fault_is(history.clipboard(&value, input::Key.V, host), clipboard::UNAVAILABLE) && value.value()!! == before.value()!!,
        "Failed paste read leaves model unchanged");
    fail_read = false;
    fake_write("café 🌍")!!;
    (void)history.clipboard(&value, input::Key.V, host)!!;
    check(value.value()!! == "Acafé 🌍Z", "Paste replaces the directional selection with strict UTF8");
    (void)history.undo(&value)!!;
    fake_write("a\nb")!!;
    check(@fault_is(history.clipboard(&value, input::Key.V, host), e::INVALID_TEXT) && value.value()!! == before.value()!!,
        "Single-line paste rejects multiline clipboard text without mutation");
    uint count = writes;
    host.thread++;
    check(@fault_is(host.write("wrong thread"), clipboard::WRONG_THREAD) && writes == count, "Service thread check runs before callback");
    host = service();
    (void)value.select(0, 0)!!;
    check(!history.clipboard(&value, input::Key.X, host)!!.changed() && writes == count, "Empty selection does not change clipboard");
    reset();
    io::printn("Clipboard model checks passed with fake service only: exact copy, cut admission, paste/undo, failure rollback, thread/focus-independent value boundaries");
}
