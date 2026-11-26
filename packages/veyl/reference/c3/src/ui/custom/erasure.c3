// Prepared custom phase payloads transfer into the existing frame lifecycle.
module ui::custom <Type, LayoutState, PrepaintState>;
import ui::dynamic @public;
import ui::elements @public;
alias dynamic=module ui::dynamic;
alias el=module ui::elements;
struct Prepared @private { Type value; Callbacks callbacks; }
fn void* prepared_value(void* payload) @private { Prepared* box=payload; return &box.value; }
fn void prepared_drop(void* payload) @private
{
    Prepared* box=payload; $if $defined(Type.dispose): box.value.dispose(); $endif
    box.value={};
}
fn void prepared_free(void* payload) @private { mem::free(payload); }
fn el::Node? prepared_attach(dynamic::Data* data, el::Frame frame, el::Node parent) @private
{
    Prepared* box=data.payload;
    el::Node node=adopt(frame,parent,data.description.value,&box.value,box.callbacks)!;
    data.info.has_value=false; return node;
}
fn dynamic::AnyElement? prepare(dynamic::Registry* registry, el::Element description, Type* source, Callbacks callbacks)
{
    dynamic::registry_ok(registry)!;
    if (!source || !callbacks.request || !callbacks.prepaint || !callbacks.paint || description.text.len ||
        description.has_image || description.shaped || description.editable || description.has_tracker) return el::CUSTOM_INVALID~;
    dynamic::Description* copy=dynamic::description(registry,description)!; defer catch dynamic::drop_description(copy);
    Prepared* box=mem::new(Prepared); defer catch mem::free(box); *box={*source,callbacks};
    dynamic::AnyElement result=dynamic::register_value(registry,Type,copy,box,{&prepared_attach,&prepared_value,&prepared_drop,&prepared_free})!;
    *source={}; return result;
}
