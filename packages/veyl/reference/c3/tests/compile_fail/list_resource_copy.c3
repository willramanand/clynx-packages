// Must fail: generic value reads cannot copy the owned list index allocation.
module list_resource_copy_invalid;
import ui::list @public;
fn void invalid()
{
    ui::list::State state;
    (void)state.token.read()!!;
}
