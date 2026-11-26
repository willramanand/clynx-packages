module list_scroll_handle_copy;
import gpui::entity,ui::elements;
fn void reject(entity::Store{elements::ScrollHandle}* store,elements::ScrollHandle value)
{(void)store.new(value)!!;}
