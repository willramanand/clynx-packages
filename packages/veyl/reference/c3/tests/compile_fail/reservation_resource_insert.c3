module invalid_reservation_insert;
import gpui, gpui::entity;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    entity::Store{Resource} store;
    entity::Reservation{Resource} reservation;
    (void)store.insert(&reservation, {1})!!;
    return 0;
}
