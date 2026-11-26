module list_scroll_handler_copy;
import gpui::entity,ui::list::callbacks;
fn void reject(entity::Store{callbacks::ScrollHandler}* store,callbacks::ScrollHandler value)
{(void)store.new(value)!!;}
