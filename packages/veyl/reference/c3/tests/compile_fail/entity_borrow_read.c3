module invalid_entity_borrow_read;
import gpui::entity;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    entity::MutableBorrow{Resource} value;
    Resource copied = value.read()!!;
    return (int)copied.id;
}
