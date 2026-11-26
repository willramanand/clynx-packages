module font_file_checks;
import text @public, ownership, font_fixture, std::io, libc;
fn void check(bool value,String message)
{ if (!value) { io::eprintfn("FONT FILE V129 CHECK FAILED: %s",message); libc::exit(1); } }
macro bool @fault_is(#expression,fault expected)
{ if (catch err=#expression) return err == expected; return false; }
fn void run()
{
    text::FontRegistry registry; registry.init()!!;
    text::FontFile file=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    check(file.family_count()!! == 1,"Original single-family fixture admitted through selected provider");
    char[128] family;
    check(file.copy_family(0,family[..])!! == 16 && (String)family[:16] == "GPUI-C3-TestFont","Family enumeration copies selected provider name");
    char[1] short_buffer={'!'};
    check(@fault_is(file.copy_family(0,short_buffer[..]),text::TEXT_FULL) && short_buffer[0] == '!',"Short output remains untouched");
    check(@fault_is(file.copy_family(1,family[..]),text::INVALID_TEXT),"Invalid family index rejects");
    check(@fault_is(file.select("Missing family"),text::INVALID_TEXT),"Custom primary lookup rejects missing family");
    text::Font selected=file.select("GPUI-C3-TestFont",700)!!;
    check(selected.canonical()!!.weight == 700,"Borrowed selected source validates while file owner lives");
    text::FontRegistry moved=registry;
    check(@fault_is(moved.close(),text::FONT_REGISTRY_MOVED),"Moved address-stable font registry rejects");
    uint original_thread=registry.thread; registry.thread++;
    check(@fault_is(file.family_count(),text::WRONG_THREAD) && @fault_is(selected.canonical(),text::WRONG_THREAD),"Runtime thread rejection covers owners and borrowed sources");
    registry.thread=original_thread;
    check(@fault_is(registry.close(),ownership::OWNERS_REMAIN),"Registry cannot close with live font owners");
    text::FontFile alias_copy=file;
    text::FontFile independent=file.clone()!!;
    text::WeakFontFile weak=file.downgrade()!!;
    file.release()!!;
    check(@fault_is(alias_copy.family_count(),ownership::STALE_HANDLE) && selected.canonical()!!.length == 16,"Assignment aliases retired lease; independent clone keeps borrowed selector alive");
    text::FontFile upgraded=weak.upgrade()!!;
    text::FontFile taken=upgraded.take();
    check(@fault_is(upgraded.family_count(),ownership::STALE_HANDLE) && taken.family_count()!! == 1,"Explicit take clears its source");
    taken.release()!!;
    independent.release()!!;
    check(@fault_is(weak.upgrade(),ownership::STALE_HANDLE) && @fault_is(selected.canonical(),ownership::STALE_HANDLE),"Final retirement rejects weak and borrowed selector without implicit retention");
    text::FontFile replacement=text::font_bytes(&registry,font_fixture::NARROW[..])!!;
    check(@fault_is(selected.canonical(),ownership::STALE_HANDLE),"Slot reuse does not revive old source identity");
    text::Font fresh=replacement.select("GPUI-C3-TestFont")!!;
    check(!text::same_font(fresh,selected),"Font cache identity includes source generation");
    char[3] malformed={'b','a','d'};
    check(@fault_is(text::font_bytes(&registry,malformed[..]),text::INVALID_FONT_FILE) && replacement.family_count()!! == 1,"Bad bytes preserve existing resource");
    check(@fault_is(text::font_bytes(&registry,malformed[:0]),text::INVALID_FONT_FILE),"Empty font bytes reject before provider work");
    char[] oversized=mem::new_array(char,text::MAX_FONT_BYTES+1);
    check(@fault_is(text::font_bytes(&registry,oversized),text::INVALID_FONT_FILE),"Byte bound rejects before native parsing");
    mem::free(oversized);
    text::FontFile[255] clones;
    foreach (&copy : clones) *copy=replacement.clone()!!;
    check(@fault_is(text::font_bytes(&registry,font_fixture::NARROW[..]),ownership::CAPACITY),"Lease publication failure cleans candidate and preserves current registry");
    foreach (&copy : clones) copy.release()!!;
    replacement.release()!!;
    text::FontFile borrowed=text::font_static_bytes(&registry,font_fixture::NARROW[..])!!;
    check(borrowed.family_count()!! == 1 && borrowed.select("GPUI-C3-TestFont")!!.length == 16,"Static embedded bytes load through the selected provider");
    check(@fault_is(text::font_static_bytes(&registry,malformed[:0]),text::INVALID_FONT_FILE),"Empty static bytes reject before provider work");
    borrowed.release()!!;
    registry.close()!!;
    check(@fault_is(fresh.canonical(),text::FONT_REGISTRY_CLOSED),"Closed registry remains a checked tombstone while storage lives");
    io::printn("Font file V129 checks passed: provider family copies, explicit clone/take/weak retirement, source epochs, registry/lease guards and failed-publication cleanup");
}
