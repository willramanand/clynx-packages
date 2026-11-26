module ui::list::callbacks::capture <TargetType,PayloadType>;
import ui::list::callbacks @public,gpui @public,gpui::entity @public,ownership;
alias cb=module ui::list::callbacks;alias entity=module gpui::entity;
struct View {cb::Scope scope;}
alias ScrollCallback=fn void?(View capture,entity::Context{TargetType} target,cb::ScrollEvent event);
alias ReadinessCallback=fn bool?(View capture,entity::Context{TargetType} target,uint index);
struct Capture @private {PayloadType value;entity::WeakEntity{TargetType} target;ScrollCallback scroll;ReadinessCallback readiness;}
fn void drop(void* pointer) @private
{Capture* capture=pointer;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn bool? deliver(void* pointer,gpui::App* app,cb::Scope scope,cb::ScrollEvent event,uint index) @private
{
    Capture* capture=pointer;entity::Entity{TargetType}? upgraded=capture.target.upgrade();
    if(catch error=upgraded){if(error==ownership::STALE_HANDLE || error==gpui::APP_CLOSED || error==gpui::ENTITY_CANCELLED)return false;return error~;}
    entity::Entity{TargetType} target=upgraded;defer target.release()!!;
    if(capture.readiness)
    {
        bool result=false;target.@read(app;entity::Context{TargetType} model){result=capture.readiness({scope},model,index)!;}!;return result;
    }
    target.@update(app;entity::Context{TargetType} model){capture.scroll({scope},model,event)!;}!;return true;
}
fn cb::Handler? adopt(cb::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType* source,ScrollCallback scroll,ReadinessCallback readiness) @private
{
    cb::admit(registry,source)!;if((!scroll && !readiness) || (scroll && readiness))return gpui::INVALID_CALLBACK~;
    entity::validate_store{TargetType}(target.store)!;if(target.store.app!=registry.app)return gpui::WRONG_APP~;
    if(target.pin.registry!=&target.store.storage)return gpui::WRONG_APP~;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);*capture={*source,target,scroll,readiness};
    cb::Handler result=cb::publish(registry,readiness ? cb::Kind.READINESS:cb::Kind.SCROLL,capture,&capture.value,PayloadType,&deliver,&drop)!;*source={};return result;
}
fn cb::ScrollHandler? adopt_scroll(cb::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType* source,ScrollCallback callback)
{return {adopt(registry,target,source,callback,null)!};}
fn cb::ReadinessHandler? adopt_readiness(cb::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType* source,ReadinessCallback callback)
{return {adopt(registry,target,source,null,callback)!};}
macro cb::ScrollHandler? bind_scroll(cb::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType value,ScrollCallback callback)
{$assert !$defined(PayloadType.dispose):"Disposable list captures require explicit adopt or bind_clone";return adopt_scroll(registry,target,&value,callback);}
macro cb::ReadinessHandler? bind_readiness(cb::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType value,ReadinessCallback callback)
{$assert !$defined(PayloadType.dispose):"Disposable list captures require explicit adopt or bind_clone";return adopt_readiness(registry,target,&value,callback);}
macro cb::ScrollHandler? bind_scroll_clone(cb::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType source,ScrollCallback callback)
{$assert $defined(PayloadType.clone):"List capture cloning requires explicit clone";PayloadType copy=source.clone()!;defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}return adopt_scroll(registry,target,&copy,callback);}
macro cb::ReadinessHandler? bind_readiness_clone(cb::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType source,ReadinessCallback callback)
{$assert $defined(PayloadType.clone):"List capture cloning requires explicit clone";PayloadType copy=source.clone()!;defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}return adopt_readiness(registry,target,&copy,callback);}
fn PayloadType*? access(View view) @private=>cb::scope_payload(view.scope,PayloadType)!;
macro PayloadType? View.read(self){$assert !$defined(PayloadType.dispose):"Disposable list capture requires clone_owned";return *access(self)!;}
macro PayloadType? View.clone_owned(self){$assert $defined(PayloadType.clone):"List capture cloning requires explicit clone";return access(self)!.clone();}
fn void? writable(View view) @private
{if(cb::scope_registry(view.scope)!.running.kind==cb::Kind.READINESS)return gpui::BORROW_CONFLICT~;}
macro void? View.set(self,PayloadType value){$assert !$defined(PayloadType.dispose):"Disposable list capture requires adopt_state";writable(self)!;PayloadType* state=access(self)!;*state=value;}
fn PayloadType? View.take_state(self){writable(self)!;PayloadType* state=access(self)!;PayloadType result=*state;*state={};return result;}
fn void? View.adopt_state(self,PayloadType* source)
{
    writable(self)!;PayloadType* state=access(self)!;if(!source || source==state)return gpui::INVALID_ENTITY_STATE~;
    gpui::App* app=cb::scope_registry(self.scope)!.app;PayloadType previous=*state;*state=*source;*source={};
    $if $defined(PayloadType.dispose):bool old=app.global_mutating;app.global_mutating=true;defer app.global_mutating=old;previous.dispose();$endif
}
