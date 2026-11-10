module composition_packet_checks;
import input, std::io, libc;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("COMPOSITION PACKET CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void run()
{
    input::Event packet = {.kind = input::Kind.COMPOSITION_UPDATE, .composition = input::composition("a😀́", 1, 5)!!};
    check(packet.valid(), "Provisional cursor/selection offsets may be scalar boundaries inside a grapheme");
    input::Event copied = packet;
    copied.composition.storage[0] = 'b';
    check(packet.composition.value()!! == "a😀́" && copied.composition.value()!! == "b😀́", "Event copies own their composition bytes");
    check(@fault_is(input::composition("😀", 1, 1), input::INVALID_EVENT), "Cannot admit a cursor inside a UTF8 scalar");
    packet.composition.length = input::COMPOSITION_LIMIT + 1;
    check(!packet.valid() && @fault_is(packet.composition.value(), input::INVALID_EVENT), "Payload bounds checked before accessing storage");
    packet = {.kind = input::Kind.COMPOSITION_COMMIT, .composition = input::composition("", 0, 0)!!};
    check(packet.valid(), "Explicit empty commit is distinguishable from composition end");
    packet.scalar = (input::Scalar)'x';
    check(!packet.valid(), "Scalar and composition forms cannot be mixed");
    packet = {.kind = input::Kind.COMPOSITION_START, .composition = input::composition("x", 1, 1)!!};
    check(!packet.valid(), "Lifecycle-only packets cannot smuggle composition payloads");
    packet.kind = input::Kind.MOVE;
    check(!packet.valid(), "Ordinary input packets cannot carry composition payloads");
    io::printn("Owned composition packet checks passed: copied data, scalar cursors, bounded validation and distinct commit/end");
}
