// Copied result and checked context are the C3 adaptation of GPUI app_path.
module platform::services;
import platform::services::backend @public;
fn Path? Context.app_path(&self)
{
    context_ok(self)!;
    self.busy=true; defer self.busy=false;
    return backend::app_path();
}
