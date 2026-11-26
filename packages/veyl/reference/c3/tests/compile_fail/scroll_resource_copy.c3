// Must fail: an adapter's owned scroll payload cannot use generic value read.
module scroll_resource_copy_invalid;
import ui::elements @public;
fn void invalid()
{
    ui::elements::ScrollHandle handle;
    (void)handle.token.read()!!;
}
