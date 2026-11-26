module invalid_entity_resource_read;
import gpui, gpui::entity;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    gpui::App app;
    entity::Entity{Resource} item;
    Resource copied = item.read(&app)!!;
    return (int)copied.id;
}
