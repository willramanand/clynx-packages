// Original retained C3 window lifecycle. Pinned window.rs selected contracts:
// 28752574dc8450390fb072f3abf3bbdfe1ebc7bb, Zed f0d896f2c18a543335eb155f729d36b624695591.
// Native transport is separate; these records own actual CPU UI trees and views.
module ui::windows;
import gpui @public, ui, ui::views @public, ui::elements @public, gpu, input, ownership, std::math;
import platform::desktop @public,platform::preferences @public;
alias views=module ui::views;
alias el=module ui::elements;
excuse { REGISTRY_CLOSED, REGISTRY_MOVED, STALE_WINDOW, WINDOW_BUSY, TYPE_MISMATCH, STALE_WINDOW_SCOPE, INVALID_BOUNDS }
enum Access @private { NONE, UPDATE, RENDER }
struct Record @private
{
    views::AnyView root;
    el::Tree tree;
    gpui::Dependencies dependencies;
    ui::Rect bounds;
    ulong serial;
    gpui::WindowRouteScope route_scope;
    Access access;
    bool dirty, remove_requested;
    bool desktop_busy,focus_dispatching,focus_lost;
    gpui::FocusPath lost_focus;
    ulong modal_serial; bool modal_active,modal_updates;
    input::Size desktop_size; bool dpi_known;
    desktop::Attachment desktop;preferences::FrameBinding frame_preferences;
    WindowPropertyStore* properties;
    NextFrameState* next_frames;
    // Framework-owned animation refresh: one deadline per Window, outside the
    // App timer and next-frame pools, so requesting it cannot fail.
    ulong animation_deadline; bool animation_pending;
    CloseState* close_state;
    KeyDispatchState* key_dispatch;
    input::typed_bindings::Keymap* typed_keymap;
    input::typed_named_bindings::NamedKeymap* typed_named_source;ulong typed_named_identity;
    ActionConsumer* action_consumer;ActionConsumer* typed_action_consumer;ActionDispatchState* action_dispatch;ulong action_generation,action_serial;
}
struct Slot @private { Record* record; ulong generation, order; }
struct Registry
{
    Registry* anchor;
    gpui::App* app;
    ulong identity, app_identity, order;
    uint sink, count;
    bool closed, mutating;
    Slot[64] slots;
}
struct WindowId { ulong registry, generation; uint slot; }
struct AnyWindowHandle { Registry* registry; WindowId id; typeid state_type; }
struct Context { AnyWindowHandle handle; ulong serial; }
struct Info { WindowId id; gpui::EntityId root; ui::Rect bounds; typeid root_type; uint entity_dependencies, global_dependencies; bool dirty; }
ulong next_registry=1;
fn bool WindowId.equals(self, WindowId other) => self.registry == other.registry && self.generation == other.generation && self.slot == other.slot;
fn void? registry_ok(Registry* registry) @private
{
    if (!registry || !registry.anchor || registry.closed) return REGISTRY_CLOSED~;
    if (registry.anchor != registry) return REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if (registry.app_identity != registry.app.identity) return gpui::WRONG_APP~;
}
fn Record*? access(AnyWindowHandle handle, gpui::App* app=null) @private
{
    registry_ok(handle.registry)!;
    if (app && handle.registry.app != app) return gpui::WRONG_APP~;
    if (handle.id.registry != handle.registry.identity || !handle.id.slot || handle.id.slot > 64 || !handle.id.generation) return STALE_WINDOW~;
    Slot* slot=&handle.registry.slots[handle.id.slot-1];
    if (!slot.record || slot.generation != handle.id.generation) return STALE_WINDOW~;
    return slot.record;
}
fn void invalidate(void* payload, gpui::ChangeKind kind, gpui::EntityId entity, typeid global_type) @private
{
    Registry* registry=payload;
    foreach (slot : registry.slots)
    {
        if (slot.record && gpui::matches_dependency(&slot.record.dependencies,kind,entity,global_type)) slot.record.dirty=true;
    }
}
// App wait/flush hooks over every open Registry's reserved refreshes.
fn ulong animation_deadline(gpui::App* app) @private
{
    ulong earliest=ulong::max;
    foreach (sink : app.window_sinks)
    {
        if (!sink.state || sink.invalidate!=&invalidate) continue;
        Registry* registry=sink.state;
        foreach (slot : registry.slots)
            if (slot.record && slot.record.animation_pending && slot.record.animation_deadline<earliest) earliest=slot.record.animation_deadline;
    }
    return earliest;
}
// A due animation refresh invalidates only its own Window.
fn void promote_animation(gpui::App* app, ulong now) @private
{
    foreach (sink : app.window_sinks)
    {
        if (!sink.state || sink.invalidate!=&invalidate) continue;
        Registry* registry=sink.state;
        foreach (slot : registry.slots)
        {
            Record* record=slot.record;
            if (!record || !record.animation_pending || record.animation_deadline>now) continue;
            record.animation_pending=false; record.dirty=true; app.dirty=true;
        }
    }
}
fn void? Registry.init(&self, gpui::App* app)
{
    gpui::validate_app(app)!;
    if (self.anchor) return gpui::ALREADY_INITIALIZED~;
    if (next_registry == ulong::max) return gpui::GENERATION_EXHAUSTED~;
    uint free=64;
    foreach (i,sink : app.window_sinks) if (!sink.state) { free=(uint)i; break; }
    if (free == 64) return gpui::CAPACITY~;
    gpui::attach_resource(app)!;
    self.anchor=self; self.app=app; self.app_identity=app.identity; self.identity=next_registry++; self.sink=free;
    app.window_sinks[free]={self,&invalidate};
    app.window_deadline=&animation_deadline; app.window_promote=&promote_animation;
    app.creation_bridge=&dispatch_creation;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!;
    if (self.mutating) return WINDOW_BUSY~;
    if (self.count) return ownership::OWNERS_REMAIN~;
    gpui::retire_creation_registry(self.app,self,self.identity);
    self.app.window_sinks[self.sink]={}; gpui::detach_resource(self.app); self.closed=true;
}
fn bool valid_bounds(ui::Rect bounds) @private => math::is_finite(bounds.x) && math::is_finite(bounds.y) &&
    math::is_finite(bounds.width) && math::is_finite(bounds.height) && bounds.width >= 0 && bounds.height >= 0 &&
    math::is_finite(bounds.x+bounds.width) && math::is_finite(bounds.y+bounds.height);
fn AnyWindowHandle? Registry.create(&self, views::AnyView* root, ui::Rect bounds={0,0,960,640}, el::TreeLimits limits=el::DEFAULT_TREE_LIMITS)
{
    registry_ok(self)!;
    if (self.mutating) return WINDOW_BUSY~;
    if (!root) return el::INVALID_VIEW~;
    views::Info info=root.info()!;
    if (root.registry.app != self.app) return gpui::WRONG_APP~;
    if (!valid_bounds(bounds)) return INVALID_BOUNDS~;
    if (self.order == ulong::max) return gpui::GENERATION_EXHAUSTED~;
    uint free=64;
    foreach (i,slot : self.slots) if (!slot.record && slot.generation != ulong::max) { free=(uint)i; break; }
    if (free == 64) return gpui::CAPACITY~;
    Record* record=mem::new(Record); defer catch mem::free(record);
    record.tree.init(self.app, limits)!;
    record.bounds=bounds; record.dirty=true; record.root=root.take();
    Slot* slot=&self.slots[free]; slot.record=record; slot.generation++; slot.order=++self.order; self.count++;
    self.app.dirty=true;
    return {self,{self.identity,slot.generation,free+1},info.value_type};
}
fn Info? AnyWindowHandle.info(self, gpui::App* app=null)
{
    Record* record=access(self,app)!;
    views::Info root=record.root.info()!;
    return {self.id,root.entity,record.bounds,root.value_type,record.dependencies.entity_count,record.dependencies.global_count,record.dirty};
}
fn views::AnyView? AnyWindowHandle.root_clone(self, gpui::App* app=null)
{
    Record* record=access(self,app)!;
    if (record.access != Access.NONE || (record.desktop_busy&&!modal_updates_allowed(record)) || self.registry.mutating) return WINDOW_BUSY~;
    return record.root.clone();
}
fn void? AnyWindowHandle.refresh(self)
{
    Record* record=access(self)!; record.dirty=true; self.registry.app.dirty=true;
}
fn void? AnyWindowHandle.set_bounds(self, ui::Rect bounds)
{
    Record* record=access(self)!;
    if (record.access != Access.NONE || record.desktop_busy || self.registry.mutating) return WINDOW_BUSY~;
    if (!valid_bounds(bounds)) return INVALID_BOUNDS~;
    gpui::WindowNoticePlan notices=prepare_bounds_notice(self,bounds)!;
    record.bounds=bounds; self.refresh()!;gpui::publish_window_notices(self.registry.app,notices);
}
fn AnyWindowHandle? AnyWindowHandle.replace_root(self, views::AnyView* source)
{
    Record* record=access(self)!;
    if (record.access != Access.NONE || record.desktop_busy || record.focus_dispatching || self.registry.mutating || record.tree.state.active || el::listener_tree_busy(&record.tree)) return WINDOW_BUSY~;
    if (!source) return el::INVALID_VIEW~;
    views::Info info=source.info()!;
    if (source.registry.app != self.registry.app) return gpui::WRONG_APP~;
    if (source == &record.root) return el::INVALID_VIEW~;
    views::AnyView old=record.root; record.root=source.take(); record.dirty=true; self.registry.app.dirty=true;
    self.registry.mutating=true; defer self.registry.mutating=false;
    old.release()!;
    self.state_type=info.value_type; return self;
}
fn void? AnyWindowHandle.remove(self)
{
    Record* record=access(self)!; Registry* registry=self.registry;
    if (record.access != Access.NONE || record.desktop_busy || record.focus_dispatching || (record.next_frames&&record.next_frames.delivering) || registry.mutating || record.tree.state.active || el::listener_tree_busy(&record.tree)) return WINDOW_BUSY~;
    registry.mutating=true; defer registry.mutating=false;
    retire_next_frames(self,record);
    retire_close_callback(record);
    retire_fixed_observers(registry.app,window_route(self));
    gpui::retire_focus_observers(registry.app,window_route(self));
    gpui::retire_window_lifecycle(registry.app,window_route(self));
    gpui::retire_current_window_route(registry.app,window_route(self));
    registry.slots[self.id.slot-1].record=null; registry.count--;
    desktop::Attachment attachment=record.desktop; record.desktop={};
    if (attachment.target) attachment.driver.close(attachment.driver.user,attachment.target);
    retire_action_consumer(record);retire_action_consumer(record,true);
    retire_typed_keys(record);record.tree.state.chord_retire=null;record.tree.state.chord_retire_context=null;
    record.tree.close()!!; record.root.release()!!; mem::free(record.properties);mem::free(record.close_state);mem::free(record); registry.app.dirty=true;
}
fn void? Registry.remove_all(&self)
{
    registry_ok(self)!;
    if (self.mutating) return WINDOW_BUSY~;
    foreach (slot : self.slots) if (slot.record && (slot.record.access != Access.NONE || slot.record.desktop_busy || slot.record.focus_dispatching || (slot.record.next_frames&&slot.record.next_frames.delivering) || slot.record.tree.state.active || el::listener_tree_busy(&slot.record.tree))) return WINDOW_BUSY~;
    while (self.count)
    {
        uint index=64; ulong latest=0;
        foreach (i,slot : self.slots) if (slot.record && slot.order > latest) { latest=slot.order; index=(uint)i; }
        AnyWindowHandle handle={.registry=self,.id={self.identity,self.slots[index].generation,index+1}};
        handle.remove()!;
    }
}
fn sz? Registry.handles(&self, AnyWindowHandle[] output)
{
    registry_ok(self)!;
    if (output.len < self.count) return gpui::CAPACITY~;
    uint count=0;
    foreach (i,slot : self.slots) if (slot.record) output[count++]={self,{self.identity,slot.generation,(uint)i+1},slot.record.root.entity_type()!};
    return count;
}
