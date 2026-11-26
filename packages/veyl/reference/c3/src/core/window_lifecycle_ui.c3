module ui::windows;
import gpui @public,ui,input;
enum LifecycleKind : uint { BOUNDS,ACTIVATION }
struct LifecycleState {ui::Rect bounds;float scale;bool active;}
struct LifecycleChange {LifecycleKind kind;LifecycleState state;ulong serial;}
fn LifecycleChange lifecycle_change(gpui::WindowNotice value) @private
{return {(LifecycleKind)(uint)value.kind,{{value.x,value.y,value.width,value.height},value.scale,value.active},value.serial};}
fn gpui::WindowNoticePlan? prepare_bounds_notice(AnyWindowHandle handle,ui::Rect bounds) @private
{
    Record* record=access(handle)!;
    return gpui::prepare_window_notices(handle.registry.app,window_route(handle),false,bounds.x,bounds.y,bounds.width,bounds.height,record.tree.state.device_scale,record.tree.state.window_active);
}
fn gpui::WindowNoticePlan? prepare_activation_notice(AnyWindowHandle handle,bool active) @private
{
    Record* record=access(handle)!;ui::Rect bounds=record.bounds;
    return gpui::prepare_window_notices(handle.registry.app,window_route(handle),true,bounds.x,bounds.y,bounds.width,bounds.height,record.tree.state.device_scale,active);
}

fn LifecycleState? AnyWindowHandle.lifecycle_state(self)
{Record* record=access(self)!;return {record.bounds,record.tree.state.device_scale,record.tree.state.window_active};}
fn LifecycleState? Context.lifecycle_state(self)
{(void)context_data(self)!;return self.handle.lifecycle_state();}
fn bool? AnyWindowHandle.is_active(self)=>self.lifecycle_state()!.active;
fn bool? Context.is_active(self)=>self.lifecycle_state()!.active;
// Test/custom transport notifications affect retained C3 state, not OS focus.
fn void? AnyWindowHandle.activation_changed(self,bool active)
{(void)self.dispatch({.kind=active ? input::Kind.FOCUS_IN : input::Kind.FOCUS_OUT})!;}
fn void? AnyWindowHandle.bounds_changed(self)
{self.set_bounds(access(self)!.bounds)!;}
fn void? Context.set_bounds(self,ui::Rect bounds)
{
    Record* record=context_data(self)!;if(!valid_bounds(bounds))return INVALID_BOUNDS~;
    gpui::WindowNoticePlan plan=prepare_bounds_notice(self.handle,bounds)!;
    record.bounds=bounds;self.refresh()!;gpui::publish_window_notices(self.app()!,plan);
}
fn void? Context.bounds_changed(self){self.set_bounds(context_data(self)!.bounds)!;}
fn void? Context.activation_changed(self,bool active)
{
    Record* record=context_data(self)!;gpui::WindowNoticePlan plan=prepare_activation_notice(self.handle,active)!;
    record.tree.window_focus(active)!;self.refresh()!;gpui::publish_window_notices(self.app()!,plan);
}
