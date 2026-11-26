// Typed external file-drop callback plus optional source-style can_drop.
// Reuses checked bank/weak target/capture scope; no retained native data.
module input::listeners::files <TargetType,PayloadType>;
import input::listeners @public,input::listeners::capture,gpui @public,gpui::entity @public,ownership;
alias entity=module gpui::entity;
alias View=input::listeners::capture::View{TargetType,PayloadType};
alias Context=entity::Context{TargetType};
alias Callback=fn void?(View capture,Context target,listeners::Control control,listeners::Event event);
alias CanDrop=fn bool?(View capture,Context target,listeners::Control control,listeners::Event event);
struct Capture @private {PayloadType value;entity::WeakEntity{TargetType} target;Callback callback;CanDrop can_drop;}
fn void drop(void* pointer) @private
{Capture* capture=pointer;$if $defined(PayloadType.dispose):capture.value.dispose();$endif mem::free(capture);}
fn bool? deliver(void* pointer,gpui::App* app,listeners::Scope scope,listeners::Event event) @private
{
    Capture* capture=pointer;entity::Entity{TargetType}? upgraded=capture.target.upgrade();
    if(catch error=upgraded){if(error==ownership::STALE_HANDLE||error==gpui::APP_CLOSED||error==gpui::ENTITY_CANCELLED)return false;return error~;}
    entity::Entity{TargetType} target=upgraded;defer target.release()!!;bool accepted=false;
    target.@update(app;Context context){
        if(!capture.can_drop||capture.can_drop({scope},context,{scope},event)!){capture.callback({scope},context,{scope},event)!;accepted=true;}
    }!;return accepted;
}
fn listeners::Listener? adopt(listeners::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType* source,Callback callback,CanDrop can_drop=null)
{
    listeners::admit(registry,listeners::file_drop(),source)!;if(!callback)return gpui::INVALID_CALLBACK~;
    entity::validate_store{TargetType}(target.store)!;if(target.store.app!=registry.app)return gpui::WRONG_APP~;
    Capture* capture=mem::new(Capture);defer catch mem::free(capture);*capture={*source,target,callback,can_drop};
    listeners::Listener result=listeners::publish(registry,listeners::file_drop(),capture,&capture.value,PayloadType,&deliver,&drop)!;*source={};return result;
}
macro listeners::Listener? bind(listeners::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType value,Callback callback,CanDrop can_drop=null)
{$assert !$defined(PayloadType.dispose):"Disposable file-drop capture requires adopt or bind_clone";return adopt(registry,target,&value,callback,can_drop);}
macro listeners::Listener? bind_clone(listeners::Registry* registry,entity::WeakEntity{TargetType} target,PayloadType value,Callback callback,CanDrop can_drop=null)
{$assert $defined(PayloadType.clone):"Clone requires explicit capture clone";PayloadType copy=value.clone()!;defer {$if $defined(PayloadType.dispose):copy.dispose();$endif}return adopt(registry,target,&copy,callback,can_drop);}
