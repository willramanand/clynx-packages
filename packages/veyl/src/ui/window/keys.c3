// Lexical checked target/Window scopes over the real key consumer.
module ui::window::keys <TargetType>;
import gpui,gpui::entity @public,ui::windows @public,input,input::bindings;
alias Target=entity::Entity{TargetType};alias ModelContext=entity::Context{TargetType};
macro windows::KeyDispatchResult? @consume(windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,input::bindings::NamedKeymap* named,input::Event event,ulong now,bool expiry,bool composing;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window)) @private
{
    (void)windows::access(handle)!;gpui::App* key_app=handle.registry.app;(void)target.id(key_app)!;
    Target key_owner=target.clone()!;defer key_owner.release()!!;
    windows::Context key_window=windows::begin_context(handle,key_app)!;defer windows::end_context(key_window);
    {
        ModelContext key_admission=entity::begin{TargetType}(key_owner,key_app,true)!;
        defer entity::finish{TargetType}(&key_admission)!!;
    }
    windows::KeyDispatchState* key_work=windows::begin_key_dispatch(key_window,key_owner.id(key_app)!,map,named,event,now,expiry,composing)!;
    defer windows::close_key_dispatch(key_work);
    while(windows::next_key_step(key_work)!)
    {
        ModelContext key_model=entity::begin{TargetType}(key_owner,key_app,true)!;defer entity::finish{TargetType}(&key_model)!!;
        key_work.model=key_model.scope;defer key_work.model={};
        @body(key_work.step,{key_window,key_model.scope,key_work.step_serial,{}},key_model,key_window);
    }
    return key_work.result;
}
macro windows::KeyDispatchResult? @dispatch(windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,input::Event event,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,map,null,event,now,false,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @dispatch_when(windows::AnyWindowHandle handle,Target target,input::bindings::NamedKeymap* map,input::Event event,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,map,event,now,false,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @expire(windows::AnyWindowHandle handle,Target target,input::bindings::Keymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,map,null,(input::Event){},now,true,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
macro windows::KeyDispatchResult? @expire_when(windows::AnyWindowHandle handle,Target target,input::bindings::NamedKeymap* map,ulong now,bool composing=false;@body(windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window))
{return @consume(handle,target,null,map,(input::Event){},now,true,composing;windows::KeyStep step,windows::KeyControl control,ModelContext model,windows::Context window){@body(step,control,model,window);};}
