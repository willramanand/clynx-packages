module invalid_session_seed_read;
import gpui::session_local;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main() { session_local::Initializer{Resource,uint} context; Resource copied = context.seed()!!; return (int)copied.id; }
