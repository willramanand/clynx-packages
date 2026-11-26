module ui::accessibility::capture <TargetType,PayloadType>;
import ui::accessibility @public,accessibility,gpui @public,gpui::entity @public,ownership;
alias sem=module ui::accessibility;alias entity=module gpui::entity;
struct View {sem::Scope scope;}
alias Callback=fn void?(View capture,entity::Context{TargetType} target,sem::Control control,sem::Event event);
struct Capture @private {PayloadType value;entity::WeakEntity{TargetType} target;Callback callback;}
fn void drop(void* pointer) @private
{Capture* capture=pointer;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn void? deliver(void* pointer,gpui::App* app,sem::Scope scope,sem::Event event) @private
{
    Capture* capture=pointer;entity::Entity{TargetType}? upgraded=capture.target.upgrade();
    if(catch error=upgraded){if(error==ownership::STALE_HANDLE || error==gpui::APP_CLOSED || error==gpui::ENTITY_CANCELLED)return;return error~;}
    entity::Entity{TargetType} target=upgraded;defer target.release()!!;
    target.@update(app;entity::Context{TargetType} model){capture.callback({scope},model,{scope},event)!;}!;
}
fn sem::Handler? adopt(sem::Registry* registry,accessibility::Action action,entity::WeakEntity{TargetType} target,PayloadType* source,Callback callback)
{
    sem::admit(registry,action,source)!;if(!callback)return gpui::INVALID_CALLBACK~;
    entity::validate_store{TargetType}(target.store)!;if(target.store.app!=registry.app)return gpui::WRONG_APP~;
    if(target.pin.registry!=&target.store.storage)return gpui::WRONG_APP~;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);*capture={*source,target,callback};
    sem::Handler result=sem::publish(registry,action,capture,&capture.value,PayloadType,&deliver,&drop)!;*source={};return result;
}
macro sem::Handler? bind(sem::Registry* registry,accessibility::Action action,entity::WeakEntity{TargetType} target,PayloadType value,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable semantic captures require explicit adopt or bind_clone";return adopt(registry,action,target,&value,callback);}
macro sem::Handler? bind_clone(sem::Registry* registry,accessibility::Action action,entity::WeakEntity{TargetType} target,PayloadType source,Callback callback)
{
    $assert $defined(PayloadType.clone):"Semantic capture cloning requires explicit clone";
    PayloadType copy=source.clone()!;defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}return adopt(registry,action,target,&copy,callback);
}
fn PayloadType*? access(View view) @private=>sem::scope_payload(view.scope,PayloadType)!;
macro PayloadType? View.read(self){$assert !$defined(PayloadType.dispose):"Disposable semantic capture requires clone_owned";return *access(self)!;}
macro void? View.set(self,PayloadType value){$assert !$defined(PayloadType.dispose):"Disposable semantic capture requires adopt_state";PayloadType* state=access(self)!;*state=value;}
macro PayloadType? View.clone_owned(self){$assert $defined(PayloadType.clone):"Capture cloning requires explicit clone";return access(self)!.clone();}
fn PayloadType? View.take_state(self){PayloadType* state=access(self)!;PayloadType result=*state;*state={};return result;}
fn void? View.adopt_state(self,PayloadType* source)
{
    PayloadType* state=access(self)!;if(!source || source==state)return gpui::INVALID_ENTITY_STATE~;
    gpui::App* app=sem::scope_registry(self.scope)!.app;PayloadType previous=*state;*state=*source;*source={};
    $if $defined(PayloadType.dispose):bool old=app.global_mutating;app.global_mutating=true;defer app.global_mutating=old;previous.dispose();$endif
}
