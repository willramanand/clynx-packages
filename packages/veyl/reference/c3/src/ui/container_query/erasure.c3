// Prepared queries copy the normal checked descriptor and explicitly adopt
// their capture into the existing frame lifetime when attached.
module ui::container_query <Type>;
import ui::dynamic @public,ui::elements @public;
alias dynamic=module ui::dynamic;
alias el=module ui::elements;
fn void* prepared_value(void* payload) @private {Box* box=payload;return &box.value;}
fn void prepared_drop(void* payload) @private
{
    Box* box=payload;$if $defined(Type.dispose):box.value.dispose();$endif
    box.value={};
}
fn void prepared_free(void* payload) @private {mem::free(payload);}
fn el::Node? prepared_attach(dynamic::Data* data,el::Frame frame,el::Node parent) @private
{
    Box* box=data.payload;
    el::Node node=adopt(frame,parent,data.description.value,&box.value,box.render)!;
    data.info.has_value=false;return node;
}
fn dynamic::AnyElement? prepare(dynamic::Registry* registry,el::Element description,Type* source,RenderFn callback)
{
    dynamic::registry_ok(registry)!;
    if(!source || !valid(description,callback))return el::CUSTOM_INVALID~;
    dynamic::Description* copy=dynamic::description(registry,description)!;defer catch dynamic::drop_description(copy);
    Box* box=mem::new(Box);defer catch mem::free(box);*box={*source,callback};
    dynamic::AnyElement result=dynamic::register_value(registry,Type,copy,box,{&prepared_attach,&prepared_value,&prepared_drop,&prepared_free})!;
    *source={};return result;
}
