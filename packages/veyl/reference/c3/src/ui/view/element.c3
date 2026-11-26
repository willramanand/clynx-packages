// Typed views prepared as owned dynamic elements; model identity is unchanged.
module ui::view <Type>;
import ui::dynamic @public;
import ui::elements;
alias dynamic=module ui::dynamic;
alias el=module ui::elements;
fn void* element_value(void* payload) @private => payload;
fn void element_drop(void* payload) @private { View* value=payload; value.dispose(); }
fn void element_free(void* payload) @private { mem::free(payload); }
fn el::Node? element_attach(dynamic::Data* data, el::Frame frame, el::Node parent) @private
{
    View* value=data.payload; return value.mount(frame,parent,data.description.value);
}
fn dynamic::AnyElement? prepare_element(dynamic::Registry* registry, el::Element description, View* source)
{
    dynamic::registry_ok(registry)!;
    if (!source) return el::INVALID_VIEW~;
    (void)source.id(registry.app)!;
    dynamic::Description* copy=dynamic::description(registry,description)!; defer catch dynamic::drop_description(copy);
    View* box=mem::new(View); defer catch mem::free(box); *box=*source;
    dynamic::AnyElement result=dynamic::register_value(registry,View,copy,box,{&element_attach,&element_value,&element_drop,&element_free})!;
    *source={}; return result;
}
