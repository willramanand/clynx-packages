// C3 Host integration over the source-adapted scoped Window key consumer.
// Driver pointers and saved acknowledgements remain private.
module gpui::desktop::keys <TargetType>;
import input::typed_named_bindings,input::typed_bindings,gpui,gpui::desktop @public,gpui::entity @public,ui::windows @public,ui::window::keys @public,input,input::bindings;
alias host=module gpui::desktop;alias windows=module ui::windows;
alias Target=entity::Entity{TargetType};alias ModelContext=entity::Context{TargetType};
fn void end_scope(windows::Context context) @private
{
    windows::Record* record=windows::context_data(context)!!;
    windows::end_context(context);record.desktop_busy=false;
    if(record.remove_requested)context.handle.remove()!!;
}
macro windows::KeyDispatchResult? @consume(host::Host* desktop,windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,input::bindings::NamedKeymap* named,input::Event event,ulong now,bool expiry,bool composing,input::typed_bindings::Keymap* typed_map=null,input::typed_named_bindings::NamedKeymap* typed_named=null;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window)) @private
{
    host::State* key_host=host::host_state(desktop)!;windows::Record* key_record=host::target(key_host,handle)!;
    if(key_record.desktop.decision_ready)return input::KEY_PENDING~;
    if(expiry && key_record.desktop.pending.present())return input::KEY_PENDING~;
    if(!expiry && (!event.valid() || !windows::consumer_event(event.kind)))return input::INVALID_EVENT~;
    input::KeyTicket key_ticket=event.key_ticket;
    if(key_ticket.present() && (key_ticket.window!=key_record.desktop.pending.window || key_ticket.sequence!=key_record.desktop.pending.sequence))return input::STALE_KEY~;
    gpui::App* key_app=key_host.windows.app;(void)target.id(key_app)!;
    Target key_owner=target.clone()!;defer key_owner.release()!!;
    key_host.busy=true;defer key_host.busy=false;
    windows::Context key_window=windows::begin_context(handle,key_app)!;
    key_record.desktop_busy=true;defer end_scope(key_window);
    bool key_started,key_finalized;windows::KeyDispatchResult key_result;fault key_error;
    // A lexical callback's return/! can leave its containing function directly.
    // This defer still runs after consumer cleanup and before Window retirement.
    defer {if(key_started && !key_finalized && key_ticket.present())host::settle_failed_key(key_record,key_ticket);}
    windows::KeyDispatchResult? key_attempt=ui::window::keys::@consume_scoped{TargetType}(key_window,key_owner,map,named,event,now,expiry,composing,&key_started,typed_map,typed_named;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};
    if(catch error=key_attempt){key_error=error;}else{key_result=key_attempt;}
    if(key_started && key_ticket.present())
    {
        key_finalized=true;
        key_record.desktop.decision_ready=true;key_record.desktop.decision_consumed=key_error || key_result.consumed;
        if(catch error=host::send_key_decision(key_record,key_ticket,key_record.desktop.decision_consumed))
        {if(!key_error)key_error=error;}
    }
    if(key_error)return key_error~;
    return key_result;
}
macro windows::KeyDispatchResult? @dispatch(host::Host* desktop,host::RoutedBatch* batch,uint index,Target target,input::bindings::Keymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{
    if(!batch || batch.input.count>input::CAPACITY || index>=batch.input.count)return input::INVALID_EVENT~;
    return @consume(desktop,batch.window,target,map,null,batch.input.storage[index],now,false,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};
}
macro windows::KeyDispatchResult? @dispatch_when(host::Host* desktop,host::RoutedBatch* batch,uint index,Target target,input::bindings::NamedKeymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{
    if(!batch || batch.input.count>input::CAPACITY || index>=batch.input.count)return input::INVALID_EVENT~;
    return @consume(desktop,batch.window,target,null,map,batch.input.storage[index],now,false,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};
}
macro windows::KeyDispatchResult? @expire(host::Host* desktop,windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(desktop,handle,target,map,null,(input::Event){},now,true,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @expire_when(host::Host* desktop,windows::AnyWindowHandle handle,Target target,input::bindings::NamedKeymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(desktop,handle,target,null,map,(input::Event){},now,true,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}

macro windows::KeyDispatchResult? @dispatch_typed(host::Host* desktop,host::RoutedBatch* batch,uint index,Target target,input::typed_bindings::Keymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{
    if(!batch || batch.input.count>input::CAPACITY || index>=batch.input.count)return input::INVALID_EVENT~;
    return @consume(desktop,batch.window,target,null,null,batch.input.storage[index],now,false,composing,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};
}
macro windows::KeyDispatchResult? @expire_typed(host::Host* desktop,windows::AnyWindowHandle handle,Target target,input::typed_bindings::Keymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(desktop,handle,target,null,null,(input::Event){},now,true,composing,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}

macro windows::KeyDispatchResult? @dispatch_typed_when(host::Host* desktop,host::RoutedBatch* batch,uint index,Target target,input::typed_named_bindings::NamedKeymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{
    if(!batch || batch.input.count>input::CAPACITY || index>=batch.input.count)return input::INVALID_EVENT~;
    return @consume(desktop,batch.window,target,null,null,batch.input.storage[index],now,false,composing,null,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};
}
macro windows::KeyDispatchResult? @expire_typed_when(host::Host* desktop,windows::AnyWindowHandle handle,Target target,input::typed_named_bindings::NamedKeymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(desktop,handle,target,null,null,(input::Event){},now,true,composing,null,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
