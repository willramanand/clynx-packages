module invalid_local_state_read;
import gpui::session_state;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main() { session_state::Context{Resource} context; Resource copied = context.read()!!; return (int)copied.id; }
