module timeout_policy_checks;
import gpui::action, input, input::bindings, std::core::mem, std::io, libc;
alias b = module input::bindings;
const A = (gpui::action::Id)1;
const B = (gpui::action::Id)2;
const CONTROL_B = (b::Stroke){input::Key.B, input::CONTROL};
const H = (b::Stroke){input::Key.H, (input::Modifiers)0};
const J = (b::Stroke){input::Key.J, (input::Modifiers)0};
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("TIMEOUT POLICY CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn input::Event preview(input::Key key, String text) => {.kind = input::Kind.KEY_DOWN, .key = key,
    .key_text = input::key_text(input::KeyTextMode.PREVIEW, text)!!, .key_ticket = {1, 1}};
fn void run()
{
    b::Keymap* map = mem::new(b::Keymap); defer mem::free(map); map.timeout_policy = b::TimeoutPolicy.NEEDED;
    b::Resolver* resolver = mem::new(b::Resolver); defer mem::free(resolver); *resolver = b::resolver(10)!!;
    b::Stroke[3] keys = {CONTROL_B, H, J};
    (void)map.bind_sequence(keys[..], A)!!;
    input::Event control = preview(input::Key.B, ""); control.modifiers = input::CONTROL;
    check(resolver.step_event(map, control, {}, 0, true)!!.pending && !resolver.deadline_active,
        "Empty preview metadata does not imply accepted printable text");
    (void)resolver.cancel();
    check(resolver.step(map, CONTROL_B, {}, 0)!!.pending && resolver.status(0)!!.count == 1 && !resolver.status(0)!!.has_timeout &&
        resolver.wait_ms(0)!! == 0xffffffffu, "Pure needed-policy prefix waits indefinitely with explicit absent timer status");
    check(resolver.expire(map, {}, 100000)!!.pending && !resolver.deadline_active, "Elapsed wall clock cannot expire a prefix without timeout");
    check(resolver.step_event(map, preview(input::Key.H, "h"), {}, 100001, true)!!.pending && resolver.status(100001)!!.has_timeout &&
        resolver.status(100001)!!.remaining_ms == 10, "Accepting text input starts timeout on a later pending advance");
    check(resolver.step(map, H, {}, 100005, true)!!.pending && resolver.wait_ms(100005)!! == 6, "Repeat cannot extend required timeout");
    b::Resolution out = resolver.expire(map, {}, 100011)!!;
    check(!out.pending && out.count == 2 && out.storage[0].kind == b::DeliveryKind.REPLAY && out.storage[1].stroke.key == input::Key.H,
        "Required text timeout replays exact pending prefix in order");
    *resolver = b::resolver(10)!!;
    (void)map.bind(CONTROL_B, B)!!;
    check(resolver.step(map, CONTROL_B, {}, 0)!!.pending && resolver.status(0)!!.has_timeout, "Ambiguous exact fallback always needs timeout");
    check(resolver.step(map, H, {}, 9)!!.pending && resolver.wait_ms(9)!! == 10 && resolver.valid(), "Real advance resets existing timeout even without current text");
    check(@fault_is(resolver.expire(map, {}, 8), b::INVALID_CLOCK) && resolver.wait_ms(9)!! == 10, "Backward clock leaves timeout unchanged");
    out = resolver.expire(map, {}, 19)!!;
    check(out.count == 2 && out.storage[0].command.action == B && out.storage[1].stroke.key == input::Key.H, "Expired ambiguity delivers fallback before unmatched suffix");
    *map = {.timeout_policy = b::TimeoutPolicy.NEEDED}; *resolver = b::resolver(10)!!;
    b::Stroke[2] letters = {J, H}; (void)map.bind_sequence(letters[..], A)!!;
    check(resolver.step_event(map, preview(input::Key.J, "j"), {}, 0, false)!!.pending && !resolver.deadline_active,
        "Copied preview alone does not imply focused text acceptance");
    (void)resolver.cancel();
    check(resolver.step_event(map, preview(input::Key.J, "j"), {}, 1, true)!!.pending && resolver.deadline_active,
        "Same actual preview requires timer when text is accepted");
    resolver.deadline_active = false; resolver.deadline = 0; // no fallback, valid untimed prefix
    map.timeout_policy = b::TimeoutPolicy.ALWAYS;
    out = resolver.expire(map, {}, 2)!!;
    check(out.cancelled && !out.pending, "Timeout policy change retires captured pending map");
    *map = {.timeout_policy = b::TimeoutPolicy.NEEDED}; *resolver = b::resolver(10)!!;
    b::Stroke shift = {input::Key.MODIFIER_SHIFT, (input::Modifiers)0};
    b::Stroke[2] taps = {shift, shift}; (void)map.bind_sequence(taps[..], A)!!;
    check(resolver.step(map, shift, {}, 0)!!.pending && resolver.status(0)!!.has_timeout, "Lone standalone modifier pending sequence requires timeout");
    resolver.deadline_active = false; resolver.deadline = 0;
    check(!resolver.valid(), "Forged untimed standalone prefix rejects ordinary validation");
    *map = {.timeout_policy = b::TimeoutPolicy.NEEDED}; *resolver = b::resolver(10)!!;
    (void)map.bind_sequence(keys[..], A)!!;
    check(resolver.step(map, CONTROL_B, {}, ulong::max)!!.pending && !resolver.deadline_active, "Untimed prefix performs no unnecessary overflowing deadline addition");
    *resolver = b::resolver(10)!!;
    (void)map.bind(CONTROL_B, B)!!;
    check(@fault_is(resolver.step(map, CONTROL_B, {}, ulong::max), b::DEADLINE_EXHAUSTED) && !resolver.clock_started,
        "Required deadline overflow rejects atomically");
    b::NamedKeymap* named = mem::new(b::NamedKeymap); defer mem::free(named);
    check(named.set_timeout_policy(b::TimeoutPolicy.NEEDED)!!, "Named policy admission is versioned");
    ulong revision = named.revision;
    check(!named.set_timeout_policy(b::TimeoutPolicy.NEEDED)!! && named.revision == revision, "Identical policy is revision-preserving no-op");
    b::TimeoutPolicy invalid; *((uint*)&invalid) = 99;
    check(@fault_is(named.set_timeout_policy(invalid), b::INVALID_BINDING) && named.revision == revision, "Unknown policy rejects before publication");
    io::printn("Shortcut timeout policy checks passed: absent/required timers, text acceptance, fallback/modifier rules, advancement/repeat behavior, status, policy retirement and atomic clock/overflow rejection");
}
