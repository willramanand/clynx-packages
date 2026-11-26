// Scoped typed weak-target update, not an erased userdata callback API.
module input::listeners::capture <TargetType,PayloadType>;
import input::listeners @public,gpui @public,gpui::entity @public,ownership;
alias entity=module gpui::entity;
struct View { listeners::Scope scope; }
alias Callback=fn void?(View capture,entity::Context{TargetType} target,listeners::Control control,listeners::Event event);
struct Capture @private { PayloadType value; entity::WeakEntity{TargetType} target; Callback callback; }
fn void drop(void* pointer) @private
{
    Capture* capture=pointer;
    $if $defined(PayloadType.dispose):capture.value.dispose();$endif
    mem::free(capture);
}
fn bool? deliver(void* pointer,gpui::App* app,listeners::Scope scope,listeners::Event event) @private
{
    Capture* capture=pointer;
    entity::Entity{TargetType}? upgraded=capture.target.upgrade();
    if(catch error=upgraded)
    {
        if(error==ownership::STALE_HANDLE || error==gpui::APP_CLOSED || error==gpui::ENTITY_CANCELLED)return false;
        return error~;
    }
    entity::Entity{TargetType} target=upgraded;defer target.release()!!;
    target.@update(app;entity::Context{TargetType} context){capture.callback({scope},context,{scope},event)!;}!;
    return true;
}
fn listeners::Listener? adopt(listeners::Registry* registry,listeners::Spec spec,entity::WeakEntity{TargetType} target,PayloadType* source,Callback callback)
{
    listeners::admit(registry,spec,source)!;
    if(!callback)return gpui::INVALID_CALLBACK~;
    // Validate the App/weak header while not acquiring a hidden strong owner.
    entity::validate_store{TargetType}(target.store)!;
    if(target.store.app!=registry.app)return gpui::WRONG_APP~;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);
    *capture={*source,target,callback};
    listeners::Listener result=listeners::publish(registry,spec,capture,&capture.value,PayloadType,&deliver,&drop)!;
    *source={};return result;
}
macro listeners::Listener? bind(listeners::Registry* registry,listeners::Spec spec,entity::WeakEntity{TargetType} target,PayloadType value,Callback callback)
{
    $assert !$defined(PayloadType.dispose) : "Disposable listener captures require explicit adopt or bind_clone";
    return adopt(registry,spec,target,&value,callback);
}
macro listeners::Listener? bind_clone(listeners::Registry* registry,listeners::Spec spec,entity::WeakEntity{TargetType} target,PayloadType source,Callback callback)
{
    $assert $defined(PayloadType.clone) : "Listener capture cloning requires explicit clone";
    PayloadType copy=source.clone()!;
    defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}
    return adopt(registry,spec,target,&copy,callback);
}
fn PayloadType*? access(View view) @private=>listeners::payload(view.scope,PayloadType)!;
macro PayloadType? View.read(self){$assert !$defined(PayloadType.dispose) : "Disposable capture requires clone_owned";return *access(self)!;}
macro void? View.set(self,PayloadType value){$assert !$defined(PayloadType.dispose) : "Disposable capture requires adopt_state";PayloadType* state=access(self)!;*state=value;}
macro PayloadType? View.clone_owned(self){$assert $defined(PayloadType.clone) : "Capture clone requires explicit clone";return access(self)!.clone();}
fn PayloadType? View.take_state(self){PayloadType* state=access(self)!;PayloadType result=*state;*state={};return result;}
fn void? View.adopt_state(self,PayloadType* source)
{
    PayloadType* state=access(self)!;
    if(!source || source==state)return gpui::INVALID_ENTITY_STATE~;
    gpui::App* app=listeners::scope_registry(self.scope)!.app;
    if(app.global_mutating)return gpui::GLOBAL_BUSY~;
    PayloadType previous=*state;*state=*source;*source={};
    $if $defined(PayloadType.dispose):bool old=app.global_mutating;app.global_mutating=true;defer app.global_mutating=old;previous.dispose();$endif
}
