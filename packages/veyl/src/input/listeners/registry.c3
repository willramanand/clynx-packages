module input::listeners;
import ui::drag @public;
import gpui @public,ownership,ownership::lease @public,input,platform::services;
fn void? registry_ok(Registry* registry) @private
{
    if(!registry || !registry.anchor || registry.closed)return REGISTRY_CLOSED~;
    if(registry.anchor!=registry)return ownership::REGISTRY_MOVED~;
    gpui::validate_app(registry.app)!;
    if(registry.app.identity!=registry.app_identity)return gpui::WRONG_APP~;
}
fn Data*? access(Listener listener) @private
{
    registry_ok(listener.registry)!;
    if(listener.token.registry!=&listener.registry.leases)return ownership::STALE_HANDLE~;
    return lease::access{Resource}(listener.token)!.data;
}
fn void? Registry.init(&self,gpui::App* app)
{
    if(self.anchor)return gpui::ALREADY_INITIALIZED~;
    gpui::attach_resource(app)!;self.anchor=self;self.app=app;self.app_identity=app.identity;
}
fn void? Registry.close(&self)
{
    registry_ok(self)!;
    if(self.running || self.cleanup)return LISTENER_BUSY~;
    self.leases.close()!;self.closed=true;gpui::detach_resource(self.app);
}
fn void Registry.dispose(&self){if(self.anchor && !self.closed)self.close()!!;}
fn void Resource.dispose(&self)
{
    Data* data=self.data;Registry* registry=data.registry;
    registry.cleanup++;bool previous=registry.app.global_mutating;registry.app.global_mutating=true;
    data.drop(data.capture);mem::free(data);*self={};
    registry.app.global_mutating=previous;registry.cleanup--;
}
fn Spec? Listener.spec(self)=>access(self)!.spec;
fn Listener? Listener.clone(self){(void)access(self)!;return {self.registry,self.token.clone()!};}
fn Listener Listener.take(&self){Listener result=*self;*self={};return result;}
fn void? Listener.release(&self){(void)access(*self)!;self.token.release()!;*self={};}
fn void Listener.dispose(&self){if(self.registry)self.release()!!;}
fn WeakListener? Listener.downgrade(self){(void)access(self)!;return {self.registry,self.token.downgrade()!};}
fn Listener? WeakListener.upgrade(self)
{
    registry_ok(self.registry)!;
    if(self.token.registry!=&self.registry.leases)return ownership::STALE_HANDLE~;
    return {self.registry,self.token.upgrade()!};
}
fn void? admit(Registry* registry,Spec spec,void* source) @private
{
    registry_ok(registry)!;
    if(registry.cleanup || registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(!spec.valid() || !source)return INVALID_LISTENER~;
    foreach(slot:registry.leases.slots)if(slot.alive && slot.value.data.payload==source)return gpui::BORROW_CONFLICT~;
}
fn Listener? publish(Registry* registry,Spec spec,void* capture,void* payload,typeid value_type,DeliverFn deliver,DropFn drop,typeid drag_type={},ui::drag::Item drag_item={}) @private
{
    Data* data=mem::new(Data);defer catch mem::free(data);
    if((spec.kind>=Kind.DRAG_START && spec.kind<=Kind.DROP)!=(bool)drag_type)return INVALID_LISTENER~;
    *data={registry,capture,payload,value_type,deliver,drop,spec,drag_type,drag_item};
    Owner token=registry.leases.new((Resource){data})!;return {registry,token};
}
fn Registry*? scope_registry(Scope scope) @private
{
    Registry* registry=scope.registry;registry_ok(registry)!;
    if(registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(!registry.running || !registry.routing || registry.serial!=scope.serial)return STALE_LISTENER_SCOPE~;
    return registry;
}
fn void*? payload(Scope scope,typeid value_type) @private
{
    Registry* registry=scope_registry(scope)!;
    if(registry.running.value_type!=value_type)return STALE_LISTENER_SCOPE~;
    return registry.running.payload;
}
fn void? Control.stop_propagation(self){scope_registry(self.scope)!.routing.propagate=false;}
fn void? Control.propagate(self){scope_registry(self.scope)!.routing.propagate=true;}
fn void? Control.prevent_default(self){scope_registry(self.scope)!.routing.default_prevented=true;}
fn bool? Control.default_prevented(self)=>scope_registry(self.scope)!.routing.default_prevented;
fn bool? Control.propagating(self)=>scope_registry(self.scope)!.routing.propagate;
fn bool? invoke(Listener listener,Routing* routing,Event event) @private
{
    Data* data=access(listener)!;Registry* registry=listener.registry;
    if(registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(registry.running || registry.cleanup)return LISTENER_BUSY~;
    if(registry.serial==ulong::max)return gpui::GENERATION_EXHAUSTED~;
    // A callback may release caller-owned aliases. This explicit pin keeps its
    // capture alive until its scoped target update and controls have expired.
    Listener pin=listener.clone()!;defer pin.dispose();
    registry.running=data;registry.routing=routing;registry.serial++;
    defer {registry.running=null;registry.routing=null;}
    return data.deliver(data.capture,registry.app,{registry,registry.serial},event);
}

fn uint? Control.copy_file_paths(self,platform::services::Path[] output)
{Registry* registry=scope_registry(self.scope)!;input::FilePaths* files=registry.routing.files;if(!files)return input::INVALID_EVENT~;return files.copy(0,files.count,output);}
