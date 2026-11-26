module bounded_resource_read_invalid;
import ownership::bounded_lease;
struct Resource {uint value;}
fn void Resource.dispose(&self){}
fn void invalid()
{
    bounded_lease::Registry{Resource,2,8} registry;
    bounded_lease::Owner{Resource,2,8} owner=registry.new({})!!;
    defer owner.release()!!;
    Resource accidental=owner.read()!!;
}
