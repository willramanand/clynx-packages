module invalid_local_init_read;
import gpui::session_local;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main() { session_local::Initializer{uint,Resource} context; Resource copied = context.read()!!; return (int)copied.id; }
