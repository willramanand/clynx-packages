module composition_packet_checks;
import input, std::io, std::math, libc;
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
    input::TextInput settings;
    check(settings.valid(), "Zero target explicitly disables native text input");
    settings = {{1, 2, 3}, 10, 20, 1, 18, true};
    check(settings.valid() && settings.target.equals({1, 2, 3}), "Text target uses copied typed identity and finite client caret values");
    settings.target.generation = 0;
    check(!settings.valid(), "A partial target identity cannot enable native input");
    settings.target.generation = 2; settings.x = 16384;
    check(!settings.valid(), "Candidate caret extent must stay within admitted client bounds");
    settings.x = 10; settings.height = 0;
    check(!settings.valid(), "Enabled candidate caret must have visible geometry");
    settings = {}; settings.composing = true;
    check(!settings.valid(), "Disabled input cannot retain composition authority");
    settings = {{1, 2, 3}, 10, 20, 1, 18, false};
    settings.x = (float)math::FLOAT_MAX; settings.x *= 2;
    check(!settings.valid(), "Nonfinite candidate geometry rejects before native conversion");
    io::printn("Owned composition packet checks passed: copied data, scalar cursors, bounded validation and distinct commit/end");
}
