module invalid_local_state_set;
import gpui::session_state;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main() { session_state::Context{Resource} context; context.set({.id=1})!!; return 0; }
