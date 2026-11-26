// Internal transport bridge. Concrete cloning remains ActionOwner.clone;
// dispatch and immutable map snapshots explicitly pin the original value.
// This module exposes only checked C3 handles and scoped values, no erased ABI.
module gpui::action_transport;
import gpui;
fn gpui::ActionOwner? pin(gpui::ActionOwner owner)=>owner.downgrade()!.upgrade();
macro void? @with_view(gpui::ActionOwner owner;@body(gpui::ActionView view))
{gpui::@with_action(owner;gpui::ActionView view){@body(view);}!;}
