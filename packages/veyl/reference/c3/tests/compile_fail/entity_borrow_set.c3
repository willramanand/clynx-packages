module invalid_entity_borrow_set;
import gpui::entity;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    entity::MutableBorrow{Resource} value;
    value.set({1})!!;
    return 0;
}
