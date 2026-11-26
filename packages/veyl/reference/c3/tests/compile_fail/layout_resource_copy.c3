// Owned layout allocation cannot escape through the generic value-read API.
module layout_resource_copy_invalid;
import ui::layout @public;
fn void invalid()
{
    ui::layout::Engine engine;
    (void)engine.token.read()!!;
}
