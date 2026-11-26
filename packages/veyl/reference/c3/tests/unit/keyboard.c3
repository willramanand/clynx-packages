module keyboard_checks;
import input, input::keyboard, input::keystroke, platform, std::core::mem, std::io, libc;
alias kb = module input::keyboard;
alias ks = module input::keystroke;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("KEYBOARD MAPPER CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn kb::Entry entry(input::Key key, String plain, String shifted, bool dead = false) =>
    {.key = key, .plain = kb::label(plain)!!, .shifted = kb::label(shifted)!!, .plain_dead = dead};
fn void mapping()
{
    kb::Snapshot* us = mem::new(kb::Snapshot); defer mem::free(us);
    kb::Entry[4] entries = {
        entry(input::Key.DIGIT_2, "2", "@"), entry(input::Key.DIGIT_4, "4", "$"),
        entry(input::Key.OEM_3, "`", "~", true), entry(input::Key.ABNT_C1, "/", "?")
    };
    kb::snapshot("00000409", entries[..], us)!!;
    entries[0].plain.storage[0] = 'z';
    ks::Keystroke target = ks::parse("ctrl-@")!!;
    kb::Mapped mapped = us.map(&target)!!;
    check(mapped.key.value()!! == "@" && mapped.modifiers == input::CONTROL && mapped.display_key.value()!! == "2" &&
        mapped.display_modifiers == (input::CONTROL | input::SHIFT) && mapped.native.key == input::Key.DIGIT_2 && !mapped.physical,
        "Copied current-layout shifted label preserves native and display identities");
    target = ks::parse("ctrl-shift-4")!!; mapped = us.map(&target)!!;
    check(mapped.key.value()!! == "$" && mapped.modifiers == input::CONTROL && mapped.display_key.value()!! == "4", "Explicit Shift folds into current candidate label");
    target = ks::parse("ctrl-shift-$")!!; mapped = us.map(&target)!!;
    check(mapped.key.value()!! == "$" && mapped.display_modifiers == (input::CONTROL | input::SHIFT), "Shift and shifted spelling do not double-apply Shift");
    target = ks::parse("ctrl-A")!!; mapped = us.map(&target)!!;
    check(mapped.key.value()!! == "a" && mapped.modifiers == (input::CONTROL | input::SHIFT) && mapped.native.key == input::Key.A,
        "Letters keep Shift as modifier rather than assuming character translation");
    target = ks::parse("shift-oem3")!!; mapped = us.map(&target)!!;
    check(mapped.physical && mapped.native.key == input::Key.OEM_3 && mapped.modifiers == input::SHIFT,
        "Explicit typed OEM slot remains a physical named binding");
    kb::Snapshot* french = mem::new(kb::Snapshot); defer mem::free(french);
    kb::Entry[2] other = {entry(input::Key.DIGIT_2, "é", "2"), entry(input::Key.OEM_3, "²", "😀")};
    kb::snapshot("0000040c", other[..], french)!!;
    target = ks::parse("ctrl-2")!!; mapped = french.map(&target)!!;
    check(mapped.key.value()!! == "2" && mapped.display_key.value()!! == "é" && mapped.native.modifiers == (input::CONTROL | input::SHIFT),
        "Logical digit uses shifted French candidate instead of US digit assumption");
    target = ks::parse("ctrl-@")!!; mapped = french.map(&target)!!;
    check(!mapped.has_native && mapped.key.value()!! == "@", "Absent logical character is preserved without fabricated US slot");
    mapped = french.map(&target, kb::Policy.US_EQUIVALENTS)!!;
    check(mapped.key.value()!! == "2" && mapped.native.key == input::Key.DIGIT_2 && mapped.display_key.value()!! == "é",
        "Explicit US-equivalent policy maps reference position through current layout");
    target = ks::parse("ctrl-é")!!; mapped = french.map(&target, kb::Policy.US_EQUIVALENTS)!!;
    check(!mapped.has_native && mapped.key.value()!! == "é", "US-equivalent mode does not implicitly fall back to current character lookup");
    target = ks::parse("😀")!!; mapped = french.map(&target)!!;
    check(mapped.key.value()!! == "😀" && mapped.display_modifiers == input::SHIFT, "Supplementary Unicode label remains copied intact");
    target = ks::parse("shift-abntc1")!!; mapped = us.map(&target)!!;
    check(mapped.physical && mapped.native.key == input::Key.ABNT_C1, "Brazilian candidate has distinct typed identity");
    kb::Entry[2] duplicate_labels = {entry(input::Key.DIGIT_2, "a", "b"), entry(input::Key.DIGIT_4, "b", "b")};
    kb::snapshot("collisions", duplicate_labels[..], french)!!;
    target = ks::parse("b")!!; mapped = french.map(&target)!!;
    check(mapped.native.key == input::Key.DIGIT_4 && mapped.native.modifiers == input::SHIFT, "Later candidate and its shifted registration win label collisions");
}
fn void matching()
{
    kb::Snapshot* layout = mem::new(kb::Snapshot); defer mem::free(layout);
    kb::Entry[2] entries = {entry(input::Key.DIGIT_2, "é", "2"), entry(input::Key.OEM_3, "^", "¨", true)};
    kb::snapshot("0000040c", entries[..], layout)!!;
    ks::Keystroke target = ks::parse("ctrl-2")!!;
    input::Event event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.DIGIT_2, .modifiers = input::CONTROL | input::SHIFT};
    check(layout.matches(&target, event)!!, "Received candidate folds Shift under the same snapshot as target");
    event.modifiers = input::CONTROL;
    check(!layout.matches(&target, event)!!, "Unshifted physical digit does not match shifted logical digit");
    target = ks::parse("ctrl-é")!!;
    check(layout.matches(&target, event)!!, "Unshifted Unicode candidate matches current-layout binding");
    target = ks::parse("é")!!;
    event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.A, .modifiers = input::SHIFT,
        .key_text = input::key_text(input::KeyTextMode.PREVIEW, "é")!!, .key_ticket = {1, 1}};
    check(layout.matches(&target, event)!!, "Trusted actual character alternative matches only unmodified target");
    target = ks::parse("shift-é")!!;
    check(!layout.matches(&target, event)!!, "Modified logical target cannot use actual-character alternative");
    target = ks::parse("é")!!;
    event.key_text.mode = input::KeyTextMode.PREFER_CHARACTER;
    check(!layout.matches(&target, event)!!, "Character-preferred input bypasses mapping commands");
    event.key_text.mode = input::KeyTextMode.REPLAY; event.key_ticket = {};
    check(!layout.matches(&target, event)!!, "Owned replay cannot rematch commands");
    event.key_text.mode = input::KeyTextMode.PREVIEW;
    check(@fault_is(layout.matches(&target, event), kb::INVALID_MAPPING), "Preview without ticket rejects instead of supplying character evidence");
    event = {.kind = input::Kind.KEY_UP, .key = input::Key.DIGIT_2};
    check(!layout.matches(&target, event)!!, "Key releases never supply command evidence");
    target = ks::parse("oem3")!!; event = {.kind = input::Kind.KEY_DOWN, .key = input::Key.OEM_3};
    check(layout.matches(&target, event)!!, "Explicit physical slot matches without logical-label aliasing");
    target = ks::parse("^")!!; check(layout.matches(&target, event)!!, "Dead label is mapping metadata, not text insertion");
    event.key_text = input::key_text(input::KeyTextMode.PREFER_CHARACTER, "^")!!; event.key_ticket = {1, 2};
    check(!layout.matches(&target, event)!!, "Actual dead-key event remains character-preferred");
}
fn void modifier_matrix()
{
    // Every US reference punctuation/digit pair, under all five modifier bits.
    // This is synthetic mapping coverage, not native keyboard qualification.
    kb::Snapshot* layout = mem::new(kb::Snapshot); defer mem::free(layout);
    kb::Entry[21] entries = {
        entry(input::Key.OEM_3,"`","~"), entry(input::Key.OEM_MINUS,"-","_"), entry(input::Key.OEM_PLUS,"=","+"),
        entry(input::Key.OEM_4,"[","{"), entry(input::Key.OEM_5,"\\","|"), entry(input::Key.OEM_6,"]","}"),
        entry(input::Key.OEM_1,";",":"), entry(input::Key.OEM_7,"'","\""), entry(input::Key.OEM_COMMA,",","<"),
        entry(input::Key.OEM_PERIOD,".",">"), entry(input::Key.OEM_2,"/","?"),
        entry(input::Key.DIGIT_0,"0",")"), entry(input::Key.DIGIT_1,"1","!"), entry(input::Key.DIGIT_2,"2","@"),
        entry(input::Key.DIGIT_3,"3","#"), entry(input::Key.DIGIT_4,"4","$"), entry(input::Key.DIGIT_5,"5","%"),
        entry(input::Key.DIGIT_6,"6","^"), entry(input::Key.DIGIT_7,"7","&"), entry(input::Key.DIGIT_8,"8","*"),
        entry(input::Key.DIGIT_9,"9","(")
    };
    kb::snapshot("us-fixture", entries[..], layout)!!;
    uint cases = 0;
    foreach (&entry : entries)
    {
        for (uint bits = 0; bits < 32; bits++)
        {
            for (uint shifted = 0; shifted < 2; shifted++)
            {
                ks::Name key = shifted ? entry.shifted : entry.plain;
                ks::Keystroke target = ks::parse(key.value()!!)!!; target.modifiers = (input::Modifiers)bits;
                input::Modifiers expected = (input::Modifiers)bits | (shifted ? input::SHIFT : (input::Modifiers)0);
                kb::Mapped mapped = layout.map(&target, kb::Policy.US_EQUIVALENTS)!!;
                check(mapped.native.key == entry.key && mapped.native.modifiers == expected && mapped.display_modifiers == expected &&
                    mapped.modifiers == ((input::Modifiers)bits & ~input::SHIFT), "Every reference pair preserves native/display modifiers while folding Shift");
                input::Event event = {.kind = input::Kind.KEY_DOWN, .key = entry.key, .modifiers = expected};
                check(layout.matches(&target, event)!! && layout.matches(&target, event, kb::Policy.US_EQUIVALENTS)!!,
                    "Mapped reference pair agrees with received candidate under both explicit policies");
                event.modifiers ^= input::CONTROL;
                check(!layout.matches(&target, event)!!, "Unrelated modifier cannot be erased by Shift normalization");
                cases++;
            }
        }
    }
    check(cases == 1344, "All 21 reference key pairs across 32 modifier states executed");
}
fn void failures()
{
    kb::Snapshot* a = mem::new(kb::Snapshot); defer mem::free(a);
    kb::Snapshot* c = mem::new(kb::Snapshot); defer mem::free(c);
    kb::Entry[1] entries = {entry(input::Key.DIGIT_2, "é", "2")};
    kb::snapshot("layout", entries[..], a)!!; *c = *a;
    check(a.same(c)!!, "Full copied snapshot equality");
    c.storage[0].shifted = kb::label("@")!!;
    check(!a.same(c)!!, "Same layout ID with changed label invalidates snapshot equality");
    *c = *a; c.storage[0].plain_dead = true;
    check(!a.same(c)!!, "Dead-key metadata participates in snapshot equality");
    *c = *a; c.id = kb::label("other")!!;
    check(!a.same(c)!!, "Layout ID participates in snapshot equality");
    *c = *a; c.count = kb::LIMIT + 1;
    check(@fault_is(a.same(c), kb::INVALID_LAYOUT), "Forged count rejects before slicing");
    *c = *a; c.storage[0].plain.length = ks::KEY_LIMIT + 1;
    check(@fault_is(a.same(c), kb::INVALID_LAYOUT), "Forged label length rejects before access");
    *c = *a;
    kb::Entry[2] duplicate = {entries[0], entries[0]};
    check(@fault_is(kb::snapshot("changed", duplicate[..], c), kb::INVALID_LAYOUT) && a.same(c)!!,
        "Duplicate slot rejects atomically");
    entries[0].key = input::Key.F1;
    check(@fault_is(kb::snapshot("changed", entries[..], c), kb::INVALID_LAYOUT) && a.same(c)!!,
        "Noncandidate native slot cannot masquerade as translated character");
    check(@fault_is(kb::snapshot("", duplicate[:0], c), kb::INVALID_LAYOUT) && a.same(c)!!, "Invalid layout ID leaves output intact");
    ks::Keystroke target = ks::parse("a->text")!!;
    check(@fault_is(a.map(&target), kb::INVALID_MAPPING), "Simulation suffix cannot be silently dropped by mapper");
    target = ks::parse("a")!!; kb::Policy policy; *((uint*)&policy) = 999;
    check(@fault_is(a.map(&target, policy), kb::INVALID_MAPPING), "Unknown policy rejects in ordinary runtime branch");
    check(@fault_is(a.map(null), kb::INVALID_MAPPING), "Null target rejects before method invocation");
    check(@fault_is(kb::capture(null), kb::INVALID_LAYOUT), "Null capture output rejects before backend");
    // Portable backend is intentionally unavailable; native host capture is
    // tested separately without installing, activating or switching layouts.
    if (!platform::capabilities().key_text_preview)
    {
        check(@fault_is(kb::capture(c), kb::UNAVAILABLE) && a.same(c)!!, "Unavailable backend preserves caller output");
    }
}
fn void run()
{
    mapping(); matching(); modifier_matrix(); failures();
    io::printn("Keyboard mapper checks passed: copied snapshots, current/explicit US policy, Shift/display/collision semantics, Unicode/physical matching, character/replay gates and atomic invalid values");
}
