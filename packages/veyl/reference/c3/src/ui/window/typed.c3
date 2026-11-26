// Typed nonowning window identity and checked root scopes.
module ui::window <Type>;
import ui::windows @public, ui::views, ui::view @public, gpui, gpui::entity @public;
alias windows=module ui::windows;
alias view=module ui::view;
alias entity=module gpui::entity;
struct WindowHandle { windows::AnyWindowHandle erased; }
fn windows::Record*? checked(WindowHandle handle, gpui::App* app=null) @private
{
    windows::Record* record=windows::access(handle.erased,app)!;
    if (handle.erased.state_type != Type || record.root.entity_type()! != Type) return windows::TYPE_MISMATCH~;
    return record;
}
fn WindowHandle? downcast(windows::AnyWindowHandle handle)
{
    WindowHandle result={handle}; (void)checked(result)!; return result;
}
fn windows::AnyWindowHandle WindowHandle.erase(self) => self.erased;
fn windows::Info? WindowHandle.info(self, gpui::App* app=null) { (void)checked(self,app)!; return self.erased.info(app); }
fn view::View{Type}? WindowHandle.root_clone(self, gpui::App* app=null)
{
    windows::Record* record=checked(self,app)!;
    if (record.access != windows::Access.NONE || (record.desktop_busy&&!windows::modal_updates_allowed(record)) || self.erased.registry.mutating) return windows::WINDOW_BUSY~;
    return view::clone_typed{Type}(record.root);
}
fn entity::Entity{Type}? WindowHandle.entity(self, gpui::App* app=null)
{
    view::View{Type} root=self.root_clone(app)!; return root.entity.take();
}
macro void? WindowHandle.@read(self, gpui::App* app; @body(entity::Context{Type} model))
{
    view::View{Type} root=self.root_clone(app)!; defer root.release()!!;
    windows::Context window=windows::begin_context(self.erased,app)!; defer windows::end_context(window);
    root.entity.@read(app; entity::Context{Type} model) { @body(model); }!;
}
macro void? WindowHandle.@update(self, gpui::App* app; @body(entity::Context{Type} model, windows::Context window))
{
    view::View{Type} root=self.root_clone(app)!; defer root.release()!!;
    windows::Context window=windows::begin_context(self.erased,app)!; defer windows::end_context(window);
    root.entity.@update(app; entity::Context{Type} model) { @body(model,window); }!;
}
