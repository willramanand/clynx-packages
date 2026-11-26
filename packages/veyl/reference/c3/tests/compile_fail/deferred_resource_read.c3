module invalid_deferred_read;
import gpui::deferred_values;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn int main()
{
    deferred_values::View{Resource} capture;
    Resource copied = capture.read()!!;
    return (int)copied.id;
}
