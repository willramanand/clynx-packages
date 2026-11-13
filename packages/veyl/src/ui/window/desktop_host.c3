// Desktop lifecycle over the retained window registry and a private driver.
module gpui::desktop;
import gpui @public, ui::windows @public, ui::views, ui, input, platform::desktop @public, platform::wake @public, text::unicode,text,gpu;
alias windows=module ui::windows;
alias backend=module platform::desktop;
excuse { HOST_CLOSED, HOST_MOVED, HOST_BUSY, INVALID_OPTIONS }
enum Step { IDLE, INPUT, CLOSED, EMPTY }
// Host event/mouse positions are logical; input.size remains device client extent.
// Window/Tree dispatch consumes these events directly: do not normalize twice.
struct RoutedBatch { windows::AnyWindowHandle window; input::Batch input; }
// Keep registry tombstones in the address-stable Host through close; copied
// window handles may still perform checked failure while Host storage lives.
struct Host { Host* anchor; State* state; windows::Registry windows; bool closed; }
struct State @private { windows::Registry* windows; backend::Driver driver; backend::WindowServices services; input::Batch scratch; uint cursor; bool busy,pending_poll,pending_dpi_valid,preferences_dirty; DpiSnapshot pending_dpi; windows::AnyWindowHandle pending_window;
    text::SubpixelSettings text_settings;bool text_settings_sampled,text_settings_available;
    gpui::ActiveWindowProviderToken active_provider; }
fn State*? host_state(Host* host) @private
{
    if (!host || !host.anchor || host.closed) return HOST_CLOSED~;
    if (host.anchor != host) return HOST_MOVED~;
    windows::registry_ok(host.state.windows)!;
    if (host.state.busy) return HOST_BUSY~;
    return host.state;
}
fn void? Host.init(&self, gpui::App* app,gpu::BackendPreference preference=gpu::BackendPreference.AUTO)
{
    if(preference!=gpu::BackendPreference.AUTO && preference!=gpu::BackendPreference.WINDOWS_D3D12_FIRST)return INVALID_OPTIONS~;
    init_driver(self,app,backend::system_driver(preference),backend::system_window_services(preference))!;
}
fn void? init_driver(Host* host, gpui::App* app, backend::Driver driver,backend::WindowServices services={}) @private
{
    gpui::validate_app(app)!;
    if (host.anchor) return gpui::ALREADY_INITIALIZED~;
    if (!driver.open || !driver.close || !driver.poll || !driver.draw || !driver.key || !driver.text) return backend::UNAVAILABLE~;
    gpui::active_provider_room(app)!;
    // Registry and provider each own an explicit resource admission.
    if(app.live_resources>uint::max-2)return gpui::CAPACITY~;
    State* state=mem::new(State); defer catch mem::free(state);
    host.windows.init(app)!; state.windows=&host.windows; state.driver=driver; state.services=services;
    defer catch host.windows.close()!!;
    state.active_provider=gpui::attach_active_provider(app,state,&query_active_window)!;
    host.anchor=host; host.state=state;
}
fn windows::Record*? target(State* state, windows::AnyWindowHandle handle) @private
{
    windows::Record* record=windows::access(handle,state.windows.app)!;
    if (handle.registry != state.windows || !record.desktop.target) return windows::STALE_WINDOW~;
    return record;
}
fn void? Host.close(&self)
{
    State* state=host_state(self)!;
    // Validate the Host anchor before reading State; a copied Host may retain
    // the State pointer after its original has closed. Reject provider detach
    // before any record/native target retires.
    gpui::active_provider_detach_preflight(state.active_provider)!;
    state.busy=true; defer catch state.busy=false;
    state.windows.remove_all()!;state.pending_poll=false;state.pending_dpi_valid=false;state.pending_window={}; state.windows.close()!;
    gpui::detach_active_provider(state.active_provider);
    mem::free(state); self.state=null; self.closed=true;
}
fn windows::AnyWindowHandle? Host.open(&self, ui::views::AnyView* root, String title="GPUI C3", uint width=960, uint height=640)
{
    State* state=host_state(self)!;
    if (!root || !width || !height || width > 16384 || height > 16384 || title.len >= 255 || !unicode::valid_utf8(title)) return INVALID_OPTIONS~;
    foreach (byte : title) if (!byte) return INVALID_OPTIONS~;
    (void)root.id()!;
    if (root.registry.app != state.windows.app) return gpui::WRONG_APP~;
    state.busy=true; defer state.busy=false;
    ui::views::AnyView copy=root.clone()!; defer copy.dispose();
    windows::AnyWindowHandle handle=state.windows.create(&copy,{0,0,(float)width,(float)height})!;
    defer catch handle.remove()!!;
    void* native=state.driver.open(state.driver.user,title,width,height)!;
    if (!native) return backend::UNAVAILABLE~;
    windows::Record* record=windows::access(handle)!!;
    record.desktop={.driver=state.driver,.target=native,.needs_present=true};
    bind_property_source(state,handle);
    DpiSnapshot initial=capture_dpi(state,handle,{width,height})!;
    (void)prepare_dpi_layout(state,handle,initial,false)!;seed_native_lifecycle(handle);
    root.release()!;
    return handle;
}
fn windows::AnyWindowHandle handle_for(State* state, uint index) @private =>
    {state.windows,{state.windows.identity,state.windows.slots[index].generation,index+1},state.windows.slots[index].record.root.entity_type()!!};
fn Step? poll_one(State* state, uint index, RoutedBatch* output, bool wait=false, uint timeout=0) @private
{
    windows::AnyWindowHandle handle=handle_for(state,index);
    windows::Record* record=target(state,handle)!;
    if (record.desktop.pending.present()) return Step.IDLE;
    platform::wake::Signal signal;
    if (state.windows.app.background) signal=state.windows.app.background.signal;
    state.scratch={};
    ModalResult polled;
    record.desktop_busy=true;
    {
        defer record.desktop_busy=false;
        polled=poll_with_modal(state,handle,&state.scratch,wait,timeout,signal)!;
    }
    if(polled.captured)
    {
        state.pending_poll=true;state.pending_dpi_valid=false;state.pending_window=handle;
    }
    if(!polled.alive || record.remove_requested)
    {
        // Callback authority is revoked and desktop_busy has unwound. A close
        // admission fault retries retirement before another native poll.
        record.remove_requested=true;
        state.pending_poll=true;state.pending_dpi_valid=false;state.pending_window=handle;
        return consume_pending_poll(state,output);
    }
    if(polled.repaint_error)return polled.repaint_error~;
    if(!polled.captured){reconcile_native_activation(state,handle)!;return Step.IDLE;}
    return consume_pending_poll(state,output);
}
fn Step? consume_pending_poll(State* state,RoutedBatch* output) @private
{
    windows::AnyWindowHandle handle=state.pending_window;
    windows::Record*? found=target(state,handle);
    if(catch error=found)
    {
        if(error!=windows::STALE_WINDOW)return error~;
        state.pending_poll=false;state.pending_dpi_valid=false;state.pending_window={};mem::clear(output,RoutedBatch::size);output.window=handle;return Step.CLOSED;
    }
    windows::Record* record=found;
    if(record.remove_requested)
    {
        handle.remove()!;
        state.pending_poll=false;state.pending_dpi_valid=false;state.pending_window={};
        mem::clear(output,RoutedBatch::size);output.window=handle;return Step.CLOSED;
    }
    input::KeyTicket checked_ticket;
    foreach(event : state.scratch.events()!)
    {
        if(!event.valid())return input::INVALID_EVENT~;
        if(event.key_ticket.present())
        {if(checked_ticket.present())return input::INVALID_EVENT~;checked_ticket=event.key_ticket;}
    }
    deliver_window_close(state,handle)!;
    if(record.remove_requested)return consume_pending_poll(state,output);
    // Keep raw input and its validated geometry snapshot through every query,
    // queue-admission or frame fault. No input/ticket publishes before reflow.
    DpiSnapshot geometry=current_dpi(state,handle,state.scratch.size)!;
    validate_logical_batch(&state.scratch,geometry)!;
    prepare_accessibility_demand(state,handle)!;
    (void)prepare_dpi_layout(state,handle,geometry,true)!;
    if(record.remove_requested)return consume_pending_poll(state,output);
    publish_native_lifecycle(state,handle,batch_has_focus(&state.scratch))!;
    if(record.remove_requested)return consume_pending_poll(state,output);
    publish_committed_accessibility(state,handle)!;
    publish_host_properties(state,handle)!;
    input::KeyTicket pending;
    foreach(event : state.scratch.events()!)if(event.key_ticket.present())pending=event.key_ticket;
    record.desktop.pending=pending;
    if(state.scratch.dirty)record.desktop.needs_present=true;mark_preferences(state,&state.scratch);
    state.pending_poll=false;state.pending_dpi_valid=false;state.pending_window={};
    if(!state.scratch.count && !state.scratch.dirty)return Step.IDLE;
    // Copy directly into caller storage; a second large aggregate temporary
    // here would exhaust the normal stack in the nested next/poll path.
    output.window=handle;copy_logical_batch(record,&state.scratch,&output.input,geometry);return Step.INPUT;
}
fn Step? Host.next(&self, RoutedBatch* output, bool wait=true, uint timeout_ms=uint::max)
{
    State* state=host_state(self)!;
    if (!output) return INVALID_OPTIONS~;
    gpui::App* app=state.windows.app;
    if (app.active_scopes || app.flushing || app.global_mutating) return gpui::BORROW_CONFLICT~;
    state.busy=true; defer state.busy=false;
    if(state.pending_poll)
    {
        uint next_cursor=state.pending_window.id.slot%64;
        Step replayed=consume_pending_poll(state,output)!;
        if(replayed!=Step.IDLE){state.cursor=next_cursor;return replayed;}
    }
    uint first=64; bool pending=false;
    for (uint n=0;n < 64;n++)
    {
        uint index=(state.cursor+n)%64;
        windows::Record* record=state.windows.slots[index].record;
        if (!record || !record.desktop.target) continue;
        if (record.desktop.pending.present()) { pending=true; continue; }
        if (first == 64) first=index;
        Step result=poll_one(state,index,output)!;
        if (result != Step.IDLE) { state.cursor=(index+1)%64; return result; }
    }
    if (pending) return input::KEY_PENDING~;
    if (first == 64) { *output={}; return Step.EMPTY; }
    if (wait && !app.needs_work()!)
    {
        Step result=poll_one(state,first,output,true,app.wait_ms(timeout_ms)!)!;
        if (result != Step.IDLE) { state.cursor=(first+1)%64; return result; }
        // A message for another window can wake the thread-level wait.
        for (uint n=1;n < 64;n++)
        {
            uint index=(first+n)%64;
            windows::Record* record=state.windows.slots[index].record;
            if (!record || !record.desktop.target) continue;
            result=poll_one(state,index,output)!;
            if (result != Step.IDLE) { state.cursor=(index+1)%64; return result; }
        }
    }
    *output={}; return Step.IDLE;
}
fn void? Host.key_decision(&self, windows::AnyWindowHandle handle, input::KeyTicket ticket, bool consumed)
{
    State* state=host_state(self)!; windows::Record* record=target(state,handle)!;
    if (!ticket.present() || record.desktop.pending.window != ticket.window || record.desktop.pending.sequence != ticket.sequence) return input::STALE_KEY~;
    if(record.desktop.decision_ready && record.desktop.decision_consumed!=consumed)return input::INVALID_EVENT~;
    state.busy=true; defer state.busy=false;
    record.desktop_busy=true; defer record.desktop_busy=false;
    send_key_decision(record,ticket,consumed)!;
}
fn void? send_key_decision(windows::Record* record,input::KeyTicket ticket,bool consumed) @private
{
    record.desktop.driver.key(record.desktop.driver.user,record.desktop.target,ticket,consumed)!;
    record.desktop.pending={};record.desktop.decision_ready=false;record.desktop.decision_consumed=false;
}
fn void settle_failed_key(windows::Record* record,input::KeyTicket ticket) @private
{
    record.desktop.decision_ready=true;record.desktop.decision_consumed=true;
    // Preserve the original callback fault. A failed send leaves this exact
    // conservative decision available to Host.retry_key_decision.
    if(catch ignored=send_key_decision(record,ticket,true)){}
}
// Retry a scoped consumer's saved result without repeating application callbacks.
fn void? Host.retry_key_decision(&self,windows::AnyWindowHandle handle)
{
    State* state=host_state(self)!;windows::Record* record=target(state,handle)!;
    if(!record.desktop.decision_ready || !record.desktop.pending.present())return input::STALE_KEY~;
    state.busy=true;defer state.busy=false;record.desktop_busy=true;defer record.desktop_busy=false;
    send_key_decision(record,record.desktop.pending,record.desktop.decision_consumed)!;
}
// settings already uses DEVICE client pixels (for example Tree.text_input).
fn bool? Host.text_input(&self, windows::AnyWindowHandle handle, input::TextInput settings)
{
    State* state=host_state(self)!; windows::Record* record=target(state,handle)!;
    if (!settings.valid()) return input::INVALID_EVENT~;
    state.busy=true; defer state.busy=false;
    record.desktop_busy=true; defer record.desktop_busy=false;
    if(record.tree.has_input_handler()!)
    {settings=record.tree.provider_text_input()!;record.desktop.provider_input=true;}
    return record.desktop.driver.text(record.desktop.driver.user,record.desktop.target,settings);
}
fn uint? Host.draw(&self)
{
    State* state=host_state(self)!; state.busy=true; defer state.busy=false;
    gpui::App* app=state.windows.app;
    if (app.active_scopes || app.flushing || app.global_mutating) return gpui::BORROW_CONFLICT~;
    defer catch app.dirty=true;
    apply_pending_preferences(state)!;
    (void)app.take_redraw()!;
    uint presented=0;
    for (uint index=0;index < 64;index++)
    {
        windows::Record* record=state.windows.slots[index].record;
        if (!record || !record.desktop.target) continue;
        windows::AnyWindowHandle handle=handle_for(state,index);
        if(record.remove_requested){handle.remove()!;continue;}
        // An explicit logical pause must not be revived by the last native
        // extent. A consumed native batch or nonempty set_bounds resumes it.
        if(!record.bounds.width || !record.bounds.height)continue;
        DpiSnapshot geometry=current_dpi(state,handle,record.desktop_size)!;
        if(geometry.device.width && geometry.device.height)(void)windows::accept_next_frame(handle)!;
        if(record.remove_requested){handle.remove()!;continue;}
        prepare_accessibility_demand(state,handle)!;
        (void)prepare_dpi_layout(state,handle,geometry,true)!;
        if(record.remove_requested){handle.remove()!;continue;}
        publish_committed_accessibility(state,handle)!;
        publish_host_properties(state,handle)!;
        if(!geometry.device.width || !geometry.device.height)continue;
        record.desktop_busy=true; defer record.desktop_busy=false;
        if(record.tree.has_input_handler()! || record.desktop.provider_input)
        {
            bool managed=record.tree.has_input_handler()!;
            input::TextInput settings=record.tree.provider_text_input()!;
            (void)record.desktop.driver.text(record.desktop.driver.user,record.desktop.target,settings)!;
            record.desktop.provider_input=managed;
        }
        apply_tree_cursor(state,record)!;
        if (record.desktop.needs_present)
        {
            if (record.desktop.driver.draw_scene(record.desktop.target,handle.quads()!,handle.text_pixels()!,handle.image_pixels()!,handle.image_pages()!)!)
            { record.desktop.needs_present=false; presented++; }
        }
        if (record.dirty || record.desktop.needs_present) app.dirty=true;
    }
    if (presented) (void)gpui::deliver_frame_callbacks(app)!;
    return presented;
}
