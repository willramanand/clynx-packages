// Lexical checked target/Window scopes over the real key consumer.
module ui::window::keys <TargetType>;
import input::typed_named_bindings,input::typed_bindings,gpui,gpui::entity @public,ui::windows @public,input,input::bindings;
alias Target=entity::Entity{TargetType};alias ModelContext=entity::Context{TargetType};
macro windows::KeyDispatchResult? @consume_scoped(windows::Context key_window,Target key_owner,input::bindings::Keymap* map,input::bindings::NamedKeymap* named,input::Event event,ulong now,bool expiry,bool composing,bool* started=null,input::typed_bindings::Keymap* typed_map=null,input::typed_named_bindings::NamedKeymap* typed_named=null;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window)) @private
{
    (void)windows::context_data(key_window)!;gpui::App* key_app=key_window.handle.registry.app;
    {
        ModelContext key_admission=entity::begin{TargetType}(key_owner,key_app,true)!;
        defer entity::finish{TargetType}(&key_admission)!!;
    }
    windows::KeyDispatchState* key_work=windows::begin_key_dispatch(key_window,key_owner.id(key_app)!,map,named,event,now,expiry,composing,typed_map,typed_named)!;
    defer windows::close_key_dispatch(key_work);
    if(started)*started=true;
    while(windows::next_key_step(key_work)!)
    {
        ModelContext key_model=entity::begin{TargetType}(key_owner,key_app,true)!;defer entity::finish{TargetType}(&key_model)!!;
        key_work.model=key_model.scope;defer key_work.model={};
        @body(key_work.step,{key_window,key_model.scope,key_work.step_serial,{}},key_model,key_window);
    }
    return key_work.result;
}
macro windows::KeyDispatchResult? @consume(windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,input::bindings::NamedKeymap* named,input::Event event,ulong now,bool expiry,bool composing,input::typed_bindings::Keymap* typed_map=null,input::typed_named_bindings::NamedKeymap* typed_named=null;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window)) @private
{
    (void)windows::access(handle)!;gpui::App* key_app=handle.registry.app;(void)target.id(key_app)!;
    Target key_owner=target.clone()!;defer key_owner.release()!!;
    windows::Context key_window=windows::begin_context(handle,key_app)!;defer windows::end_context(key_window);
    return @consume_scoped(key_window,key_owner,map,named,event,now,expiry,composing,null,typed_map,typed_named;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};
}
macro windows::KeyDispatchResult? @dispatch(windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,input::Event event,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,map,null,event,now,false,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @dispatch_when(windows::AnyWindowHandle handle,Target target,input::bindings::NamedKeymap* map,input::Event event,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,map,event,now,false,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @expire(windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,map,null,(input::Event){},now,true,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @expire_when(windows::AnyWindowHandle handle,Target target,input::bindings::NamedKeymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,map,(input::Event){},now,true,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}

// Physical/numeric-context admission; typed named attachment has its own scoped adapter.
macro windows::KeyDispatchResult? @dispatch_typed(windows::AnyWindowHandle handle,Target target,input::typed_bindings::Keymap* map,input::Event event,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,null,event,now,false,composing,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @expire_typed(windows::AnyWindowHandle handle,Target target,input::typed_bindings::Keymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,null,(input::Event){},now,true,composing,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}

macro windows::KeyDispatchResult? @dispatch_typed_when(windows::AnyWindowHandle handle,Target target,input::typed_named_bindings::NamedKeymap* map,input::Event event,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,null,event,now,false,composing,null,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @expire_typed_when(windows::AnyWindowHandle handle,Target target,input::typed_named_bindings::NamedKeymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,null,(input::Event){},now,true,composing,null,map;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
