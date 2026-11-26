module element_payload_copy;
import ui::element;
struct Resource { uint value; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(element::Context{Resource} context)
{
    Resource copied=context.read()!!;
}
