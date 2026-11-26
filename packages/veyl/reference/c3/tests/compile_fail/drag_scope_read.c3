module drag_scope_read;
import ui::drag::payload;
struct Owned {uint value;}
fn void Owned.dispose(&self){self.value=0;}
fn void reject(payload::Ref{Owned} value){Owned copied=value.read()!!;}
