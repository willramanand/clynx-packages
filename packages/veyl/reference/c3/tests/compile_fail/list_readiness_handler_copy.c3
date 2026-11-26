module list_readiness_handler_copy;
import gpui::entity,ui::list::callbacks;
fn void reject(entity::Store{callbacks::ReadinessHandler}* store,callbacks::ReadinessHandler value)
{(void)store.new(value)!!;}
