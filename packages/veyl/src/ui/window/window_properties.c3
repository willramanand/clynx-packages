// Selected GPUI window.rs/context.rs property services at Zed
// f0d896f2c18a543335eb155f729d36b624695591, Apache-2.0.
// Public getters take explicit readonly fresh copied samples when Host-bound;
// they neither subscribe nor overwrite queued observer history. A callback's
// immutable change.state can precede its current getter. Portable unbound state
// has known flags and specific getters return PROPERTY_UNAVAILABLE until set.
// Notifications commit validated copied values, then deliver at App.flush
// (explicit bounded C3 timing adaptation). Source-style pending visibility is
// coalesced through that boundary; returning to its baseline cancels the notice.
// App/registry/window/capture headers keep their documented address lifetimes.
module ui::windows;
import gpui @public,platform::windowing @public;
alias PropertyReader @private=fn void?(void* user,AnyWindowHandle handle,uint interest,WindowProperties* output);
struct NativePropertySample @private {bool known,visible,minimized;char[128] display;uint display_length;}
// Last queried native client geometry/activation and the copy last announced
// through bounds/activation observers (Host producer, desktop_properties.c3).
struct NativeLifecycleSample @private {bool known;platform::windowing::Bounds bounds;float scale;bool active,minimized,maximized,fullscreen;}
struct WindowPropertyStore @private
{WindowProperties value;NativePropertySample sample,held_sample;PropertyReader reader;void* user;bool reading;NativeLifecycleSample lifecycle,lifecycle_published;bool lifecycle_deferred;}
fn WindowPropertyStore* property_store(Record* record) @private
{if(!record.properties)record.properties=mem::new(WindowPropertyStore);return record.properties;}
fn uint property_interest(AnyWindowHandle handle) @private
{
    uint result=0;
    for(uint i=0;i<3;i++)if(gpui::has_window_notice_listener(handle.registry.app,window_route(handle),(gpui::WindowNoticeKind)(i+2)))result|=1u<<i;
    return result;
}
fn void merge_properties(WindowProperties* target,WindowProperties* candidate,uint mask) @private
{
    if(mask&1){target.visibility_known=candidate.visibility_known;target.visibility=candidate.visibility;}
    if(mask&2){target.appearance_known=candidate.appearance_known;target.appearance=candidate.appearance;}
    if(mask&4){target.display_known=candidate.display_known;target.display=candidate.display;}
}
fn uint changed_properties(WindowProperties* old,WindowProperties* next,uint mask) @private
{
    uint changed=mask&8;
    if((mask&1) && (old.visibility_known!=next.visibility_known || (next.visibility_known && old.visibility!=next.visibility)))changed|=1;
    if((mask&2) && (old.appearance_known!=next.appearance_known || (next.appearance_known && old.appearance!=next.appearance)))changed|=2;
    if((mask&4) && (old.display_known!=next.display_known || (next.display_known && !same_display(&old.display,&next.display))))changed|=4;
    return changed;
}
fn void? commit_properties(AnyWindowHandle handle,WindowProperties* value,uint mask,bool notify=true) @private
{
    Record* record=access(handle)!;
    if(record.remove_requested)return STALE_WINDOW~;
    if(handle.registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(!value || !value.valid() || (mask&~15u))return INVALID_WINDOW_PROPERTY~;
    WindowPropertyStore* store=property_store(record);WindowProperties merged=store.value;
    if(store.reading)return WINDOW_BUSY~;
    merge_properties(&merged,value,mask);
    gpui::WindowPropertyPlan plan;
    if(notify)plan=gpui::prepare_window_properties(handle.registry.app,window_route(handle),&store.value,&merged,changed_properties(&store.value,&merged,mask))!;
    defer gpui::cancel_window_property_plan(&plan);
    store.value=merged;gpui::publish_window_properties(handle.registry.app,&plan);
}
fn void? copy_properties(AnyWindowHandle handle,uint mask,WindowProperties* output) @private
{
    Record* record=access(handle)!;
    if(!record.properties){*output={};return;}
    WindowPropertyStore* store=record.properties;
    if(store.reading || handle.registry.mutating)return WINDOW_BUSY~;
    if(!store.reader){*output=store.value;return;}
    if(handle.registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    WindowProperties* next=mem::new(WindowProperties);defer mem::free(next);*next=store.value;
    {
        store.reading=true;defer store.reading=false;
        bool busy=record.desktop_busy;record.desktop_busy=true;defer record.desktop_busy=busy;
        store.reader(store.user,handle,mask,next)!;
    }
    // A private platform read never authorizes reuse of an unchecked Record.
    (void)access(handle)!;if(!next.valid())return INVALID_WINDOW_PROPERTY~;*output=*next;
}
fn void? read_properties(AnyWindowHandle handle,uint mask,bool notify) @private
{
    WindowProperties* next=mem::new(WindowProperties);defer mem::free(next);
    copy_properties(handle,mask,next)!;commit_properties(handle,next,mask,notify)!;
}
fn void? initialize_property_observer(AnyWindowHandle handle,WindowPropertyKind kind) @private
{
    Record* record=access(handle)!;(void)property_store(record);
    if((uint)kind>3)return INVALID_WINDOW_PROPERTY~;
    if(kind==WindowPropertyKind.BUTTON_LAYOUT)return;
    gpui::WindowNoticeKind notice=(gpui::WindowNoticeKind)((uint)kind+2);
    // The first subscription samples its explicit interest as a baseline.
    // Existing observers must not have a queued change silently overwritten.
    if(!gpui::has_window_notice_listener(handle.registry.app,window_route(handle),notice))read_properties(handle,1u<<(uint)kind,false)!;
}
fn WindowProperties? AnyWindowHandle.window_properties(self)
{
    WindowProperties* value=mem::new(WindowProperties);defer mem::free(value);copy_properties(self,7,value)!;return *value;
}
fn WindowVisibility? AnyWindowHandle.window_visibility(self)
{
    WindowProperties* value=mem::new(WindowProperties);defer mem::free(value);copy_properties(self,1,value)!;
    if(!value.visibility_known)return PROPERTY_UNAVAILABLE~;return value.visibility;
}
fn WindowAppearance? AnyWindowHandle.window_appearance(self)
{
    WindowProperties* value=mem::new(WindowProperties);defer mem::free(value);copy_properties(self,2,value)!;
    if(!value.appearance_known)return PROPERTY_UNAVAILABLE~;return value.appearance;
}
fn WindowDisplay? AnyWindowHandle.window_display(self)
{
    WindowProperties* value=mem::new(WindowProperties);defer mem::free(value);copy_properties(self,4,value)!;
    if(!value.display_known)return PROPERTY_UNAVAILABLE~;return value.display;
}
fn WindowProperties? Context.window_properties(self){(void)context_data(self)!;return self.handle.window_properties();}
fn WindowVisibility? Context.window_visibility(self){(void)context_data(self)!;return self.handle.window_visibility();}
fn WindowAppearance? Context.window_appearance(self){(void)context_data(self)!;return self.handle.window_appearance();}
fn WindowDisplay? Context.window_display(self){(void)context_data(self)!;return self.handle.window_display();}
fn void? Context.visibility_changed(self,WindowVisibility value)
{Record* record=context_data(self)!;WindowProperties next=property_store(record).value;next.visibility_known=true;next.visibility=value;commit_properties(self.handle,&next,1)!;}
fn void? Context.appearance_changed(self,WindowAppearance value)
{Record* record=context_data(self)!;WindowProperties next=property_store(record).value;next.appearance_known=true;next.appearance=value;commit_properties(self.handle,&next,2)!;}
fn void? Context.display_changed(self,WindowDisplay value)
{Record* record=context_data(self)!;WindowProperties next=property_store(record).value;next.display_known=true;next.display=value;commit_properties(self.handle,&next,4)!;}
fn void? Context.button_layout_changed(self)
{Record* record=context_data(self)!;WindowProperties next=property_store(record).value;commit_properties(self.handle,&next,8)!;}
fn void? AnyWindowHandle.visibility_changed(self,WindowVisibility value)
{Context context=begin_context(self)!;defer end_context(context);context.visibility_changed(value)!;}
fn void? AnyWindowHandle.appearance_changed(self,WindowAppearance value)
{Context context=begin_context(self)!;defer end_context(context);context.appearance_changed(value)!;}
fn void? AnyWindowHandle.display_changed(self,WindowDisplay value)
{Context context=begin_context(self)!;defer end_context(context);context.display_changed(value)!;}
fn void? AnyWindowHandle.button_layout_changed(self)
{Context context=begin_context(self)!;defer end_context(context);context.button_layout_changed()!;}
