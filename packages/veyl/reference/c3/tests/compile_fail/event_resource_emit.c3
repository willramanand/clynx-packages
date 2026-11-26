module invalid_event_emit;
import gpui, gpui::entity, gpui::emission;
struct State { uint id; }
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    entity::Context{State} context;
    emission::emit{State, Resource}(context, {1})!!;
    return 0;
}
