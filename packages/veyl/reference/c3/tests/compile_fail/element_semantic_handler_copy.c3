module element_semantic_handler_copy;
import gpui::entity,ui::accessibility;
fn void reject(entity::Store{accessibility::Handler}* store,accessibility::Handler value)
{(void)store.new(value)!!;}
