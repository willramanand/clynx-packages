module ui::drag::source <TargetType,PayloadType,DraggedType>;
import ui::drag @public,ui::drag::payload @public,input::listeners @public,input::listeners::capture @public,gpui @public,gpui::entity @public,ownership;
alias drag=module ui::drag;alias item=module ui::drag::payload;alias ls=module input::listeners;alias lc=module input::listeners::capture;alias entity=module gpui::entity;
alias Callback=fn drag::Preview?(lc::View{TargetType,PayloadType},entity::Context{TargetType},ls::Control,item::Ref{DraggedType},drag::StartEvent);
struct Capture @private {PayloadType value;entity::WeakEntity{TargetType} target;item::Item{DraggedType} item;Callback callback;}
fn void drop(void* pointer) @private {Capture* capture=pointer;capture.item.dispose();$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn bool? deliver(void* pointer,gpui::App* app,ls::Scope scope,ls::Event event) @private {
 Capture* capture=pointer;entity::Entity{TargetType}? upgraded=capture.target.upgrade();
 if(catch error=upgraded){if(error==ownership::STALE_HANDLE||error==gpui::APP_CLOSED||error==gpui::ENTITY_CANCELLED)return false;return error~;}
 entity::Entity{TargetType} target=upgraded;defer target.release()!!;
 drag::Call* call=ls::scope_registry(scope)!.routing.drag;if(!call)return drag::STALE_DRAG_SCOPE~;
 target.@update(app;entity::Context{TargetType} context){drag::Preview value=capture.callback({scope},context,{scope},{scope},call.start)!;call.preview=value.take();}!;return true;
}
fn ls::Listener? adopt(ls::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType* source,item::Item{DraggedType}* value,Callback callback){
 ls::Spec spec={.kind=ls::Kind.DRAG_START,.phase=ls::Phase.BUBBLE};ls::admit(registry,spec,source)!;
 if(!value||!callback)return gpui::INVALID_CALLBACK~;(void)item::access{DraggedType}(*value)!;
 if(value.value.registry.app!=registry.app)return gpui::WRONG_APP~;
 entity::validate_store{TargetType}(target.store)!;if(target.store.app!=registry.app)return gpui::WRONG_APP~;
 Capture* capture=mem::new(Capture);defer catch mem::free(capture);*capture={*source,target,*value,callback};
 ls::Listener result=ls::publish(registry,spec,capture,&capture.value,PayloadType,&deliver,&drop,DraggedType,value.value)!;
 *source={};*value={};return result;
}
macro ls::Listener? bind(ls::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType source,item::Item{DraggedType}* value,Callback callback){$assert !$defined(PayloadType.dispose):"Disposable capture requires adopt or bind_clone";return adopt(registry,target,&source,value,callback);}
macro ls::Listener? bind_clone(ls::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType source,item::Item{DraggedType}* value,Callback callback){$assert $defined(PayloadType.clone):"Capture clone requires explicit clone";PayloadType copy=source.clone()!;defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}return adopt(registry,target,&copy,value,callback);}