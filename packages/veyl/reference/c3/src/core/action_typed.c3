// Typed immutable payload adapters for action_values.c3. Explicit clone/equality
// methods supply semantics; disposable payloads cannot use plain-copy admission.
module gpui::typed_action <Type>;
import gpui @public;
struct View {gpui::ActionView action;}
alias Builder=fn Type?(gpui::ActionJson json);
struct Payload @private {Type value;}
fn void drop_payload(void* pointer) @private
{Payload* payload=pointer;$if $defined(Type.dispose):payload.value.dispose();$endif mem::free(payload);}
fn void*? clone_payload(void* pointer) @private
{
    Payload* payload=pointer;Payload* copy=mem::new(Payload);defer catch mem::free(copy);
    $if $defined(Type.clone):copy.value=payload.value.clone()!;
    $else $assert !$defined(Type.dispose):"Disposable action payload requires explicit clone";copy.value=payload.value;
    $endif
    return copy;
}
fn bool equal_payload(void* left,void* right) @private
{
    $assert $defined(Type.equals):"Action payload requires semantic equals";
    return ((Payload*)left).value.equals(((Payload*)right).value);
}
// Builder function pointers are stored per declaration, not in mutable globals.
fn gpui::ActionType? declare(gpui::App* app,gpui::ActionDescriptor descriptor,Builder builder=null)
{
    gpui::ActionOps ops={&clone_payload,&equal_payload,&drop_payload};
    return gpui::declare_action(app,Type,descriptor,ops,(void*)builder,&build);
}
// Action::name_for_type for this payload type; copy owned by the caller allocator.
fn String? name_for_type(gpui::App* app,Allocator allocator)
{if(!app)return gpui::INVALID_CALLBACK~;return app.action_name_for_type(Type,allocator);}
fn gpui::ActionOwner? adopt(gpui::ActionType type,Type* source)
{
    if(!source)return gpui::INVALID_CALLBACK~;
    gpui::ActionDeclaration* declaration=gpui::action_declaration(type)!;
    if(type.concrete!=Type || declaration.ops.drop!=&drop_payload)return gpui::ACTION_TYPE_MISMATCH~;
    Payload* payload=mem::new(Payload);defer catch mem::free(payload);payload.value=*source;
    gpui::ActionOwner result=gpui::admit_action(type,payload)!;*source={};return result;
}
macro gpui::ActionOwner? create(gpui::ActionType type,Type value)
{$assert !$defined(Type.dispose):"Disposable action payload requires adopt or clone_owned";return adopt(type,&value);}
macro gpui::ActionOwner? clone_owned(gpui::ActionType type,Type value)
{
    $assert $defined(Type.clone):"Action payload clone requires explicit clone";
    Type copy=value.clone()!;bool admitted=false;
    $if $defined(Type.dispose):defer if(!admitted)copy.dispose();$endif
    gpui::ActionOwner result=adopt(type,&copy)!;admitted=true;return result;
}
fn View? downcast(gpui::ActionView action)
{if(gpui::action_view_record(action)!.type.concrete!=Type)return gpui::ACTION_TYPE_MISMATCH~;return {action};}
fn Type*? access(View view) @private
{
    gpui::ActionRecord* record=gpui::action_view_record(view.action)!;
    if(record.type.concrete!=Type)return gpui::ACTION_TYPE_MISMATCH~;
    return &((Payload*)record.payload).value;
}
macro Type? View.read(self)
{$assert !$defined(Type.dispose):"Disposable action payload requires clone_owned";return *access(self)!;}
macro Type? View.clone_owned(self)
{$assert $defined(Type.clone):"Action payload requires explicit clone";return access(self)!.clone();}
fn gpui::ActionOwner? build(gpui::ActionType type,gpui::ActionJson json,void* callback) @private
{
    Builder builder=(Builder)callback;if(!builder)return gpui::ACTION_NO_JSON~;
    Type value=builder(json)!;bool admitted=false;
    $if $defined(Type.dispose):defer if(!admitted)value.dispose();$endif
    gpui::ActionOwner result=adopt(type,&value)!;admitted=true;return result;
}
// C3 unit declarations explicitly supply their type; no Rust inventory expansion.
// C3 rejects zero-sized structs; use a distinct one-byte marker type per unit.
module gpui::unit_action <Type>;
import gpui @public;
fn void drop_unit(void* pointer) @private {mem::free(pointer);}
fn void*? clone_unit(void* pointer) @private {return mem::new(Type);}
fn bool equal_unit(void* left,void* right) @private {return true;}
fn gpui::ActionOwner? build_unit(gpui::ActionType type,gpui::ActionJson json,void* unused) @private
{
    // Explicit {} default hook; null and fields are rejected by this adapter.
    json.require_fields({})!;void* value=mem::new(Type);defer catch mem::free(value);
    return gpui::admit_action(type,value);
}
macro gpui::ActionType? declare(gpui::App* app,gpui::ActionDescriptor descriptor)
{
    $assert !$defined(Type.dispose):"Unit actions cannot contain disposable payloads";
    $assert Type::size==1:"Unit action requires a one-byte marker type";
    return gpui::declare_action(app,Type,descriptor,{&clone_unit,&equal_unit,&drop_unit},null,&build_unit);
}
