// Copied pending-key inspection, shared by retained and custom transports.
module ui::windows;
import input::bindings @public;
alias PendingInputSnapshot = input::bindings::PendingInputSnapshot;
struct PendingInputChange {PendingInputSnapshot value;ulong serial;}
fn void? AnyWindowHandle.pending_input(self, ulong now, PendingInputSnapshot* output)
{ access(self)!.tree.pending_input(now, output)!; }
fn void? Context.pending_input(self, ulong now, PendingInputSnapshot* output)
{ context_data(self)!.tree.pending_input(now, output)!; }
