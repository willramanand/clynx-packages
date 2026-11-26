module ui::list::callbacks;
import gpui @public,ownership,ownership::lease @public;
fn void? registry_ok(Registry* registry) @private
{
    if(!registry || !registry.anchor || registry.closed)return REGISTRY_CLOSED~;
    if(registry.anchor!=registry)return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;if(registry.app.identity!=registry.app_identity)return gpui::WRONG_APP~;
}
fn Data*? handler_data(Handler handler) @private
{registry_ok(handler.registry)!;if(handler.token.registry!=&handler.registry.leases)return ownership::STALE_HANDLE~;return lease::access{Resource}(handler.token)!.data;}
fn void? Registry.init(&self,gpui::App* app)
{if(self.anchor)return gpui::ALREADY_INITIALIZED~;gpui::attach_resource(app)!;self.anchor=self;self.app=app;self.app_identity=app.identity;}
fn void? Registry.close(&self)
{registry_ok(self)!;if(self.running || self.cleanup)return HANDLER_BUSY~;self.leases.close()!;self.closed=true;gpui::detach_resource(self.app);}
fn void Registry.dispose(&self){if(self.anchor && !self.closed)self.close()!!;}
fn void Resource.dispose(&self)
{
    Data* data=self.data;Registry* registry=data.registry;registry.cleanup++;
    bool previous=registry.app.global_mutating;registry.app.global_mutating=true;
    data.drop(data.capture);mem::free(data);*self={};registry.app.global_mutating=previous;registry.cleanup--;
}
fn Handler? Handler.clone(self){(void)handler_data(self)!;return {self.registry,self.token.clone()!};}
fn Handler Handler.take(&self){Handler result=*self;*self={};return result;}
fn void? Handler.release(&self)
{(void)handler_data(*self)!;self.token.release()!;*self={};}
fn void Handler.dispose(&self){if(self.registry)self.release()!!;}
fn WeakHandler? Handler.downgrade(self){(void)handler_data(self)!;return {self.registry,self.token.downgrade()!};}
fn Handler? WeakHandler.upgrade(self)
{registry_ok(self.registry)!;if(self.token.registry!=&self.registry.leases)return ownership::STALE_HANDLE~;return {self.registry,self.token.upgrade()!};}
fn ScrollHandler? ScrollHandler.clone(self)=>{self.value.clone()!};
fn ScrollHandler ScrollHandler.take(&self){ScrollHandler value=*self;*self={};return value;}
fn void? ScrollHandler.release(&self){self.value.release()!;}
fn void ScrollHandler.dispose(&self){self.value.dispose();}
fn WeakScrollHandler? ScrollHandler.downgrade(self)=>{self.value.downgrade()!};
fn ScrollHandler? WeakScrollHandler.upgrade(self)=>{self.value.upgrade()!};
fn ReadinessHandler? ReadinessHandler.clone(self)=>{self.value.clone()!};
fn ReadinessHandler ReadinessHandler.take(&self){ReadinessHandler value=*self;*self={};return value;}
fn void? ReadinessHandler.release(&self){self.value.release()!;}
fn void ReadinessHandler.dispose(&self){self.value.dispose();}
fn WeakReadinessHandler? ReadinessHandler.downgrade(self)=>{self.value.downgrade()!};
fn ReadinessHandler? WeakReadinessHandler.upgrade(self)=>{self.value.upgrade()!};
fn void? admit(Registry* registry,void* source) @private
{
    registry_ok(registry)!;if(registry.cleanup || registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(registry.running)return HANDLER_BUSY~;if(!source)return INVALID_HANDLER~;
    foreach(slot:registry.leases.slots)if(slot.alive && slot.value.data.payload==source)return gpui::BORROW_CONFLICT~;
}
fn Handler? publish(Registry* registry,Kind kind,void* capture,void* payload,typeid value_type,DeliverFn deliver,DropFn drop) @private
{
    Data* data=mem::new(Data);defer catch mem::free(data);*data={registry,capture,payload,value_type,deliver,drop,kind};
    return {registry,registry.leases.new((Resource){data})!};
}
fn Registry*? scope_registry(Scope scope) @private
{
    Registry* registry=scope.registry;registry_ok(registry)!;
    if(registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(!registry.running || registry.serial!=scope.serial)return STALE_CALLBACK_SCOPE~;return registry;
}
fn void*? scope_payload(Scope scope,typeid value_type) @private
{Registry* registry=scope_registry(scope)!;if(registry.running.value_type!=value_type)return STALE_CALLBACK_SCOPE~;return registry.running.payload;}
fn bool? invoke(Handler handler,ScrollEvent event={},uint index=0) @private
{
    Data* data=handler_data(handler)!;Registry* registry=handler.registry;
    if(registry.running || registry.cleanup)return HANDLER_BUSY~;
    if(registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(registry.serial==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    Handler pin=handler.clone()!;defer pin.dispose();registry.running=data;registry.serial++;
    defer registry.running=null;
    return data.deliver(data.capture,registry.app,{registry,registry.serial},event,index);
}
