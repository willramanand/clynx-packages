module chord_checks;
import input, input::bindings, gpui::action, std::io, libc;
alias b = module input::bindings;
const A = (action::Id)1;
const B = (action::Id)2;
const C = (action::Id)3;
const K = (b::Stroke){input::Key.K, input::CONTROL};
const S = (b::Stroke){input::Key.C, input::CONTROL};
const D = (b::Stroke){input::Key.D, input::CONTROL};
const F = (b::Stroke){input::Key.F, input::CONTROL};
const X = (b::Stroke){input::Key.X, input::CONTROL};
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("CHORD CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn bool command(b::Resolution result, uint index, action::Id expected, uint length)
{
    return index < result.count && result.storage[index].kind == b::DeliveryKind.COMMAND &&
        result.storage[index].command.action == expected && result.storage[index].command.keys.count == length;
}
fn bool replay(b::Resolution result, uint index, b::Stroke expected)
{
    return index < result.count && result.storage[index].kind == b::DeliveryKind.REPLAY && result.storage[index].stroke.equals(expected);
}
fn void maps()
{
    b::Keymap map;
    b::Stroke[4] keys = {K, S, D, F};
    (void)map.bind(K, A)!!;
    (void)map.bind_sequence(keys[:2], B)!!;
    (void)map.bind_sequence(keys[..], C)!!;
    b::Sequence seq = b::sequence(keys[:2])!!;
    b::Prefix found = map.prefix(seq)!!;
    check(found.consumed && found.pending && found.exact.action == B && map.match_sequence(seq)!!.action == B && map.match(K)!!.action == A,
        "Exact and longer-prefix matches coexist; legacy single-key lookup stays exact");
    ulong revision = map.revision;
    check(!map.bind_sequence(keys[:2], B)!! && map.revision == revision && map.count == 3, "Identical sequence registration is a no-op");
    check(map.bind_sequence(keys[:2], C)!! && map.count == 3 && map.revision == revision + 1, "Sequence replacement is one atomic revision");
    keys[1] = X;
    check(map.match_sequence(seq)!!.action == C, "Binding admission copies caller strokes");
    keys[1] = S;
    check(map.unbind_sequence(keys[:2])!! && !map.match_sequence(seq)!!.consumed && map.match(K)!!.action == A,
        "Removing an exact sequence preserves its shorter and longer neighbors");
    revision = map.revision;
    check(!map.unbind_sequence(keys[:2])!! && map.revision == revision, "Absent sequence removal preserves revision");
    b::Stroke[5] too_long = {K, S, D, F, X};
    check(@fault_is(map.bind_sequence(too_long[..], A), b::INVALID_BINDING) && map.revision == revision, "Sequence capacity rejects before map mutation");
    check(@fault_is(b::sequence({}), b::INVALID_BINDING), "Empty sequence rejects");
    seq.count = b::SEQUENCE_LIMIT + 1;
    check(@fault_is(map.prefix(seq), b::INVALID_BINDING), "Forged sequence count rejects before indexing");
    map.entries[1].sequence.count = 0;
    check(@fault_is(map.match(K), b::INVALID_MAP), "Invalid stored sequence rejects map use");
}
fn void deadlines_and_fallbacks()
{
    b::Keymap map;
    b::Stroke[4] keys = {K, S, D, F};
    (void)map.bind(K, A)!!;
    (void)map.bind_sequence(keys[:2], B)!!;
    (void)map.bind_sequence(keys[..], C)!!;
    b::Resolver r = b::resolver(10)!!;
    check(r.wait_ms(0)!! == uint::max, "Empty resolver permits indefinite native wait");
    b::Resolution out = r.step(&map, K, {}, 0)!!;
    check(out.pending && !out.count && r.deadline == 10, "Ambiguous first key waits without dispatching its exact action");
    check(r.wait_ms(0)!! == 10 && r.wait_ms(7)!! == 3 && r.wait_ms(10)!! == 0 && r.last_time == 0,
        "Native wait interval shrinks to deadline without mutating resolver time");
    out = r.expire(&map, {}, 9)!!;
    check(out.pending && !out.count, "Deadline is not early");
    out = r.expire(&map, {}, 10)!!;
    check(!out.pending && out.count == 1 && command(out, 0, A, 1), "Exact deadline dispatches the short fallback once");
    check(!r.expire(&map, {}, 10)!!.count, "Repeated expiry cannot duplicate a command");
    (void)r.step(&map, K, {}, 20)!!;
    (void)r.step(&map, S, {}, 21)!!;
    (void)r.step(&map, D, {}, 22)!!;
    out = r.step(&map, X, {}, 23)!!;
    check(!out.pending && out.count == 3 && command(out, 0, B, 2) && replay(out, 1, D) && replay(out, 2, X),
        "Mismatch emits the longest exact fallback, buffered suffix, then fresh unmatched input");
    (void)r.step(&map, K, {}, 30)!!;
    (void)r.step(&map, S, {}, 31)!!;
    (void)r.step(&map, D, {}, 32)!!;
    out = r.expire(&map, {}, 42)!!;
    check(out.count == 2 && command(out, 0, B, 2) && replay(out, 1, D), "Expiry replays only the suffix after the fallback");
    (void)r.step(&map, K, {}, 50)!!;
    (void)r.step(&map, S, {}, 51)!!;
    (void)r.step(&map, D, {}, 52)!!;
    out = r.step(&map, F, {}, 53)!!;
    check(out.count == 1 && command(out, 0, C, 4) && !out.pending, "Maximum-length successful chord replaces all shorter fallbacks");
    (void)map.unbind(K)!!; (void)map.unbind_sequence(keys[:2])!!;
    b::Stroke f5 = {input::Key.F5, (input::Modifiers)0};
    (void)map.bind(f5, A)!!;
    (void)r.step(&map, K, {}, 60)!!;
    (void)r.step(&map, S, {}, 61)!!;
    out = r.step(&map, f5, {}, 62)!!;
    check(out.count == 3 && replay(out, 0, K) && replay(out, 1, S) && command(out, 2, A, 1),
        "No-fallback mismatch replays the old prefix in order before a new shortcut action");
    (void)r.step(&map, K, {}, 70)!!;
    out = r.expire(&map, {}, 80)!!;
    check(out.count == 1 && replay(out, 0, K), "Unmatched prefix expiry returns input without inventing an action");
    (void)r.step(&map, K, {}, 90)!!;
    out = r.step(&map, f5, {}, 100)!!;
    check(out.count == 2 && replay(out, 0, K) && command(out, 1, A, 1), "An input at deadline follows expiry deliveries");
}
fn void scopes_and_copies()
{
    b::Keymap map;
    b::Stroke[2] global_keys = {K, S};
    b::Stroke[2] local_keys = {K, D};
    b::Context[2] contexts = {(b::Context)1, (b::Context)2};
    (void)map.bind(K, A)!!;
    (void)map.bind_sequence(global_keys[..], B)!!;
    (void)map.bind_sequence(local_keys[..], C, contexts[1])!!;
    b::Resolver r = b::resolver()!!;
    check(r.step(&map, K, contexts[..], 0)!!.pending && r.scope == contexts[1], "Closest matching scope owns the prefix");
    b::Resolution out = r.step(&map, S, contexts[..], 1)!!;
    check(out.count == 2 && replay(out, 0, K) && replay(out, 1, S), "A pending local chord cannot complete an ancestor/global chord");
    (void)r.step(&map, K, contexts[..], 2)!!;
    b::Resolver copied = r;
    out = r.step(&map, D, contexts[..], 3)!!;
    check(command(out, 0, C, 2) && copied.buffered.count == 1, "Copied resolvers have independent pending values");
    out = copied.step(&map, D, contexts[:1], 4)!!;
    check(out.cancelled && out.count == 1 && replay(out, 0, D), "Context change discards the old prefix before processing current input");
    (void)r.step(&map, K, contexts[..], 5)!!;
    b::Keymap replaced = map;
    replaced.entries[0].action = B; // Same revision, different copied contents.
    out = r.step(&replaced, D, contexts[..], 6)!!;
    check(out.cancelled && out.count == 1 && replay(out, 0, D), "Exact map snapshot comparison catches same-revision replacement");
    (void)r.step(&map, K, contexts[..], 7)!!;
    check(r.cancel() && !r.cancel() && !r.buffered.count, "Explicit cancellation is idempotent and dispatches nothing");
    (void)r.step(&map, K, {}, 8)!!;
    (void)map.bind(K, B)!!;
    out = r.expire(&map, {}, 2000)!!;
    check(out.cancelled && !out.count && !out.pending, "Map replacement at expiry cancels the old fallback before timeout dispatch");
}
fn void repeats_and_failures()
{
    b::Keymap map;
    b::Stroke[2] keys = {K, S};
    b::Stroke f5 = {input::Key.F5, (input::Modifiers)0};
    b::Stroke f6 = {input::Key.F6, (input::Modifiers)0};
    (void)map.bind_sequence(keys[..], A)!!;
    (void)map.bind(f5, B)!!;
    (void)map.bind(f6, C, (b::Context)0, true)!!;
    b::Resolver r = b::resolver(10)!!;
    (void)r.step(&map, K, {}, 0)!!;
    b::Resolution out = r.step(&map, S, {}, 9, true)!!;
    check(out.pending && !out.count && r.buffered.count == 1 && r.deadline == 10, "Repeat cannot advance or extend a pending chord");
    out = r.expire(&map, {}, 10)!!;
    check(out.count == 1 && replay(out, 0, K), "Repeated keys cannot keep a prefix alive past deadline");
    check(!r.step(&map, f5, {}, 11, true)!!.count, "Nonrepeatable exact shortcut consumes repeats without action");
    out = r.step(&map, f6, {}, 12, true)!!;
    check(command(out, 0, C, 1) && out.storage[0].command.repeat, "Repeatable exact shortcut preserves repeat metadata");
    out = r.step(&map, K, {}, 13, true)!!;
    check(!out.count && !out.pending, "Repeating a prefix alone cannot start a new pending chord");
    out = r.step(&map, X, {}, 14, true)!!;
    check(replay(out, 0, X) && out.storage[0].repeat, "Unmatched repeat is returned intact");
    (void)r.step(&map, K, {}, 20)!!;
    ulong deadline = r.deadline;
    check(@fault_is(r.expire(&map, {}, 19), b::INVALID_CLOCK) && r.deadline == deadline && r.last_time == 20, "Backward clock rejects atomically");
    check(@fault_is(r.wait_ms(19), b::INVALID_CLOCK), "Wait query uses the same monotonic-clock contract");
    check(@fault_is(r.step(&map, {input::Key.NONE, (input::Modifiers)0}, {}, 21), b::INVALID_BINDING) && r.last_time == 20,
        "Invalid stroke leaves pending input/time unchanged");
    check(@fault_is(r.expire(null, {}, 21), b::INVALID_MAP) && r.buffered.count == 1, "Null map rejects without clearing pending authority");
    b::Context[1] invalid_context = {(b::Context)0};
    check(@fault_is(r.expire(&map, invalid_context[..], 21), b::INVALID_BINDING) && r.last_time == 20, "Invalid contexts reject atomically");
    b::Keymap bad = map; bad.count = b::LIMIT + 1;
    check(@fault_is(r.expire(&bad, {}, 21), b::INVALID_MAP) && r.deadline == deadline, "Malformed map rejects before snapshot/index access");
    r = b::resolver(10)!!;
    check(@fault_is(r.step(&map, K, {}, ulong::max - 5), b::DEADLINE_EXHAUSTED) && !r.clock_started && !r.buffered.count,
        "Deadline arithmetic overflow preserves all resolver state");
    check(@fault_is(b::resolver(0), b::INVALID_RESOLVER) && @fault_is(b::resolver(60001), b::INVALID_RESOLVER), "Timeout policy validates explicitly");
    r = b::resolver()!!; r.buffered.count = b::SEQUENCE_LIMIT + 1;
    check(@fault_is(r.step(&map, K, {}, 0), b::INVALID_RESOLVER), "Forged resolver count rejects before indexing");
    r = b::resolver()!!;
    (void)r.step(&map, K, {}, 0)!!;
    r.scope = (b::Context)99;
    check(@fault_is(r.expire(&map, {}, 1), b::INVALID_RESOLVER), "Forged pending scope absent from its context path rejects");
}
fn void run()
{
    maps(); deadlines_and_fallbacks(); scopes_and_copies(); repeats_and_failures();
    io::printn("Chord resolver checks passed: copied sequences, scope-pinned prefixes, ambiguous fallback/ordered replay, deadlines, repeats, snapshot cancellation and atomic malformed/clock failures");
}
