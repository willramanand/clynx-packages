module ui::input_handler::capture <TargetType,PayloadType>;
import ui::input_handler @public,gpui @public,gpui::entity @public,ownership;
alias handler=module ui::input_handler;alias entity=module gpui::entity;
struct View {handler::Scope scope;}
alias Callback=fn void?(View capture,entity::Context{TargetType} target,handler::Control control,handler::Request request);
struct Capture @private {PayloadType value;entity::WeakEntity{TargetType} target;Callback callback;}
fn void drop(void* pointer) @private
{Capture* value=pointer;$if $defined(PayloadType.dispose):value.value.dispose();$endif mem::free(value);}
fn void? deliver(void* pointer,gpui::App* app,handler::Scope scope,handler::Request request) @private
{
    Capture* value=pointer;entity::Entity{TargetType}? upgraded=value.target.upgrade();
    if(catch error=upgraded){if(error==ownership::STALE_HANDLE||error==gpui::APP_CLOSED||error==gpui::ENTITY_CANCELLED)return;return error~;}
    entity::Entity{TargetType} target=upgraded;defer target.release()!!;
    target.@update(app;entity::Context{TargetType} model){value.callback({scope},model,{scope},request)!;}!;
}
fn handler::Handler? adopt(handler::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType* source,Callback callback)
{
    handler::admit(registry,source)!;if(!callback)return gpui::INVALID_CALLBACK~;
    entity::validate_store{TargetType}(target.store)!;if(target.store.app!=registry.app||target.pin.registry!=&target.store.storage)return gpui::WRONG_APP~;
    Capture* value=mem::new(Capture);defer catch mem::free(value);*value={*source,target,callback};
    handler::Handler result=handler::publish(registry,value,&value.value,PayloadType,&deliver,&drop)!;*source={};return result;
}
macro handler::Handler? bind(handler::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType value,Callback callback)
{$assert !$defined(PayloadType.dispose):"Disposable text-input captures require explicit adopt or bind_clone";return adopt(registry,target,&value,callback);}
macro handler::Handler? bind_clone(handler::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType source,Callback callback)
{$assert $defined(PayloadType.clone):"Text-input capture cloning requires explicit clone";PayloadType value=source.clone()!;defer {$if $defined(PayloadType.dispose):value.dispose();$endif}return adopt(registry,target,&value,callback);}
fn PayloadType*? access(View view) @private=>handler::scope_payload(view.scope,PayloadType)!;
macro PayloadType? View.read(self){$assert !$defined(PayloadType.dispose):"Disposable text-input capture requires clone_owned";return *access(self)!;}
macro void? View.set(self,PayloadType value){$assert !$defined(PayloadType.dispose):"Disposable text-input capture requires adopt_state";PayloadType* target=access(self)!;*target=value;}
macro PayloadType? View.clone_owned(self){$assert $defined(PayloadType.clone):"Capture cloning requires explicit clone";return access(self)!.clone();}
