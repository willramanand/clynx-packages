// App facade adapts pinned GPUI app.rs restart/set_restart_path/quit_mode/
// cursor_hide_mode/system notifications/jump list and Windows platform.rs
// keyboard_layout, should_auto_hide_scrollbars, set_app_identity,
// register_url_scheme, prevent_idle_sleep, power_mode, thermal_state and
// destination_list.rs (f0d896f2c18a543335eb155f729d36b624695591),
// Zed Industries, Apache-2.0. Checked bounded C3 runtime state is original.
module platform::application;
import gpui @public, gpui::action, gpui::deferred_app, gpui::deferred_values, text::unicode;
fn FacadeState*? facade_state(Runtime* runtime) @private
{
    State* state=runtime_state(runtime)!;
    if (!state.facade) return UNAVAILABLE~;
    return state.facade;
}
fn void open_facade(State* state,FacadeDriver driver) @private
{
    FacadeState* facade=mem::new(FacadeState);
    facade.driver=driver; facade.cursor_hide_mode=CursorHideMode.ON_TYPING_AND_ACTION;
    if (driver.packaged) facade.packaged=driver.packaged();
    if (driver.layout_serial) facade.layout_serial=driver.layout_serial();
    if (driver.shutdown) facade_users++;
    state.facade=facade;
}
// The native notifier, response queue and apartment are shared by every
// Runtime in the process (main thread); only the last open facade shuts them.
uint facade_users @private;
// Close never hides posted toasts (pinned drops handles); it releases every
// native handle and power request this Runtime still owns.
fn void? close_facade(State* state) @private
{
    FacadeState* facade=state.facade; if (!facade) return;
    cancel_restart(state)!;
    FacadeDriver driver=facade.driver;
    foreach (&slot : facade.idle) { if (slot.request && driver.idle_close) driver.idle_close(slot.request); *slot={}; }
    foreach (&toast : facade.toasts) { if (toast.toast && driver.toast_release) driver.toast_release(toast.toast); *toast={}; }
    if (driver.shutdown)
    {
        if (facade_users) facade_users--;
        if (!facade_users) driver.shutdown();
    }
    mem::free(facade); state.facade=null;
}

fn void? cancel_restart(State* state) @private
{
    if (!state.facade) return;
    FacadeState* facade=state.facade;
    facade.restart_deferred.cancel()!;
    facade.restart_pending=false; facade.restart_due=false; facade.restart_observers_due=false;
}
// Quit policy. QuitMode.DEFAULT is LAST_WINDOW_CLOSED off macOS (app.rs:3294-3297).
fn void? Runtime.set_quit_mode(&self,QuitMode mode)
{
    FacadeState* facade=facade_state(self)!;
    if ((uint)mode>(uint)QuitMode.EXPLICIT) return INVALID_ARGUMENT~;
    facade.quit_mode=mode;
}
fn QuitMode? Runtime.quit_mode(&self) => facade_state(self)!.quit_mode;
// Host calls this after removing a window. True when a quit was requested.
fn bool? Runtime.quit_if_last_window_closed(&self)
{
    FacadeState* facade=facade_state(self)!;
    if (facade.quit_mode==QuitMode.EXPLICIT) return false;
    if (self.app.window_count()!) return false;
    return self.request_quit()!;
}
fn void? Runtime.set_cursor_hide_mode(&self,CursorHideMode mode)
{
    FacadeState* facade=facade_state(self)!;
    if ((uint)mode>(uint)CursorHideMode.ON_TYPING_AND_ACTION) return INVALID_ARGUMENT~;
    facade.cursor_hide_mode=mode;
}
fn CursorHideMode? Runtime.cursor_hide_mode(&self) => facade_state(self)!.cursor_hide_mode;
// Windows reports a constant nominal state (W:562-566); no change source.
fn ThermalState? Runtime.thermal_state(&self) { facade_state(self)!; return ThermalState.NOMINAL; }
// Pinned Windows returns "register_url_scheme unimplemented" (W:1130).
// No registry write. OPEN_URLS callbacks are stored but never fired.
fn void? Runtime.register_url_scheme(&self,String scheme) { facade_state(self)!; return UNSUPPORTED~; }
fn void? Runtime.play_system_bell(&self)
{
    FacadeState* facade=facade_state(self)!;
    if (!facade.driver.beep) return UNSUPPORTED~;
    facade.driver.beep();
}
// UISettings errors read as false, matching pinned W:1703.
fn bool? Runtime.should_auto_hide_scrollbars(&self)
{
    FacadeState* facade=facade_state(self)!;
    return facade.driver.auto_hide && facade.driver.auto_hide()==1;
}
fn PowerMode? Runtime.power_mode(&self)
{
    State* state=runtime_state(self)!; FacadeState* facade=facade_state(self)!;
    if (!facade.driver.power_mode) return UNSUPPORTED~;
    return facade.driver.power_mode(state.power_source);
}
fn KeyboardLayout unknown_layout() @private
{
    KeyboardLayout layout; String unknown="unknown";
    foreach (i,c : unknown) { layout.id_storage[i]=c; layout.name_storage[i]=c; }
    layout.id_length=7; layout.name_length=7; return layout;
}
// Any failure (no id, no registry name, invalid UTF-16) is "unknown" like
// pinned WindowsKeyboardLayout::unknown.
fn KeyboardLayout? Runtime.keyboard_layout(&self)
{
    FacadeState* facade=facade_state(self)!;
    if (!facade.driver.layout) return unknown_layout();
    RawLayout raw;
    if (facade.driver.layout(&raw)!=1 || raw.id_length>raw.id.len || raw.name_length>raw.name.len) return unknown_layout();
    KeyboardLayout layout;
    usz? id=utf16_to_utf8(raw.id[:raw.id_length],&layout.id_storage);
    usz? name=utf16_to_utf8(raw.name[:raw.name_length],&layout.name_storage);
    if (catch id) return unknown_layout();
    if (catch name) return unknown_layout();
    layout.id_length=(uint)id; layout.name_length=(uint)name;
    if (!layout.id_length || !unicode::single_line(layout.id()) || !unicode::single_line(layout.name())) return unknown_layout();
    return layout;
}

// AUMID: process-scoped, no registry here. Rejects `\` (registry path in
// show_system_notification), controls and >128 UTF-16 units (MS AUMID limit).
fn void? Runtime.set_app_identity(&self,String identifier,String name)
{
    FacadeState* facade=facade_state(self)!;
    admit_line(identifier,APP_ID_BYTES)!; admit_line(name,APP_NAME_BYTES)!;
    if (!identifier.len || !name.len || identifier.contains_char('\\')) return INVALID_ARGUMENT~;
    if (utf16_units(identifier)>APP_ID_UNITS) return LIMIT_EXCEEDED~;
    // Packaged processes already carry an AUMID (W:898-914).
    if (facade.packaged) return;
    if (!facade.driver.identity) return UNSUPPORTED~;
    facade.driver.identity(identifier)!;
    foreach (i,c : identifier) facade.app_id[i]=c;
    foreach (i,c : name) facade.app_name[i]=c;
    facade.app_id_length=(uint)identifier.len; facade.app_name_length=(uint)name.len; facade.has_identity=true;
}

// Idle sleep: explicit guard release; Runtime.close releases the rest.
fn IdleSleepGuard? Runtime.prevent_idle_sleep(&self,String reason)
{
    FacadeState* facade=facade_state(self)!;
    admit_line(reason,IDLE_REASON_BYTES)!;
    if (!facade.driver.idle_open || !facade.driver.idle_close) return UNSUPPORTED~;
    if (facade.idle_generation==ulong::max) return GENERATION_EXHAUSTED~;
    foreach (index,&slot : facade.idle)
    {
        if (slot.request) continue;
        void* request=facade.driver.idle_open(reason)!;
        if (!request) return PLATFORM_FAILED~;
        slot.request=request; slot.generation=++facade.idle_generation;
        return {self,self.identity,slot.generation,(uint)index};
    }
    return LIMIT_EXCEEDED~;
}
fn void? IdleSleepGuard.release(&self)
{
    if (!self.runtime || !self.generation) return STALE_GUARD~;
    FacadeState* facade=facade_state(self.runtime)!;
    if (self.identity!=self.runtime.identity || self.slot>=IDLE_GUARD_LIMIT) return STALE_GUARD~;
    IdleSlot* slot=&facade.idle[self.slot];
    if (!slot.request || slot.generation!=self.generation) return STALE_GUARD~;
    void* request=slot.request; *slot={}; *self={};
    facade.driver.idle_close(request);
}

// Restart (app.rs:2069-2093): RESTART observers, take path/arguments, then a
// deferred spawn (W:633-692) followed by the native quit post. Callable from
// any callback: observers that cannot run inside the active callback run at
// the spawn, and a spawn flushed inside a callback finishes on the next poll.
fn bool ends_with_exe(String path) @private
{
    if (path.len<4) return false;
    String tail=path[path.len-4..];
    return tail[0]=='.' && (tail[1]|0x20)=='e' && (tail[2]|0x20)=='x' && (tail[3]|0x20)=='e';
}
// Only .exe targets: Start-Process on .cmd/.bat hands the arguments to cmd.exe,
// which re-parses `&`/`|` inside the quoted list (command injection).
fn void? Runtime.set_restart_path(&self,String path)
{
    FacadeState* facade=facade_state(self)!;
    admit_line(path,RESTART_PATH_BYTES)!;
    if (path.len && !ends_with_exe(path)) return INVALID_ARGUMENT~;
    foreach (i,c : path) facade.restart_path[i]=c;
    facade.restart_path_length=(uint)path.len;
}
fn void? Runtime.set_restart_arguments(&self,String[] arguments)
{
    FacadeState* facade=facade_state(self)!;
    char[] scratch=mem::new_array(char,RESTART_ENCODED_BYTES); defer mem::free(scratch.ptr);
    usz length=encode_restart_arguments(arguments,scratch)!;
    facade.restart_arguments[:length]=scratch[:length];
    facade.restart_arguments_length=(uint)length;
}
fn void? run_restart(Runtime* runtime,State* state) @private
{
    FacadeState* facade=state.facade;
    bool observers=facade.restart_observers_due;
    facade.restart_due=false; facade.restart_observers_due=false;
    defer facade.restart_pending=false;
    if (state.phase!=Phase.STARTING && state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    if (observers)
    {
        if (catch error=invoke(runtime,{CallbackKind.RESTART,(gpui::action::Id)0})) { state.last_error=error; return error~; }
    }
    facade.pending_path[:facade.restart_path_length]=facade.restart_path[:facade.restart_path_length];
    facade.pending_path_length=facade.restart_path_length;
    facade.pending_arguments[:facade.restart_arguments_length]=facade.restart_arguments[:facade.restart_arguments_length];
    facade.pending_arguments_length=facade.restart_arguments_length;
    facade.restart_path_length=0; facade.restart_arguments_length=0;
    String path=(String)facade.pending_path[:facade.pending_path_length];
    String arguments=(String)facade.pending_arguments[:facade.pending_arguments_length];
    if (catch error=facade.driver.restart(path,arguments)) { state.last_error=error; return error~; }
    if (state.quit_posted) return;
    if (catch error=state.quit()) { state.last_error=error; return error~; }
    state.quit_posted=true;
}
fn void? spawn_restart(deferred_values::View{QuitCapture} capture,gpui::App* app) @private
{
    QuitCapture value=capture.read()!;
    State* state=runtime_state(value.runtime)!;
    if (value.identity!=value.runtime.identity || value.runtime.app!=app) return CLOSED~;
    FacadeState* facade=state.facade; if (!facade) return CLOSED~;
    facade.restart_deferred={};
    // Flushed inside a callback: keep the restart and finish on the next poll.
    if (state.busy) { facade.restart_due=true; return; }
    run_restart(value.runtime,state)!;
}
fn bool? Runtime.restart(&self)
{
    State* state=runtime_state(self)!;
    FacadeState* facade=facade_state(self)!;
    if (state.phase!=Phase.STARTING && state.phase!=Phase.RUNNING) return INVALID_PHASE~;
    if (facade.restart_pending || state.quit_posted) return false;
    if (!facade.driver.restart) return UNSUPPORTED~;
    // Pending first: an observer that calls restart again coalesces.
    facade.restart_pending=true;
    if (state.busy)
    {
        facade.restart_observers_due=true;
    }
    else if (catch error=invoke(self,{CallbackKind.RESTART,(gpui::action::Id)0}))
    {
        facade.restart_pending=false; return error~;
    }
    gpui::Deferred? deferred=deferred_app::schedule{QuitCapture}(self.app,{self,self.identity},&spawn_restart);
    if (catch error=deferred) { facade.restart_pending=false; facade.restart_observers_due=false; return error~; }
    facade.restart_deferred=deferred;
    return true;
}

// System notifications (system_notifications.rs). Registry write (HKCU
// AppUserModelId DisplayName, unpackaged only) happens in the native notifier
// open, reached only from this explicit call.
const TOAST_XML_BYTES @private=49152;
const TOAST_XML_UNITS @private=32766;
fn void? admit_notification(SystemNotification* notification) @private
{
    admit_line(notification.tag,NOTIFICATION_TAG_BYTES)!;
    if (!notification.tag.len) return INVALID_ARGUMENT~;
    admit_text(notification.title,NOTIFICATION_TEXT_BYTES)!; admit_text(notification.body,NOTIFICATION_TEXT_BYTES)!;
    if (!unicode::multiline(notification.title) || !unicode::multiline(notification.body)) return INVALID_ARGUMENT~;
    if (notification.actions.len>NOTIFICATION_ACTION_LIMIT) return LIMIT_EXCEEDED~;
    foreach (action : notification.actions)
    {
        admit_line(action.id,NOTIFICATION_ACTION_BYTES)!; admit_line(action.label,NOTIFICATION_ACTION_BYTES)!;
        if (!action.id.len || !action.label.len) return INVALID_ARGUMENT~;
    }
}
fn usz? toast_xml(SystemNotification* notification,char[] output) @private
{
    TextWriter writer={output,0};
    writer.text("<toast><visual><binding template=\"ToastGeneric\"><text>")!;
    writer.xml(notification.title)!; writer.text("</text><text>")!; writer.xml(notification.body)!;
    writer.text("</text></binding></visual>")!;
    if (notification.actions.len)
    {
        writer.text("<actions>")!;
        foreach (action : notification.actions)
        {
            writer.text("<action content=\"")!; writer.xml(action.label)!;
            writer.text("\" arguments=\"")!; writer.xml(action.id)!; writer.text("\"/>")!;
        }
        writer.text("</actions>")!;
    }
    writer.text("<audio silent=\"true\"/></toast>")!;
    if (utf16_units(writer.view())>TOAST_XML_UNITS) return LIMIT_EXCEEDED~;
    return writer.length;
}
fn ActiveToast* find_toast(FacadeState* facade,String tag) @private
{
    foreach (&toast : facade.toasts) if (toast.toast && same_text((String)toast.tag[:toast.tag_length],tag)) return toast;
    return null;
}
fn void retire_toast(FacadeState* facade,ActiveToast* toast,bool hide) @private
{
    void* handle=toast.toast; *toast={};
    if (hide && facade.driver.toast_hide) (void)facade.driver.toast_hide(handle);
    if (facade.driver.toast_release) facade.driver.toast_release(handle);
}
// A full table evicts the oldest handle without hiding it; a later activation
// of that toast is then dropped as unknown.
fn void? Runtime.show_system_notification(&self,SystemNotification notification)
{
    FacadeState* facade=facade_state(self)!;
    admit_notification(&notification)!;
    if (!facade.driver.toast_open || !facade.driver.toast_show) return UNSUPPORTED~;
    // Pinned logs and skips; explicit fault here.
    if (!facade.packaged && !facade.has_identity) return MISSING_APP_IDENTITY~;
    char[16] hashed=hash_tag(notification.tag);
    foreach (&toast : facade.toasts)
        if (toast.toast && same_text((String)toast.hashed[..],(String)hashed[..]) && !same_text((String)toast.tag[:toast.tag_length],notification.tag)) return INVALID_ARGUMENT~;
    char[] xml=mem::new_array(char,TOAST_XML_BYTES); defer mem::free(xml.ptr);
    usz length=toast_xml(&notification,xml)!;
    if (!facade.notifier_ready)
    {
        facade.driver.toast_open(facade.packaged,(String)facade.app_id[:facade.app_id_length],(String)facade.app_name[:facade.app_name_length])!;
        facade.notifier_ready=true;
    }
    ActiveToast* previous=find_toast(facade,notification.tag);
    if (previous) retire_toast(facade,previous,true);
    void* handle=facade.driver.toast_show((String)xml[:length],(String)hashed[..])!;
    if (!handle) return PLATFORM_FAILED~;
    ActiveToast* slot=null; ulong oldest=ulong::max;
    foreach (&toast : facade.toasts)
    {
        if (!toast.toast) { slot=toast; break; }
        if (toast.sequence<oldest) { oldest=toast.sequence; slot=toast; }
    }
    if (slot.toast) retire_toast(facade,slot,false);
    slot.hashed=hashed; slot.toast=handle; slot.sequence=++facade.toast_sequence;
    foreach (i,c : notification.tag) slot.tag[i]=c;
    slot.tag_length=(uint)notification.tag.len;
}
// Unknown tags are a no-op (pinned dismiss).
fn void? Runtime.dismiss_system_notification(&self,String tag)
{
    FacadeState* facade=facade_state(self)!;
    admit_line(tag,NOTIFICATION_TAG_BYTES)!;
    ActiveToast* toast=find_toast(facade,tag);
    if (toast) retire_toast(facade,toast,true);
}
// Valid only inside a NOTIFICATION_RESPONSE callback.
fn NotificationResponse? Runtime.notification_response(&self)
{
    FacadeState* facade=facade_state(self)!;
    if (!facade.response_active) return STALE_CALLBACK~;
    return facade.response;
}
// OS activation arguments are untrusted: bounded, strict UTF-16, no NUL,
// single line, and the hashed tag must name a live toast.
fn bool admit_response(FacadeState* facade,RawResponse* raw,NotificationResponse* output) @private
{
    *output={};
    if (raw.truncated || raw.length>raw.units.len) return false;
    ActiveToast* match=null;
    foreach (&toast : facade.toasts) if (toast.toast && same_text((String)toast.hashed[..],(String)raw.tag[..])) { match=toast; break; }
    if (!match) return false;
    usz? length=utf16_to_utf8(raw.units[:raw.length],&output.action_storage);
    if (catch length) return false;
    output.action_length=(uint)length;
    if (!unicode::single_line(output.action_id())) return false;
    output.tag_storage[:match.tag_length]=match.tag[:match.tag_length];
    output.tag_length=match.tag_length; output.has_action=output.action_length>0;
    return true;
}

// Dock menu / jump list (destination_list.rs). Dock actions arrive as
// `--dock-action N` command-line indices: bounds-checked when queued and
// again when delivered as COMMAND events.
fn void? admit_dock(DockMenuItem[] items) @private
{
    if (items.len>DOCK_MENU_LIMIT) return LIMIT_EXCEEDED~;
    foreach (item : items) { admit_line(item.name,DOCK_NAME_BYTES)!; if (!item.name.len) return INVALID_ARGUMENT~; }
}
fn void store_dock(FacadeState* facade,DockMenuItem[] items) @private
{
    foreach (i,item : items)
    {
        DockEntry* entry=&facade.dock[i];
        foreach (j,c : item.name) entry.name[j]=c;
        entry.name_length=(uint)item.name.len; entry.action=item.action;
    }
    facade.dock_count=(uint)items.len;
}
fn uint? admit_entry(JumpListEntry entry) @private
{
    if (!entry.paths.len) return INVALID_ARGUMENT~;
    if (entry.paths.len>JUMP_PATH_LIMIT) return LIMIT_EXCEEDED~;
    uint units=(uint)entry.paths.len-1; uint bytes;
    foreach (path : entry.paths)
    {
        admit_line(path,JUMP_PATH_BYTES)!;
        // Quotes would split the "path" argument list (argument injection).
        if (!path.len || path.contains_char('"')) return INVALID_ARGUMENT~;
        units+=utf16_units(path); bytes+=(uint)path.len;
    }
    // Description carries paths joined by LF and must fit INFOTIPSIZE.
    if (units>=JUMP_DESCRIPTION_UNITS) return LIMIT_EXCEEDED~;
    return bytes;
}
fn void? store_entries(FacadeState* facade,JumpListEntry[] entries) @private
{
    if (entries.len>JUMP_ENTRY_LIMIT) return LIMIT_EXCEEDED~;
    usz total;
    foreach (entry : entries) total+=admit_entry(entry)!;
    if (total>JUMP_STORAGE_BYTES) return LIMIT_EXCEEDED~;
    uint used;
    foreach (i,entry : entries)
    {
        StoredJumpEntry* stored=&facade.jump_entries[i];
        foreach (j,path : entry.paths)
        {
            facade.jump_storage[used:path.len]=path[..];
            stored.starts[j]=used; stored.lengths[j]=(uint)path.len; used+=(uint)path.len;
        }
        stored.count=(uint)entry.paths.len;
    }
    facade.jump_count=(uint)entries.len; facade.jump_used=used;
}
fn String stored_path(FacadeState* facade,uint entry,uint index) @private
{
    StoredJumpEntry* stored=&facade.jump_entries[entry];
    return (String)facade.jump_storage[stored.starts[index]:stored.lengths[index]];
}
// Splits one removed description (paths joined by LF) into caller storage.
fn bool admit_removed(RemovedJumpList* removed,ushort[] units) @private
{
    if (removed.count>=JUMP_REMOVED_LIMIT) return false;
    usz used=removed.used;
    usz? length=utf16_to_utf8(units,removed.storage[used..]);
    if (catch length) return false;
    String text=(String)removed.storage[used:length];
    uint first=removed.count?removed.first[removed.count-1]+removed.path_counts[removed.count-1]:0;
    uint count; usz start;
    for (usz i=0;i<=text.len;i++)
    {
        if (i<text.len && text[i]!='\n') continue;
        String path=text[start:i-start];
        if (count>=JUMP_PATH_LIMIT || !path.len || !unicode::single_line(path) || path.contains_char('"')) return false;
        removed.starts[first+count]=(uint)(used+start); removed.lengths[first+count]=(uint)path.len;
        count++; start=i+1;
    }
    removed.first[removed.count]=first; removed.path_counts[removed.count]=count; removed.count++;
    removed.used=(uint)(used+length);
    return true;
}
fn bool removed_contains(RemovedJumpList* removed,FacadeState* facade,uint entry) @private
{
    StoredJumpEntry* stored=&facade.jump_entries[entry];
    for (uint i=0;i<removed.count;i++)
    {
        if (removed.path_counts[i]!=stored.count) continue;
        bool equal=true;
        for (uint j=0;j<stored.count && equal;j++) equal=same_text(removed.path(i,j)!!,stored_path(facade,entry,j));
        if (equal) return true;
    }
    return false;
}
fn String file_name(String path) @private
{
    usz end=path.len;
    while (end && (path[end-1]=='\\' || path[end-1]=='/')) end--;
    usz start=end;
    while (start && path[start-1]!='\\' && path[start-1]!='/') start--;
    String name=path[start:end-start];
    if (!name.len || name[name.len-1]==':') return path;
    return name;
}
// Pinned writes "path"; trailing backslashes are doubled so a path ending in
// `\` cannot escape its closing quote (paths never contain quotes).
fn void? quote_path(TextWriter* writer,String path) @private
{
    writer.put('"')!; writer.text(path)!;
    usz trailing; while (trailing<path.len && path[path.len-1-trailing]=='\\') trailing++;
    writer.repeat('\\',trailing)!; writer.put('"')!;
}
fn String build_slice(TextWriter* writer,usz start) @private => (String)writer.output[start:writer.length-start];
fn void? commit_jump_list(FacadeState* facade,RemovedJumpList* removed) @private
{
    FacadeDriver driver=facade.driver;
    if (!driver.jump_begin || !driver.jump_commit || !driver.jump_abort) return UNSUPPORTED~;
    RemovedJumpList* scratch_removed=null;
    if (!removed) { scratch_removed=mem::new(RemovedJumpList); removed=scratch_removed; }
    defer if (scratch_removed) mem::free(scratch_removed);
    *removed={};
    RawRemoved* raw=mem::new(RawRemoved); defer mem::free(raw);
    void* list=driver.jump_begin(raw)!;
    if (!list) return PLATFORM_FAILED~;
    bool consumed=false;
    defer if (!consumed) driver.jump_abort(list);
    if (raw.overflow || raw.count>JUMP_REMOVED_LIMIT) removed.rejected++;
    for (uint i=0;i<raw.count && i<JUMP_REMOVED_LIMIT;i++)
    {
        uint length=raw.lengths[i];
        if (length>=JUMP_DESCRIPTION_UNITS || !admit_removed(removed,raw.units[i*JUMP_DESCRIPTION_UNITS:length])) removed.rejected++;
    }
    facade.rejected_inputs+=removed.rejected;
    // Worst case per link: arguments, LF description and title of one entry.
    char[] text=mem::new_array(char,(sz)facade.jump_used*4+JUMP_ENTRY_LIMIT*JUMP_PATH_LIMIT*6+DOCK_MENU_LIMIT*32+64);
    defer mem::free(text.ptr);
    TextWriter writer={text,0};
    JumpLink[JUMP_ENTRY_LIMIT] recent; uint recent_count;
    for (uint entry=0;entry<facade.jump_count;entry++)
    {
        if (removed_contains(removed,facade,entry)) continue;
        StoredJumpEntry* stored=&facade.jump_entries[entry];
        usz start=writer.length;
        for (uint j=0;j<stored.count;j++) { if (j) writer.put(' ')!; quote_path(&writer,stored_path(facade,entry,j))!; }
        String arguments=build_slice(&writer,start); start=writer.length;
        for (uint j=0;j<stored.count;j++) { if (j) writer.put('\n')!; writer.text(stored_path(facade,entry,j))!; }
        String description=build_slice(&writer,start); start=writer.length;
        for (uint j=0;j<stored.count;j++) { if (j) writer.text(", ")!; writer.text(file_name(stored_path(facade,entry,j)))!; }
        String title=build_slice(&writer,start);
        recent[recent_count++]={arguments.ptr,(uint)arguments.len,description.ptr,(uint)description.len,title.ptr,(uint)title.len,1};
    }
    JumpLink[DOCK_MENU_LIMIT] tasks;
    for (uint i=0;i<facade.dock_count;i++)
    {
        String name=(String)facade.dock[i].name[:facade.dock[i].name_length];
        usz start=writer.length;
        writer.text("--dock-action ")!; writer.number(i)!;
        String arguments=build_slice(&writer,start);
        String description=same_text(name,"New Window")?"Opens a new window":name;
        tasks[i]={arguments.ptr,(uint)arguments.len,description.ptr,(uint)description.len,name.ptr,(uint)name.len,0};
    }
    consumed=true;
    driver.jump_commit(list,recent[:recent_count],tasks[:facade.dock_count])!;
}
// Pinned set_dock_menus re-commits with the stored recent workspaces.
fn void? Runtime.set_dock_menu(&self,DockMenuItem[] items)
{
    FacadeState* facade=facade_state(self)!;
    admit_dock(items)!;
    store_dock(facade,items);
    commit_jump_list(facade,null)!;
}
// Synchronous on the main STA (pinned: background executor). `removed`
// receives copied, validated user-removed entries; invalid OS entries are
// counted in `removed.rejected` and never matched.
fn void? Runtime.update_jump_list(&self,DockMenuItem[] items,JumpListEntry[] entries,RemovedJumpList* removed=null)
{
    FacadeState* facade=facade_state(self)!;
    admit_dock(items)!;
    store_entries(facade,entries)!;
    store_dock(facade,items);
    commit_jump_list(facade,removed)!;
}
fn void? Runtime.perform_dock_menu_action(&self,uint index)
{
    FacadeState* facade=facade_state(self)!;
    if (index>=facade.dock_count) return INVALID_ARGUMENT~;
    if (facade.dock_queue_count>=DOCK_ACTION_QUEUE) return EVENT_QUEUE_FULL~;
    facade.dock_queue[facade.dock_queue_count++]=index;
}

fn uint? poll_facade(Runtime* runtime,State* state) @private
{
    FacadeState* facade=state.facade; if (!facade) return 0;
    uint delivered;
    if (facade.restart_due) run_restart(runtime,state)!;
    if (facade.driver.layout_serial)
    {
        ulong serial=facade.driver.layout_serial();
        // Changes since the last poll coalesce into one notification.
        if (serial!=facade.layout_serial)
        {
            facade.layout_serial=serial; delivered++;
            (void)invoke(runtime,{CallbackKind.KEYBOARD_LAYOUT_CHANGE,(gpui::action::Id)0})!;
        }
    }
    uint actions=facade.dock_queue_count;
    for (uint i=0;i<actions;i++)
    {
        uint index=facade.dock_queue[0];
        for (uint j=1;j<facade.dock_queue_count;j++) facade.dock_queue[j-1]=facade.dock_queue[j];
        facade.dock_queue_count--;
        if (index>=facade.dock_count) { facade.rejected_inputs++; continue; }
        delivered++;
        (void)invoke(runtime,{CallbackKind.COMMAND,facade.dock[index].action})!;
    }
    if (!facade.driver.response_count || !facade.driver.response_next) return delivered;
    uint pending;
    uint? count=facade.driver.response_count();
    if (catch error=count) { state.last_error=error; return error~; }
    pending=count;
    if (pending>ACTIVE_NOTIFICATION_LIMIT) pending=ACTIVE_NOTIFICATION_LIMIT;
    for (uint i=0;i<pending;i++)
    {
        RawResponse raw;
        facade.driver.response_next(&raw)!;
        if (!admit_response(facade,&raw,&facade.response)) { facade.rejected_inputs++; continue; }
        delivered++;
        facade.response_active=true;
        bool? result=invoke(runtime,{CallbackKind.NOTIFICATION_RESPONSE,(gpui::action::Id)0});
        facade.response_active=false; facade.response={};
        (void)result!;
    }
    return delivered;
}
