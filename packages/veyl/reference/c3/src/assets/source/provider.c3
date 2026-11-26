module assets::provider <Type>;
import assets @public;
alias LoadFn=fn bool?(Type*,assets::Name,assets::LoadContext);
alias ListFn=fn void?(Type*,assets::Name,assets::ListContext);
struct Callbacks { LoadFn load; ListFn list; }
struct Payload @private { Type value; Callbacks callbacks; }
fn bool? load(void* data,assets::Name path,assets::LoadContext context) @private
{ Payload* payload=data; return payload.callbacks.load(&payload.value,path,context); }
fn void? list(void* data,assets::Name path,assets::ListContext context) @private
{ Payload* payload=data; payload.callbacks.list(&payload.value,path,context)!; }
fn void drop(void* data) @private
{
    Payload* payload=data;
    $if $defined(Type.dispose): payload.value.dispose(); $endif
    mem::free(payload);
}
fn assets::Source? adopt(assets::SourceRegistry* registry,Type* source,Callbacks callbacks)
{
    assets::source_registry_ok(registry)!;
    if (!source || !callbacks.load || !callbacks.list) return assets::INVALID_PROVIDER~;
    if (registry.call) return assets::BUSY~;
    Payload* payload=mem::new(Payload); *payload={*source,callbacks};
    defer catch mem::free(payload); // Admission failure preserves caller-owned value.
    assets::Source result=assets::register_source(registry,payload,{&load,&list,&drop})!;
    *source={}; return result;
}
macro assets::Source? create(assets::SourceRegistry* registry,Type value,Callbacks callbacks)
{
    $assert !$defined(Type.dispose) : "Disposable asset providers require explicit adopt";
    return adopt(registry,&value,callbacks);
}
