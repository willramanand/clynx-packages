module ui::drag::drop <TargetType,PayloadType,DraggedType>;
import ui::drag @public,ui::drag::payload @public,input::listeners @public,input::listeners::capture @public,gpui @public,gpui::entity @public,ownership;
alias drag=module ui::drag;alias item=module ui::drag::payload;alias ls=module input::listeners;alias lc=module input::listeners::capture;alias entity=module gpui::entity;
alias Callback=fn void?(lc::View{TargetType,PayloadType},entity::Context{TargetType},ls::Control,item::Ref{DraggedType},drag::DropEvent);
alias CanDrop=fn bool?(lc::View{TargetType,PayloadType},entity::Context{TargetType},ls::Control,item::Ref{DraggedType},drag::DropEvent);
struct Capture @private {PayloadType value;entity::WeakEntity{TargetType} target;Callback callback;CanDrop can_drop;}
fn void drop(void* pointer) @private {Capture* capture=pointer;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn bool? deliver(void* pointer,gpui::App* app,ls::Scope scope,ls::Event event) @private {
 Capture* capture=pointer;entity::Entity{TargetType}? upgraded=capture.target.upgrade();
 if(catch error=upgraded){if(error==ownership::STALE_HANDLE||error==gpui::APP_CLOSED||error==gpui::ENTITY_CANCELLED)return false;return error~;}
 entity::Entity{TargetType} target=upgraded;defer target.release()!!;
 drag::Call* call=ls::scope_registry(scope)!.routing.drag;if(!call)return drag::STALE_DRAG_SCOPE~;bool accepted=false;
 target.@update(app;entity::Context{TargetType} context){if(!capture.can_drop||capture.can_drop({scope},context,{scope},{scope},call.drop)!){capture.callback({scope},context,{scope},{scope},call.drop)!;accepted=true;}}!;return accepted;
}
fn ls::Listener? adopt(ls::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType* source,Callback callback ,CanDrop can_drop=null){
 ls::Spec spec={.kind=ls::Kind.DROP,.phase=ls::Phase.BUBBLE};ls::admit(registry,spec,source)!;if(!callback)return gpui::INVALID_CALLBACK~;
 entity::validate_store{TargetType}(target.store)!;if(target.store.app!=registry.app)return gpui::WRONG_APP~;
 Capture* capture=mem::new(Capture);defer catch mem::free(capture);*capture={*source,target,callback ,can_drop};
 ls::Listener result=ls::publish(registry,spec,capture,&capture.value,PayloadType,&deliver,&drop,DraggedType)!;*source={};return result;
}
macro ls::Listener? bind(ls::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType value,Callback callback ,CanDrop can_drop=null){$assert !$defined(PayloadType.dispose):"Disposable capture requires adopt or bind_clone";return adopt(registry,target,&value,callback ,can_drop);}
macro ls::Listener? bind_clone(ls::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType value,Callback callback ,CanDrop can_drop=null){$assert $defined(PayloadType.clone):"Capture clone requires explicit clone";PayloadType copy=value.clone()!;defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}return adopt(registry,target,&copy,callback ,can_drop);}