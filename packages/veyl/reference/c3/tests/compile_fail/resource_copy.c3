// Must fail compilation: ordinary state read cannot copy an owning payload.
module resource_copy_invalid;
import ownership::lease;
struct Resource { int value; }
fn void Resource.dispose(&self) {}
fn void invalid()
{
    lease::Registry{Resource} registry;
    lease::Owner{Resource} owner = registry.new({})!!;
    defer owner.release()!!;
    Resource accidental_copy = owner.read()!!;
}
