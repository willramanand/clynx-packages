module ui::drag::payload <Type>;
import ui::drag @public,gpui @public,input::listeners @public,ownership;
alias drag=module ui::drag;
struct Item {drag::Item value;}
struct WeakItem {drag::WeakItem value;}
struct Ref {listeners::Scope scope;}
fn void drop(void* pointer) @private {Type* value=pointer;$if $defined(Type.dispose):value.dispose();$endif mem::free(value);}
fn Item? adopt(drag::Registry* registry,Type* source){
 drag::registry_ok(registry)!;if(!source)return drag::INVALID_DRAG~;
 if(Type::size>drag::PAYLOAD_LIMIT)return gpui::CAPACITY~;
 Type* box=mem::new(Type);defer catch mem::free(box);*box=*source;
 drag::Item value=drag::publish(registry,box,Type,&drop)!;*source={};return {value};
}
macro Item? bind(drag::Registry* registry,Type value){$assert !$defined(Type.dispose):"Disposable drag value requires adopt or bind_clone";return adopt(registry,&value);}
macro Item? bind_clone(drag::Registry* registry,Type source){$assert $defined(Type.clone):"Drag value cloning requires explicit clone";Type copy=source.clone()!;defer {$if $defined(Type.dispose):copy.dispose();$endif}return adopt(registry,&copy);}
fn drag::Data*? access(Item self) @private {drag::Data* data=drag::access(self.value)!;if(data.value_type!=Type)return drag::TYPE_MISMATCH~;return data;}
fn Item? Item.clone(self){(void)access(self)!;return {self.value.clone()!};}
fn Item Item.take(&self){Item copy=*self;*self={};return copy;}
fn void? Item.release(&self){(void)access(*self)!;self.value.release()!;*self={};}
fn void Item.dispose(&self){if(self.value.registry)self.release()!!;}
fn WeakItem? Item.downgrade(self){(void)access(self)!;return {self.value.downgrade()!};}
fn Item? WeakItem.upgrade(self){Item value={self.value.upgrade()!};defer catch value.dispose();(void)access(value)!;return value;}
macro Type? Item.read(self){$assert !$defined(Type.dispose):"Disposable drag value requires clone_owned";return *(Type*)access(self)!.payload;}
macro Type? Item.clone_owned(self){$assert $defined(Type.clone):"Value clone requires explicit clone";return ((Type*)access(self)!.payload).clone();}
macro Type? Ref.read(self){$assert !$defined(Type.dispose):"Disposable drag value requires clone_owned";return *(Type*)drag::call_value(self.scope,Type)!.payload;}
macro Type? Ref.clone_owned(self){$assert $defined(Type.clone):"Value clone requires explicit clone";return ((Type*)drag::call_value(self.scope,Type)!.payload).clone();}
fn Item? Ref.clone_item(self){listeners::Registry* registry=listeners::scope_registry(self.scope)!;(void)drag::call_value(self.scope,Type)!;return {registry.routing.drag.value.clone()!};}
