module ui::drag;
import platform::cursor,ownership::lease @public;
import gpui @public,ownership,ui::views @public,input::listeners @public,std::math;
fn void? registry_ok(Registry* registry) @private {
 if(!registry||!registry.anchor||registry.closed)return REGISTRY_CLOSED~;
 if(registry.anchor!=registry)return REGISTRY_MOVED~;
 gpui::validate_app(registry.app)!;
 if(registry.app.identity!=registry.app_identity)return gpui::WRONG_APP~;
 if(registry.app.internal_drag!=&registry.bridge||registry.bridge.registry!=registry||registry.bridge.identity!=registry.identity)return REGISTRY_MOVED~;
}
fn Registry*? from_app(gpui::App* app) @private {
 gpui::validate_app(app)!;if(!app.internal_drag)return null;
 Registry* registry=app.internal_drag.registry;registry_ok(registry)!;return registry;
}
fn void? Registry.init(&self,gpui::App* app){
 gpui::validate_app(app)!;if(self.anchor||app.internal_drag)return gpui::ALREADY_INITIALIZED~;
 if(next_drag_registry==ulong::max)return gpui::GENERATION_EXHAUSTED~;
 gpui::attach_resource(app)!;self.anchor=self;self.app=app;self.app_identity=app.identity;self.identity=next_drag_registry++;
 self.bridge={self,self.identity};app.internal_drag=&self.bridge;
}
fn void? Registry.close(&self){
 registry_ok(self)!;if(self.dispatching||self.previewing||self.cleanup)return DRAG_BUSY~;
 if(self.active)return ACTIVE_DRAG~;self.leases.close()!;
 self.app.internal_drag=null;gpui::detach_resource(self.app);self.closed=true;
}
fn void Registry.dispose(&self){if(self.anchor&&!self.closed)self.close()!!;}
fn void Resource.dispose(&self){
 Data* data=self.data;Registry* registry=data.registry;registry.cleanup++;
 bool previous=registry.app.global_mutating;registry.app.global_mutating=true;
 data.drop(data.payload);mem::free(data);registry.values--;*self={};
 registry.app.global_mutating=previous;registry.cleanup--;
}
fn Item? publish(Registry* registry,void* payload,typeid value_type,DropFn drop) @private {
 registry_ok(registry)!;if(registry.cleanup||registry.app.global_mutating)return gpui::GLOBAL_BUSY~;
 if(registry.values==ITEM_LIMIT)return gpui::CAPACITY~;
 Data* data=mem::new(Data);defer catch mem::free(data);*data={registry,payload,value_type,drop};
 Owner token=registry.leases.new((Resource){data})!;registry.values++;return {registry,token};
}
fn Data*? access(Item item) @private {
 registry_ok(item.registry)!;if(item.token.registry!=&item.registry.leases)return ownership::STALE_HANDLE~;
 return lease::access{Resource}(item.token)!.data;
}
fn Item? Item.clone(self){(void)access(self)!;return {self.registry,self.token.clone()!};}
fn Item Item.take(&self){Item value=*self;*self={};return value;}
fn void? Item.release(&self){(void)access(*self)!;self.token.release()!;*self={};}
fn void Item.dispose(&self){if(self.registry)self.release()!!;}
fn WeakItem? Item.downgrade(self){(void)access(self)!;return {self.registry,self.token.downgrade()!};}
fn Item? WeakItem.upgrade(self){registry_ok(self.registry)!;if(self.token.registry!=&self.registry.leases)return ownership::STALE_HANDLE~;return {self.registry,self.token.upgrade()!};}
fn bool? Registry.has_active(&self){registry_ok(self)!;gpui::volatile_dependency_reads(self.app);return self.active!=null;}
fn Info? Registry.info(&self){
 registry_ok(self)!;gpui::volatile_dependency_reads(self.app);if(!self.active)return{};
 Session* session=self.active;return {true,access(session.value)!.value_type,session.serial,session.cursor_offset,session.cursor,session.preview.view.id()!,session.preview.size};
}
fn void drop_session(Registry* registry,Session* session) @private {
 registry.cleanup++;bool previous=registry.app.global_mutating;registry.app.global_mutating=true;
 session.preview.dispose();session.value.dispose();mem::free(session);
 registry.app.global_mutating=previous;registry.cleanup--;
}
fn bool? Registry.stop(&self){
 registry_ok(self)!;if(self.cleanup||self.previewing||self.app.capture.active||self.app.global_mutating)return DRAG_BUSY~;
 Session* session=self.active;if(!session)return false;self.active=null;drop_session(self,session);self.app.invalidate()!;return true;
}
fn void? Registry.set_cursor_style(&self,platform::cursor::Request cursor){
 registry_ok(self)!;if(!cursor.valid())return INVALID_DRAG~;
 if(self.cleanup||self.previewing||self.app.capture.active||self.app.global_mutating)return DRAG_BUSY~;
 if(self.active){self.active.cursor=cursor;self.app.invalidate()!;}
}
fn platform::cursor::Request? active_cursor(gpui::App* app) @private {Registry* registry=from_app(app)!;if(!registry||!registry.active)return{};return registry.active.cursor;}
fn Registry*? begin_dispatch(gpui::App* app) @private {
 Registry* registry=from_app(app)!;if(!registry)return null;
 if(registry.dispatching||registry.previewing||registry.cleanup||app.capture.active||app.global_mutating)return DRAG_BUSY~;
 registry.dispatching++;return registry;
}
fn void end_dispatch(Registry* registry,bool mouse_up) @private {
 if(!registry)return;if(mouse_up)(void)registry.stop()!!;registry.dispatching--;
}
fn void dispose_call(Call* call) @private {
 Registry* registry=call.registry;registry.cleanup++;bool previous=registry.app.global_mutating;registry.app.global_mutating=true;
 call.preview.dispose();call.value.dispose();registry.app.global_mutating=previous;registry.cleanup--;
}
fn Data*? call_value(listeners::Scope scope,typeid value_type) @private {
 listeners::Registry* registry=listeners::scope_registry(scope)!;Call* call=registry.routing.drag;
 if(!call)return STALE_DRAG_SCOPE~;Data* data=access(call.value)!;
 if(data.value_type!=value_type)return TYPE_MISMATCH~;return data;
}
fn bool valid_preview(Preview* preview) @private=>math::is_finite(preview.size.width)&&math::is_finite(preview.size.height)&&preview.size.width>=0&&preview.size.height>=0&&preview.size.width<=16384&&preview.size.height<=16384;
