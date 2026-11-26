module ui::processor <TargetType,PayloadType,EventType,ResultType>;
import gpui @public,ownership,ownership::lease @public;
fn void? registry_ok(Registry* registry) @private
{
    if(!registry || !registry.anchor || registry.closed)return REGISTRY_CLOSED~;
    if(registry.anchor!=registry)return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if(registry.app.identity!=registry.app_identity)return gpui::WRONG_APP~;
}
fn Data*? processor_data(Processor processor) @private
{
    registry_ok(processor.registry)!;
    if(processor.token.registry!=&processor.registry.leases)return ownership::STALE_HANDLE~;
    return lease::access{Resource}(processor.token)!.data;
}
fn void? Registry.init(&self,gpui::App* app)
{
    if(self.anchor)return gpui::ALREADY_INITIALIZED~;
    gpui::attach_resource(app)!;self.anchor=self;self.app=app;self.app_identity=app.identity;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!;if(self.running || self.cleanup)return PROCESSOR_BUSY~;
    self.leases.close()!;self.closed=true;gpui::detach_resource(self.app);
}
fn void Registry.dispose(&self){if(self.anchor && !self.closed)self.close()!!;}
fn void Resource.dispose(&self)
{
    Data* data=self.data;Registry* registry=data.registry;registry.cleanup++;
    bool previous=registry.app.global_mutating;registry.app.global_mutating=true;
    defer {registry.app.global_mutating=previous;registry.cleanup--;}
    $if $defined(PayloadType.dispose):data.value.dispose();$endif
    data.target.release()!!;mem::free(data);*self={};
}
fn Processor? Processor.clone(self){(void)processor_data(self)!;return {self.registry,self.token.clone()!};}
fn Processor Processor.take(&self){Processor result=*self;*self={};return result;}
fn void? Processor.release(&self){(void)processor_data(*self)!;self.token.release()!;*self={};}
fn void Processor.dispose(&self){if(self.registry)self.release()!!;}
fn WeakProcessor? Processor.downgrade(self){(void)processor_data(self)!;return {self.registry,self.token.downgrade()!};}
fn Processor? WeakProcessor.upgrade(self)
{
    registry_ok(self.registry)!;
    if(self.token.registry!=&self.registry.leases)return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn void? capture_source(Registry* registry,PayloadType* source) @private
{
    if(!source)return gpui::INVALID_ENTITY_STATE~;
    foreach(slot:registry.leases.slots)if(slot.alive && &slot.value.data.value==source)return gpui::BORROW_CONFLICT~;
}
fn void? admit(Registry* registry,PayloadType* source) @private
{
    registry_ok(registry)!;
    if(registry.cleanup || registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(registry.running)return PROCESSOR_BUSY~;
    capture_source(registry,source)!;
}
fn Registry*? scope_registry(Scope scope) @private
{
    Registry* registry=scope.registry;registry_ok(registry)!;
    if(registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(!registry.running || registry.serial!=scope.serial)return STALE_PROCESSOR_SCOPE~;
    return registry;
}
