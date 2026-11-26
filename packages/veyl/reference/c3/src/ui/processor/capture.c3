module ui::processor <TargetType,PayloadType,EventType,ResultType>;
import gpui @public,gpui::entity @public;
fn Processor? adopt(Registry* registry,entity::Context{TargetType} context,PayloadType* source,Callback callback)
{
    admit(registry,source)!;if(!callback)return gpui::INVALID_CALLBACK~;
    if(context.app()! != registry.app)return gpui::WRONG_APP~;
    entity::Entity{TargetType} target=context.entity()!;defer catch target.release()!!;
    Data* data=mem::new(Data);defer catch mem::free(data);
    *data={registry,target,*source,callback};
    Processor result={registry,registry.leases.new((Resource){data})!};
    *source={};return result;
}
macro Processor? bind(Registry* registry,entity::Context{TargetType} context,PayloadType value,Callback callback)
{
    $assert !$defined(PayloadType.dispose):"Disposable processor captures require explicit adopt or bind_clone";
    return adopt(registry,context,&value,callback);
}
macro Processor? bind_clone(Registry* registry,entity::Context{TargetType} context,PayloadType source,Callback callback)
{
    $assert $defined(PayloadType.clone):"Processor capture cloning requires explicit clone";
    admit(registry,&source)!;if(context.app()! != registry.app)return gpui::WRONG_APP~;
    PayloadType copy=source.clone()!;
    defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}
    return adopt(registry,context,&copy,callback);
}
fn PayloadType*? access(View view) @private=>&scope_registry(view.scope)!.running.value;
macro PayloadType? View.read(self)
{$assert !$defined(PayloadType.dispose):"Disposable processor capture requires clone_owned";return *access(self)!;}
macro void? View.set(self,PayloadType value)
{$assert !$defined(PayloadType.dispose):"Disposable processor capture requires adopt_state";*access(self)! = value;}
macro PayloadType? View.clone_owned(self)
{$assert $defined(PayloadType.clone):"Processor capture cloning requires explicit clone";return access(self)!.clone();}
fn PayloadType? View.take_state(self)
{PayloadType* state=access(self)!;PayloadType result=*state;*state={};return result;}
fn void? View.adopt_state(self,PayloadType* source)
{
    Registry* registry=scope_registry(self.scope)!;capture_source(registry,source)!;
    PayloadType* state=access(self)!;PayloadType previous=*state;*state=*source;*source={};
    $if $defined(PayloadType.dispose):
        bool old=registry.app.global_mutating;registry.app.global_mutating=true;defer registry.app.global_mutating=old;previous.dispose();
    $endif
}
