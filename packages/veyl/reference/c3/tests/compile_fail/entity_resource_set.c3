module invalid_entity_resource_set;
import gpui, gpui::entity;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    entity::Context{Resource} context;
    context.set({1})!!;
    return 0;
}
