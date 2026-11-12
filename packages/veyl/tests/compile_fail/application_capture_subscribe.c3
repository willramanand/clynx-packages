module application_capture_subscribe;
import platform::application, platform::application::callback_values, platform::application::callbacks;
struct Resource { uint id; }
fn void Resource.dispose(&self) {}
fn bool? callback(callback_values::View{Resource} capture,application::Runtime* runtime,application::Event event) => false;
fn int main()
{
    application::Runtime runtime;
    (void)callbacks::subscribe{Resource}(&runtime,application::CallbackKind.LAUNCH,{1},&callback)!!;
    return 0;
}
