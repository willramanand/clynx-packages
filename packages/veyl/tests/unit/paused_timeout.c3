module paused_timeout_checks;
import input, input::bindings, gpui, gpui::entity, ui, ui::elements, ui::elements::timeout, ownership, std::io, libc;
alias b = module input::bindings;
alias el = module ui::elements;
struct Owner { uint value; }
alias Store = entity::Store{Owner};
alias Entity = entity::Entity{Owner};
const A = (ui::Action)1;
const B = (ui::Action)2;
const K = (b::Stroke){input::Key.K, input::CONTROL};
const H = (b::Stroke){input::Key.H, (input::Modifiers)0};
const J = (b::Stroke){input::Key.J, (input::Modifiers)0};
ulong now;
fn ulong ticks() => now;
fn void check(bool value, String message)
{
    if (!value) { io::eprintfn("PAUSED TIMEOUT CHECK FAILED: %s", message); libc::exit(1); }
}
macro bool @fault_is(#expression, fault expected)
{
    if (catch err = #expression) return err == expected;
    return false;
}
fn void core()
{
    b::Keymap* map = mem::new(b::Keymap); defer mem::free(map);
    b::Resolver* resolver = mem::new(b::Resolver); defer mem::free(resolver); *resolver = b::resolver(10)!!;
    b::Stroke[3] keys = {K, H, J}; (void)map.bind(K, A)!!; (void)map.bind_sequence(keys[..], B)!!;
    check(!resolver.pause_timeout(0)!!, "Absent timer cannot pause");
    (void)resolver.step(map, K, {}, 0)!!;
    check(resolver.pause_timeout(7)!! && resolver.status(7)!!.paused && resolver.status(7)!!.remaining_ms == 3 &&
        resolver.wait_ms(7)!! == 0xffffffffu && !resolver.pause_timeout(7)!!, "Pause preserves exact remaining interval and permits indefinite poll");
    check(resolver.expire(map, {}, 100)!!.pending && resolver.status(100)!!.remaining_ms == 3, "Elapsed paused time does not consume remaining duration");
    check(resolver.resume_timeout(100)!! && resolver.wait_ms(100)!! == 3 && !resolver.status(100)!!.paused, "Resume restarts only preserved remainder");
    b::Resolution expired = resolver.expire(map, {}, 103)!!;
    check(expired.count == 1 && expired.storage[0].command.action == A, "Resumed fallback fires exactly at new deadline");
    *resolver = b::resolver(10)!!; (void)resolver.step(map, K, {}, 0)!!; (void)resolver.pause_timeout(5)!!;
    check(resolver.step(map, H, {}, 50)!!.pending && resolver.status(50)!!.paused && resolver.status(50)!!.remaining_ms == 10,
        "Real paused continuation resets full interval while retaining pause");
    check(@fault_is(resolver.resume_timeout(49), b::INVALID_CLOCK) && resolver.status(50)!!.remaining_ms == 10,
        "Backward resume clock preserves paused state");
    check(@fault_is(resolver.resume_timeout(ulong::max), b::DEADLINE_EXHAUSTED) && resolver.paused,
        "Resume overflow leaves timer paused");
    expired = resolver.step(map, {input::Key.X, (input::Modifiers)0}, {}, 51)!!;
    check(expired.count == 3 && expired.storage[0].command.action == A && !resolver.paused,
        "Invalid continuation resolves paused fallback and suffix normally");
    *resolver = b::resolver(10)!!; (void)resolver.step(map, K, {}, 0)!!;
    check(resolver.pause_timeout(10)!! && !resolver.status(10)!!.remaining_ms, "Pausing an already-due timer preserves zero remainder");
    (void)resolver.resume_timeout(20)!!;
    check(!resolver.wait_ms(20)!! && resolver.expire(map, {}, 20)!!.count == 1, "Zero-remainder resume is immediately due");
}
fn void build(el::Tree* tree)
{
    tree.@frame({0, 0, 100, 80}, el::box((el::Key)1, 0).column(0, 0).on_action(A).on_action(B); el::Frame frame)
    {
        (void)frame.add(frame.root()!!, el::box((el::Key)2, 30).on_click(A))!!; frame.finish()!!;
    }!!;
}
fn void tree()
{
    now = 0; gpui::App app; app.init(&ticks)!!; Store store; store.init(&app)!!;
    Entity owner = store.new({1})!!; Entity other = store.new({2})!!;
    el::Tree tree; tree.init(&app)!!; build(&tree);
    b::Keymap* map = mem::new(b::Keymap); defer mem::free(map);
    b::Stroke[3] keys = {K, H, J}; (void)map.bind(K, A)!!; (void)map.bind_sequence(keys[..], B)!!;
    el::ChordResult* output = mem::new(el::ChordResult); defer mem::free(output);
    check(!timeout::set_paused{Owner}(&tree, owner, true, 0)!!, "Tree without pending timer cannot acquire pause ownership");
    tree.key_chords(map, {.kind = input::Kind.KEY_DOWN, .key = K.key, .modifiers = K.modifiers}, 0, output)!!;
    now = 700;
    check(timeout::set_paused{Owner}(&tree, owner, true, now)!! && !timeout::set_paused{Owner}(&tree, owner, true, now)!! &&
        !timeout::set_paused{Owner}(&tree, other, false, now)!! && tree.chord_status(now)!!.remaining_ms == 300,
        "One checked entity owns pause; duplicate pause/foreign resume preserve remainder");
    now = 2000; tree.expire_chords(map, now, output)!!;
    check(output.pending && !output.count && tree.chord_status(now)!!.paused, "Tree pending input remains paused across elapsed time");
    check(timeout::set_paused{Owner}(&tree, owner, false, now)!! && tree.chord_wait(now)!! == 300, "Owning entity explicitly resumes");
    now = 2300; tree.expire_chords(map, now, output)!!;
    check(output.count == 1 && output.storage[0].command.action == A, "Tree dispatches resumed fallback normally");
    (void)tree.binding_route(map, output.storage[0].command)!!;
    now = 2400; tree.key_chords(map, {.kind = input::Kind.KEY_DOWN, .key = K.key, .modifiers = K.modifiers}, now, output)!!;
    now = 3100; (void)timeout::set_paused{Owner}(&tree, owner, true, now)!!;
    Entity clone = owner.clone()!!; owner.release()!!;
    check(tree.chord_status(now)!!.paused, "Remaining cloned owner prevents automatic resume");
    now = 3200; clone.release()!!;
    now = 3400;
    check(!tree.chord_status(now)!!.paused && tree.chord_wait(now)!! == 100,
        "Final owner release resumes from recorded disposal time, not late query time");
    now = 3500; tree.expire_chords(map, now, output)!!;
    check(output.count == 1 && output.storage[0].command.action == A, "Automatic resume deadline dispatches fallback once");
    owner = store.new({3})!!;
    now = 3600; tree.key_chords(map, {.kind = input::Kind.KEY_DOWN, .key = K.key, .modifiers = K.modifiers}, now, output)!!;
    now = 3700; (void)timeout::set_paused{Owner}(&tree, owner, true, now)!!;
    now = 5000; tree.key_chords(map, {.kind = input::Kind.KEY_DOWN, .key = input::Key.H,
        .key_text = input::key_text(input::KeyTextMode.PREVIEW, "h")!!, .key_ticket = {1, 1}}, now, output)!!;
    check(output.pending && tree.chord_status(now)!!.paused && tree.chord_status(now)!!.remaining_ms == 1000,
        "Tree paused binding advance resets full duration without losing owner");
    owner.release()!!; now = 5100;
    check(tree.chord_wait(now)!! == 900, "Advanced paused binding resumes with reset full duration on owner release");
    (void)tree.cancel_chords()!!;
    now = 5200; tree.key_chords(map, {.kind = input::Kind.KEY_DOWN, .key = K.key, .modifiers = K.modifiers}, now, output)!!;
    (void)timeout::set_paused{Owner}(&tree, other, true, now)!!;
    (void)tree.cancel_chords()!!; now = 5300; other.release()!!;
    check(tree.chord_wait(now)!! == 0xffffffffu, "Cancelled pause watch cannot resume unrelated future timer");
    tree.close()!!; store.close()!!; app.close()!!;
}
fn void run()
{
    core(); tree(); atomic_release(); named_and_failures();
    io::printn("Paused timeout checks passed: preserved remainder, advance/reset, due/overflow/clock handling, checked entity owner, final-clone release timestamp and cancellation");
}
fn void named_and_failures()
{
    now = 0; gpui::App app; app.init(&ticks)!!; Store store; store.init(&app)!!;
    Entity owner = store.new({1})!!; Entity other = store.new({2})!!;
    el::Tree tree; tree.init(&app)!!; build(&tree);
    b::NamedKeymap* map = mem::new(b::NamedKeymap); defer mem::free(map);
    b::Stroke[2] keys = {K, H}; (void)map.bind(K, A)!!; (void)map.bind_sequence(keys[..], B)!!;
    el::ChordResult* output = mem::new(el::ChordResult); defer mem::free(output);
    tree.key_chords_when(map, {.kind = input::Kind.KEY_DOWN, .key = K.key, .modifiers = K.modifiers}, 0, output)!!;
    gpui::ReleaseWatch[gpui::LIMIT] occupied;
    foreach (&watch : occupied) *watch = other.watch_release(&app)!!;
    now = 100;
    check(@fault_is(timeout::set_paused{Owner}(&tree, owner, true, now), gpui::CAPACITY) &&
        !tree.chord_status(now)!!.paused && tree.chord_wait(now)!! == 900,
        "Failed release-watch admission preserves running timeout and exact remaining interval");
    occupied[0].cancel()!!;
    (void)timeout::set_paused{Owner}(&tree, owner, true, now)!!;
    now = 200; other.release()!!;
    check(tree.chord_status(now)!!.paused && tree.chord_status(now)!!.remaining_ms == 900,
        "Unrelated entity disposal cannot resume timeout owned by another entity");
    (void)map.bind({input::Key.F5, (input::Modifiers)0}, A)!!;
    now = 300; tree.expire_chords_when(map, now, output)!!;
    check(output.cancelled && !output.pending && !tree.chord_status(now)!!.has_timeout, "Named source-map change retires paused timer");
    gpui::ReleaseWatch available = owner.watch_release(&app)!!; available.cancel()!!;
    foreach (&watch : occupied) watch.cancel()!!;
    now = 400; tree.key_chords_when(map, {.kind = input::Kind.KEY_DOWN, .key = K.key, .modifiers = K.modifiers}, now, output)!!;
    now = 450; (void)timeout::set_paused{Owner}(&tree, owner, true, now)!!;
    check(@fault_is(timeout::set_paused{Owner}(&tree, owner, false, 449), b::INVALID_CLOCK) && tree.chord_status(450)!!.paused,
        "Backward manual resume leaves owner and paused timer intact");
    gpui::App foreign; foreign.init(&ticks)!!; Store foreign_store; foreign_store.init(&foreign)!!;
    Entity outsider = foreign_store.new({7})!!;
    check(@fault_is(timeout::set_paused{Owner}(&tree, outsider, false, now), gpui::WRONG_APP) && tree.chord_status(now)!!.paused,
        "Foreign-app owner cannot mutate pause state");
    outsider.release()!!; foreign_store.close()!!; foreign.close()!!;
    tree.@frame({0, 0, 100, 80}, el::box((el::Key)1, 0).column(0, 0).on_action(A); el::Frame frame)
    {
        check(@fault_is(timeout::set_paused{Owner}(&tree, owner, false, now), el::FRAME_BUSY), "Active frame rejects pause mutation");
        // Abort preserves the prior committed frame and paused timer.
    }!!;
    check(tree.chord_status(now)!!.paused, "Aborted frame preserves paused input");
    el::Key[2] path = {(el::Key)1, (el::Key)2}; tree.focus(tree.find(path[..])!!)!!;
    check(!tree.chord_status(now)!!.has_timeout && tree.chord_wait(now)!! == 0xffffffffu, "Focus transition cancels paused timeout and ownership");
    available = owner.watch_release(&app)!!; available.cancel()!!;
    tree.close()!!; now = 500; owner.release()!!; store.close()!!; app.close()!!;
}
fn void atomic_release()
{
    now = 0; gpui::App app; app.init(&ticks)!!; Store store; store.init(&app)!!;
    Entity owner = store.new({1})!!; Entity other = store.new({2})!!;
    el::Tree tree; tree.init(&app)!!; build(&tree);
    b::Keymap* map = mem::new(b::Keymap); defer mem::free(map);
    b::Stroke[2] keys = {K, H}; (void)map.bind(K, A)!!; (void)map.bind_sequence(keys[..], B)!!;
    el::ChordResult* output = mem::new(el::ChordResult); defer mem::free(output);
    tree.key_chords(map, {.kind = input::Kind.KEY_DOWN, .key = K.key, .modifiers = K.modifiers}, 0, output)!!;
    now = 700; (void)timeout::set_paused{Owner}(&tree, owner, true, now)!!;
    gpui::ReleaseWatch[gpui::LIMIT - 1] occupied;
    foreach (&watch : occupied) *watch = other.watch_release(&app)!!;
    now = 800; owner.release()!!;
    now = 900; uint count = map.count; map.count = b::LIMIT + 1; output.count = 4242;
    check(@fault_is(tree.key_chords(map, {.kind = input::Kind.KEY_DOWN, .key = input::Key.F5}, now, output), b::INVALID_MAP) && output.count == 4242 &&
        @fault_is(other.watch_release(&app), gpui::CAPACITY), "Failed dispatch preserves released owner watch and caller output before automatic resume publication");
    map.count = count;
    check(!tree.chord_status(now)!!.paused && tree.chord_wait(now)!! == 200, "Successful query resumes from original release timestamp after failed dispatch");
    gpui::ReleaseWatch available = other.watch_release(&app)!!; available.cancel()!!;
    foreach (&watch : occupied) watch.cancel()!!;
    now = 1000; (void)timeout::set_paused{Owner}(&tree, other, true, now)!!;
    gpui::ReleaseWatch[gpui::LIMIT - 1] full;
    foreach (&watch : full) *watch = other.watch_release(&app)!!;
    // Tree close must detach its watch before its state storage is freed.
    tree.close()!!;
    available = other.watch_release(&app)!!; available.cancel()!!;
    now = 1100; other.release()!!;
    foreach (&watch : full) { check(watch.status()!!.released, "Owner release after tree close only updates remaining copied watches"); watch.cancel()!!; }
    store.close()!!; app.close()!!;
}
