module invalid_local_init_set;
import gpui::session_local;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main() { session_local::Initializer{uint,Resource} context; context.set({.id=1})!!; return 0; }
