module invalid_session_seed_open;
import gpui, gpui::session_local;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn void? init(session_local::Initializer{Resource,uint} context) { context.set(1)!; }
fn int main() { gpui::App app; app.init()!!; (void)session_local::open{Resource,uint}(&app, {.id=1}, &init)!!; return 0; }
