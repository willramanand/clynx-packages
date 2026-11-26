// Logical/device transport follows pinned GPUI window.rs scale_factor/content
// size and gpui_windows/src/window.rs logical_point/IME conversion, Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0. Native creation/state
// stays in caller Win32 coordinates. Optional query absence is explicitly1x.
module gpui::desktop;
import gpui @public,ui::windows @public,ui::elements @public,ui,input,platform::windowing @public,platform::desktop @public,text,std::math;
alias windows=module ui::windows;alias el=module ui::elements;alias controls=module platform::windowing;
excuse { INVALID_DPI }
struct DpiSnapshot @private {input::Size device;float scale;bool native_query;}
fn bool same_dpi_window(windows::AnyWindowHandle a,windows::AnyWindowHandle b) @private
{return a.registry==b.registry && a.id.equals(b.id);}
fn DpiSnapshot? capture_dpi(State* state,windows::AnyWindowHandle handle,input::Size fallback) @private
{
    windows::Record* record=target(state,handle)!;
    DpiSnapshot snapshot={fallback,1,false};
    if(state.services.query)
    {
        bool busy=record.desktop_busy;record.desktop_busy=true;defer record.desktop_busy=busy;
        controls::State native=state.services.query(state.driver.user,record.desktop.target)!;
        if(!native.valid())return controls::INVALID_STATE~;
        (void)target(state,handle)!;remember_property_sample(state,handle,&native);
        snapshot={native.minimized ? (input::Size){} : (input::Size){native.bounds.width,native.bounds.height},native.scale,true};
    }
    if(!math::is_finite(snapshot.scale) || snapshot.scale<=0 || snapshot.scale>8 || snapshot.device.width>16384 || snapshot.device.height>16384)return INVALID_DPI~;
    return snapshot;
}
// A validated snapshot belongs to the already-consumed raw batch until that
// batch publishes or its checked target retires. Rendering must not drift it.
fn DpiSnapshot? current_dpi(State* state,windows::AnyWindowHandle handle,input::Size fallback) @private
{
    if(state.pending_poll && same_dpi_window(state.pending_window,handle))
    {
        if(!state.pending_dpi_valid){state.pending_dpi=capture_dpi(state,handle,state.scratch.size)!;state.pending_dpi_valid=true;}
        return state.pending_dpi;
    }
    return capture_dpi(state,handle,fallback);
}
fn bool? apply_dpi(State* state,windows::AnyWindowHandle handle,DpiSnapshot snapshot) @private
{
    windows::Record* record=target(state,handle)!;
    if(record.access!=windows::Access.NONE || handle.registry.mutating || record.tree.state.active || el::listener_tree_busy(&record.tree))return windows::WINDOW_BUSY~;
    if(state.windows.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(!math::is_finite(snapshot.scale) || snapshot.scale<=0 || snapshot.scale>8 || snapshot.device.width>16384 || snapshot.device.height>16384)return INVALID_DPI~;
    // A paused surface retains the last usable logical geometry and density.
    // Focus/cancel/key handling must not be invalidated by an unrenderable size.
    if(!snapshot.device.width || !snapshot.device.height)
    {
        bool changed=!record.dpi_known || record.desktop_size.width!=snapshot.device.width || record.desktop_size.height!=snapshot.device.height;
        record.desktop_size=snapshot.device;record.dpi_known=true;
        if(changed)record.desktop.needs_present=true;
        return changed;
    }
    // Idle input carries the previous positive native size too. It cannot
    // cancel an explicit logical pause; a real extent/density change can.
    if((!record.bounds.width || !record.bounds.height) && record.dpi_known &&
        record.desktop_size.width==snapshot.device.width && record.desktop_size.height==snapshot.device.height && record.tree.state.device_scale==snapshot.scale)return false;
    ui::Rect bounds={0,0,(float)snapshot.device.width/snapshot.scale,(float)snapshot.device.height/snapshot.scale};
    if(!bounds.valid())return INVALID_DPI~;
    bool changed=!record.dpi_known || record.desktop_size.width!=snapshot.device.width || record.desktop_size.height!=snapshot.device.height || record.tree.state.device_scale!=snapshot.scale || record.bounds.x!=0 || record.bounds.y!=0 || record.bounds.width!=bounds.width || record.bounds.height!=bounds.height;
    if(!changed)return false;
    gpui::WindowNoticePlan notices=gpui::prepare_window_notices(state.windows.app,windows::window_route(handle),false,0,0,bounds.width,bounds.height,snapshot.scale,record.tree.state.window_active)!;
    // Host dirties this checked Window only. Frame.begin applies the new
    // density to its Atlas; other Windows retain their own density/layout.
    record.tree.state.device_scale=snapshot.scale;
    record.tree.state.layout_dirty=true;record.dirty=true;
    record.bounds=bounds;record.desktop_size=snapshot.device;record.dpi_known=true;record.desktop.needs_present=true;
    state.windows.app.dirty=true;gpui::publish_window_notices(state.windows.app,notices);mark_lifecycle_geometry(record);return true;
}
fn bool? prepare_dpi_layout(State* state,windows::AnyWindowHandle handle,DpiSnapshot snapshot,bool require_layout) @private
{
    (void)apply_dpi(state,handle,snapshot)!;
    windows::Record* record=target(state,handle)!;
    if(state.services.text_rendering)
    {
        bool busy=record.desktop_busy;record.desktop_busy=true;
        platform::desktop::TextRenderingCapabilities capabilities;
        {defer record.desktop_busy=busy;capabilities=state.services.text_rendering(state.driver.user,record.desktop.target)!;}
        ui::GlyphRenderContext context={.supported=capabilities.subpixel,.opaque=capabilities.opaque,
            .system_recommended=text::system_subpixel_rendering()};
        // The pinned native settings are initialized once. Keep copied values
        // per Host instead of creating a DirectWrite factory on every draw.
        if(!state.text_settings_sampled)
        {
            state.text_settings={.contrast=1};text::SubpixelSettings? sampled=text::system_subpixel_settings();
            if(try value=sampled){state.text_settings=value;state.text_settings_available=true;}
            state.text_settings_sampled=true;
        }
        context.settings_available=state.text_settings_available;
        record.tree.set_glyph_render_context(context,state.text_settings)!;
        if(record.tree.state.layout_dirty)record.dirty=true;
    }
    if(!require_layout || !snapshot.device.width || !snapshot.device.height || !record.bounds.width || !record.bounds.height)return false;
    if(!record.dirty && !record.tree.state.layout_dirty && record.tree.state.committed_epoch)return false;
    bool rendered=handle.render()!;if(rendered)record.desktop.needs_present=true;return rendered;
}
fn bool pointer_coordinates(input::Kind kind) @private
{return kind==input::Kind.MOVE || kind==input::Kind.PRESS || kind==input::Kind.RELEASE || kind==input::Kind.WHEEL || kind==input::Kind.WHEEL_HORIZONTAL || kind==input::Kind.LEAVE || kind==input::Kind.FILE_ENTER || kind==input::Kind.FILE_PENDING || kind==input::Kind.FILE_SUBMIT;}
fn void? validate_logical_batch(input::Batch* raw,DpiSnapshot snapshot) @private
{
    raw.validate_file_paths()!;
    if(!math::is_finite(raw.mouse_x/snapshot.scale) || !math::is_finite(raw.mouse_y/snapshot.scale))return input::INVALID_EVENT~;
    foreach(event : raw.events()!)
    {
        if(!event.valid())return input::INVALID_EVENT~;
        if(pointer_coordinates(event.kind) && (!math::is_finite(event.x/snapshot.scale) || !math::is_finite(event.y/snapshot.scale)))return input::INVALID_EVENT~;
    }
}
fn void copy_logical_batch(windows::Record* record,input::Batch* raw,input::Batch* output,DpiSnapshot snapshot) @private
{
    (void)record;
    mem::copy(output,raw,input::Batch::size);
    output.size=snapshot.device;output.mouse_x=raw.mouse_x/snapshot.scale;output.mouse_y=raw.mouse_y/snapshot.scale;
    // A paused surface keeps its previous usable Tree density. Input belongs
    // to the captured native snapshot even when that density changes paused.
    foreach(i,event : raw.storage[:raw.count])
    {
        if(pointer_coordinates(event.kind)){event.x/=snapshot.scale;event.y/=snapshot.scale;}
        output.storage[i]=event;
    }
}
// Existing text_input(settings) is a DEVICE-value transport. This helper reads
// the checked Tree caret already multiplied once; it never rescales that value.
fn bool? Host.sync_text_input(&self,windows::AnyWindowHandle handle,bool composing=false)
{
    State* state=host_state(self)!;windows::Record* record=target(state,handle)!;
    if(record.access!=windows::Access.NONE || record.desktop_busy || handle.registry.mutating)return windows::WINDOW_BUSY~;
    state.busy=true;defer state.busy=false;
    DpiSnapshot snapshot=current_dpi(state,handle,record.desktop_size)!;
    (void)prepare_dpi_layout(state,handle,snapshot,true)!;
    if(record.remove_requested){handle.remove()!;return false;}
    input::TextInput settings;
    record.desktop.provider_input=record.tree.has_input_handler()!;
    if(snapshot.device.width && snapshot.device.height && record.bounds.width && record.bounds.height)
    {settings=record.desktop.provider_input?record.tree.provider_text_input()!:record.tree.text_input(composing)!;}
    record.desktop_busy=true;defer record.desktop_busy=false;
    return record.desktop.driver.text(record.desktop.driver.user,record.desktop.target,settings);
}

module ui::windows;
import input,ui,ui::elements @public;
fn float? AnyWindowHandle.density(self)=>access(self)!.tree.scale();
fn float? Context.density(self){(void)context_data(self)!;return self.handle.density();}
fn ui::Rect? AnyWindowHandle.text_caret(self,ui::elements::ElementId field)=>access(self)!.tree.text_caret(field);
fn ui::Rect? Context.text_caret(self,ui::elements::ElementId field){(void)context_data(self)!;return self.handle.text_caret(field);}
// Geometry is device pixels, matching Tree.text_input and Host.text_input.
fn input::TextInput? AnyWindowHandle.text_input(self,bool composing=false)=>access(self)!.tree.text_input(composing);
fn input::TextInput? Context.text_input(self,bool composing=false){(void)context_data(self)!;return self.handle.text_input(composing);}
