module element_payload_prepare;
import ui::element, ui::dynamic, ui::elements;
struct Resource { uint value; }
fn void Resource.dispose(&self) { *self={}; }
fn void reject_copy(dynamic::Registry* registry)
{
    (void)element::value{Resource}(registry,ui::elements::box((ui::elements::Key)1,0),(Resource){},null);
}
