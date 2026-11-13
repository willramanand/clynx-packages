// Source Windows visibility is IsWindowVisible && !IsIconic; it is not an
// occlusion/sleep detector. Appearance follows source theme classification.
// GPUI Windows window/events/display at Zed f0d896f2c18a543335eb155f729d36b624695591,
// Apache-2.0. Reads are demanded; manual native frame policy remains independent.
module gpui::desktop;
import gpui @public,input,ui::windows @public,platform::displays @public,platform::preferences @public,platform::windowing @public;
alias observed_windows=module ui::windows;
alias observed_displays=module platform::displays;
alias observed_prefs=module platform::preferences;
alias CaptureDisplays @private=fn void?(observed_displays::Snapshot* output);
CaptureDisplays property_displays_reader @private=&observed_displays::capture;
fn void remember_property_sample(State* state,observed_windows::AnyWindowHandle handle,platform::windowing::State* native,bool geometry_capture=true) @private
{
    observed_windows::Record* record=observed_windows::access(handle)!!;
    observed_windows::WindowPropertyStore* store=observed_windows::property_store(record);
    store.sample.known=true;store.sample.visible=native.visible;store.sample.minimized=native.minimized;
    store.sample.display=native.display_storage;store.sample.display_length=native.display_length;
    if(geometry_capture && state.pending_poll && same_dpi_window(state.pending_window,handle))store.held_sample=store.sample;
    store.lifecycle={.known=true,.bounds=native.bounds,.scale=native.scale,.active=native.active,.minimized=native.minimized,.maximized=native.maximized,.fullscreen=native.fullscreen};
}
// Native bounds/activation producer. Pinned gpui_windows/src/events.rs
// handle_move_msg/handle_size_msg/handle_dpi_changed_msg/handle_activate_msg
// feed window.rs on_moved/on_resize -> bounds_changed and
// on_active_status_change -> activation observers then bounds_changed, Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0. C3 adaptation: the
// Host compares one checked query per consumed batch with the last announced
// sample, so a move+resize (or WM_DPICHANGED) burst queues one bounds notice.
// The comparison is state-based: changes that cancel out inside one consumed
// batch (minimize+restore, move and back) queue no notice, unlike upstream's
// per-message callbacks. Activation ordering: upstream events.rs:844 runs
// on_active_status_change after synchronous input handling, so when the batch
// carries FOCUS_IN/FOCUS_OUT the dispatched events own activation and the
// Host only reconciles leftovers on a later poll (deferred flag).
fn bool same_lifecycle_geometry(observed_windows::NativeLifecycleSample a,observed_windows::NativeLifecycleSample b) @private
{
    return a.bounds.x==b.bounds.x && a.bounds.y==b.bounds.y && a.bounds.width==b.bounds.width && a.bounds.height==b.bounds.height &&
        a.scale==b.scale && a.minimized==b.minimized && a.maximized==b.maximized && a.fullscreen==b.fullscreen;
}
// Logical viewport/scale notices from apply_dpi already announce this sample's
// geometry; activation stays pending for publish_native_lifecycle.
fn void mark_lifecycle_geometry(observed_windows::Record* record) @private
{
    observed_windows::WindowPropertyStore* store=observed_windows::property_store(record);
    if(!store.lifecycle.known)return;
    observed_windows::NativeLifecycleSample next=store.lifecycle;
    if(store.lifecycle_published.known)next.active=store.lifecycle_published.active;
    store.lifecycle_published=next;
}
// Baseline after open: creation geometry/activation is not a change notice.
fn void seed_native_lifecycle(observed_windows::AnyWindowHandle handle) @private
{
    observed_windows::WindowPropertyStore* store=observed_windows::property_store(observed_windows::access(handle)!!);
    store.lifecycle_published=store.lifecycle;
}
fn bool batch_has_focus(input::Batch* batch) @private
{
    foreach(event:batch.storage[:batch.count])if(event.kind==input::Kind.FOCUS_IN || event.kind==input::Kind.FOCUS_OUT)return true;
    return false;
}
fn void? publish_native_lifecycle(State* state,observed_windows::AnyWindowHandle handle,bool focus_in_batch) @private
{
    observed_windows::Record* record=target(state,handle)!;
    observed_windows::WindowPropertyStore* store=observed_windows::property_store(record);
    observed_windows::NativeLifecycleSample latest=store.lifecycle;
    if(!latest.known)return;
    if(!store.lifecycle_published.known){store.lifecycle_published=latest;return;}
    bool activation=latest.active!=store.lifecycle_published.active;
    store.lifecycle_deferred=false;
    if(activation && focus_in_batch)
    {
        // Earlier input in this batch must dispatch under the old active state.
        store.lifecycle_deferred=true;activation=false;latest.active=store.lifecycle_published.active;
    }
    if(!activation && same_lifecycle_geometry(latest,store.lifecycle_published))return;
    if(activation)
    {
        // Source order: activation observers, then bounds_changed. The
        // window-local active flag follows native activation (C3 window_focus).
        observed_windows::Context context=observed_windows::begin_context(handle)!;defer observed_windows::end_context(context);
        context.activation_changed(latest.active)!;
    }
    else
    {
        gpui::WindowNoticePlan plan=observed_windows::prepare_bounds_notice(handle,record.bounds)!;
        handle.refresh()!;gpui::publish_window_notices(state.windows.app,plan);
    }
    (void)target(state,handle)!;store.lifecycle_published=latest;
}
// Idle poll after a batch whose focus events owned activation: query native
// activation once and announce only what dispatch left unannounced.
fn void? reconcile_native_activation(State* state,observed_windows::AnyWindowHandle handle) @private
{
    observed_windows::Record* record=target(state,handle)!;
    observed_windows::WindowPropertyStore* store=observed_windows::property_store(record);
    if(!store.lifecycle_deferred)return;
    store.lifecycle_deferred=false;
    if(!state.services.query || !store.lifecycle_published.known)return;
    platform::windowing::State native=state.services.query(state.driver.user,record.desktop.target)!;
    if(!native.valid())return platform::windowing::INVALID_STATE~;
    (void)target(state,handle)!;store.lifecycle.active=native.active;
    if(native.active==store.lifecycle_published.active)return;
    {
        observed_windows::Context context=observed_windows::begin_context(handle)!;defer observed_windows::end_context(context);
        context.activation_changed(native.active)!;
    }
    (void)target(state,handle)!;store.lifecycle_published.active=native.active;
}
fn void? collect_host_properties(State* state,observed_windows::AnyWindowHandle handle,uint interest,bool cached,observed_windows::WindowProperties* output) @private
{
    observed_windows::Record* record=target(state,handle)!;
    observed_windows::WindowPropertyStore* store=observed_windows::property_store(record);
    observed_windows::WindowProperties* next=mem::new(observed_windows::WindowProperties);defer mem::free(next);*next=*output;
    observed_windows::NativePropertySample sample=store.sample;
    if(cached && state.pending_poll && same_dpi_window(state.pending_window,handle))sample=store.held_sample;
    if(interest&5)
    {
        if(!cached || !sample.known)
        {
            if(!state.services.query)return platform::windowing::UNAVAILABLE~;
            platform::windowing::State native=state.services.query(state.driver.user,record.desktop.target)!;
            if(!native.valid())return platform::windowing::INVALID_STATE~;
            (void)target(state,handle)!;
            sample={.known=true,.visible=native.visible,.minimized=native.minimized,.display=native.display_storage,.display_length=native.display_length};
        }
        if(interest&1){next.visibility_known=true;next.visibility=sample.visible&&!sample.minimized ? observed_windows::WindowVisibility.VISIBLE:observed_windows::WindowVisibility.HIDDEN;}
        if(interest&4)
        {
            observed_displays::Snapshot* displays=mem::new(observed_displays::Snapshot);defer mem::free(displays);
            property_displays_reader(displays)!;if(!displays.valid())return observed_displays::INVALID_SNAPSHOT~;
            next.display_known=true;next.display={.awareness=displays.awareness};
            foreach(info:displays.entries[:displays.length])
            {
                if(info.name_length!=sample.display_length)continue;
                bool same=true;for(uint i=0;i<info.name_length;i++)if(info.name_storage[i]!=sample.display[i]){same=false;break;}
                if(same){next.display.present=true;next.display.info=info;break;}
            }
        }
    }
    if(interest&2)
    {
        observed_prefs::Snapshot preferences=observed_prefs::snapshot()!;
        next.appearance_known=true;next.appearance=preferences.appearance==observed_prefs::Appearance.DARK ? observed_windows::WindowAppearance.DARK:observed_windows::WindowAppearance.LIGHT;
    }
    (void)target(state,handle)!;if(!next.valid())return observed_windows::INVALID_WINDOW_PROPERTY~;*output=*next;
}
fn void? property_source(void* user,observed_windows::AnyWindowHandle handle,uint interest,observed_windows::WindowProperties* output) @private
{
    State* state=user;
    // The checked Host owns all records and removes them before freeing State.
    (void)target(state,handle)!;bool busy=state.busy;state.busy=true;defer state.busy=busy;
    collect_host_properties(state,handle,interest,false,output)!;
}
fn void bind_property_source(State* state,observed_windows::AnyWindowHandle handle) @private
{
    observed_windows::WindowPropertyStore* store=observed_windows::property_store(observed_windows::access(handle)!!);
    store.user=state;store.reader=&property_source;
}
fn void? publish_host_properties(State* state,observed_windows::AnyWindowHandle handle,bool cached=true,uint explicit_interest=0) @private
{
    uint interest=observed_windows::property_interest(handle)|explicit_interest;
    if(!interest)return;
    observed_windows::Record* record=target(state,handle)!;
    observed_windows::WindowProperties* next=mem::new(observed_windows::WindowProperties);defer mem::free(next);*next=observed_windows::property_store(record).value;
    {
        bool busy=record.desktop_busy;record.desktop_busy=true;defer record.desktop_busy=busy;
        collect_host_properties(state,handle,interest,cached,next)!;
    }
    // No publication or held input/ticket consumption precedes full admission.
    (void)target(state,handle)!;observed_windows::commit_properties(handle,next,interest)!;
}
fn observed_windows::WindowProperties? Host.refresh_window_properties(&self,observed_windows::AnyWindowHandle handle)
{
    State* state=host_state(self)!;(void)target(state,handle)!;
    if(state.windows.app.global_mutating)return gpui::GLOBAL_BUSY~;
    state.busy=true;defer state.busy=false;
    publish_host_properties(state,handle,false,7)!;return observed_windows::property_store(target(state,handle)!).value;
}
fn void? publish_property_appearance(State* state,observed_windows::AnyWindowHandle handle,observed_prefs::Snapshot snapshot) @private
{
    if(!(observed_windows::property_interest(handle)&2))return;
    observed_windows::WindowProperties next=observed_windows::property_store(target(state,handle)!).value;
    next.appearance_known=true;next.appearance=snapshot.appearance==observed_prefs::Appearance.DARK ? observed_windows::WindowAppearance.DARK:observed_windows::WindowAppearance.LIGHT;
    observed_windows::commit_properties(handle,&next,2)!;
}
