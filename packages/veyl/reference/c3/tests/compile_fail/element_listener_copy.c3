module element_listener_copy;
import gpui::entity,input::listeners;
fn void reject_copy(entity::Store{listeners::Listener}* store,listeners::Listener value)
{(void)store.new(value)!!;}
