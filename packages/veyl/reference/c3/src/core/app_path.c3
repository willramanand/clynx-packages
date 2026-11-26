// Pinned GPUI app.rs:2006-2007 delegates the copied application path query.
// Zed f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
module gpui;
import platform::services @public;
fn services::Path? App.app_path(&self)
{
    validate_app(self)!;
    services::Context context; context.init()!; defer context.dispose();
    return context.app_path();
}
