module checks;
import ownership, ownership::lease @public, ui, std::io, libc;
import wgpu::abi;
import entity_checks;
import element_checks;
import scroll_checks;
import input_checks;
import layout_checks;
import text_checks;
import platform::raw @public;

// Ordinary branches deliberately remain active in --safe=no builds.
fn void check(bool condition, String message = "check failed")
{
    if (!condition)
    {
        io::eprintfn("CHECK FAILED: %s", message);
        libc::exit(1);
    }
}

macro bool @failed(#expression)
{
    if (catch #expression) return true;
    return false;
}

struct Probe { uint* drops; int value; }
fn void Probe.dispose(&self) { (*self.drops)++; }
alias ProbeRegistry = lease::Registry{Probe};
alias ProbeOwner = lease::Owner{Probe};
alias ProbeWeak = lease::Weak{Probe};
fn Probe? payload(ProbeOwner owner) => lease::inspect{Probe}(owner);

excuse { EXPECTED_EXIT }

fn void? early_exit(ProbeRegistry* registry, uint* drops)
{
    ProbeOwner owner = registry.new({drops, 7})!;
    defer owner.release()!!;
    return EXPECTED_EXIT~;
}

fn void run()
{
    check(raw::verify_input_abi(), "C/C3 native input size and wheel offsets must match");
    entity_checks::run();
    element_checks::run();
    scroll_checks::run();
    input_checks::run();
    layout_checks::run();
    text_checks::run();
    check(abi::verify(), "Generated wgpu ABI/defaults must match C headers");
    uint drops = 0;
    ProbeRegistry registry;
    ProbeOwner first = registry.new({&drops, 42})!!;
    ProbeOwner copied = first;
    ProbeOwner second = first.clone()!!;
    ProbeWeak weak = first.downgrade()!!;
    first.release()!!;
    check(@failed(payload(copied)), "Copied lease must retire with its owner");
    check(@failed(copied.release()), "Copied lease must not double-release");
    check(payload(second)!!.value == 42 && drops == 0);
    ProbeOwner upgraded = weak.upgrade()!!;
    second.release()!!;
    check(drops == 0);
    ProbeOwner moved = upgraded.take();
    check(@failed(payload(upgraded)));
    moved.release()!!;
    check(drops == 1 && @failed(weak.upgrade()));
    ProbeOwner reused = registry.new({&drops, 99})!!;
    check(@failed(weak.upgrade()), "Slot reuse must not revive old weak identity");
    check(@failed(payload(copied)), "Lease reuse must not revive old owner identity");
    check(@failed(registry.close()), "Registry must reject close with live owners");
    reused.release()!!;
    check(@failed(early_exit(&registry, &drops)));
    check(drops == 3, "Early fault exit must clean up");
    lease::@scoped{Probe}(registry.new({&drops, 11})!!; ProbeOwner value)
    {
        check(payload(value)!!.value == 11);
    };
    check(drops == 4);
    registry.close()!!;

    // Accidentally redirecting an otherwise valid token must not access another
    // registry whose slot and lease counters happen to have matching values.
    ProbeRegistry other;
    ProbeOwner local = registry.new({&drops, 1})!!;
    ProbeOwner remote = other.new({&drops, 2})!!;
    ProbeOwner misbound = local;
    misbound.registry = &other;
    check(@failed(payload(misbound)), "Foreign registry must reject a lease");
    ProbeRegistry moved_registry = other;
    check(@failed(moved_registry.close()), "Copied active registry must reject use");
    local.release()!!;
    remote.release()!!;
    other.close()!!;

    // Saturate independent leases and exercise partial-creation rollback.
    ProbeOwner root = registry.new({&drops, 3})!!;
    ProbeOwner[255] owners;
    foreach (&owner : owners) *owner = root.clone()!!;
    check(@failed(root.clone()), "Lease exhaustion must be explicit");
    check(@failed(registry.new({&drops, 4})), "Failed adoption retains caller ownership");
    foreach (&owner : owners) owner.release()!!;
    root.release()!!;
    check(drops == 7, "Failed adoption must not dispose an unadopted payload");
    registry.close()!!;

    ui::Scene* scene = mem::new(ui::Scene);
    defer mem::free(scene);
    ui::Rect bounds = {10, 20, 100, 40};
    scene.add(ui::div(bounds).bg(ui::rgb(0xff0000)).on_click((ui::Action)7))!!;
    check(scene.hit(10, 20) == (ui::Action)7);
    check(scene.hit(110, 20) == (ui::Action)0);
    check(scene.paint().len == 1);
    io::printn("Ownership/scene checks passed: clone, alias, take, weak, reuse, early-exit, scoped cleanup, foreign/moved registry, capacity rollback, hit bounds");
}
