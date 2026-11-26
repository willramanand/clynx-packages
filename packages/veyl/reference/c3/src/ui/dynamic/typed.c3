// Typed prepared component payloads and checked mutation scopes.
module ui::element <Type>;
import ui::dynamic @public, ui::component @public, ui::elements @public;
alias dynamic=module ui::dynamic;
alias component=module ui::component;
alias el=module ui::elements;
struct Context { dynamic::Borrow borrow; }
struct Box @private { Type value; component::RenderFn{Type} render; }
fn void* value_pointer(void* payload) @private { Box* box=payload; return &box.value; }
fn void drop_value(void* payload) @private
{
    Box* box=payload;
    $if $defined(Type.dispose): box.value.dispose(); $endif
    box.value={};
}
fn void free_box(void* payload) @private { mem::free(payload); }
fn el::Node? attach(dynamic::Data* data, el::Frame frame, el::Node parent) @private
{
    Box* box=data.payload;
    el::ComposeContext context=el::begin_composition(frame,parent,data.description.value,el::NamespaceKind.COMPONENT,Type)!;
    data.info.has_value=false;
    return component::render_admitted{Type}(context,&box.value,box.render);
}
fn dynamic::AnyElement? adopt(dynamic::Registry* registry, el::Element description, Type* source, component::RenderFn{Type} render)
{
    dynamic::registry_ok(registry)!;
    if (!source || !render) return el::INVALID_COMPOSITION~;
    dynamic::Description* copy=dynamic::description(registry,description)!; defer catch dynamic::drop_description(copy);
    Box* box=mem::new(Box); defer catch mem::free(box);
    *box={*source,render};
    dynamic::AnyElement result=dynamic::register_value(registry,Type,copy,box,{&attach,&value_pointer,&drop_value,&free_box})!;
    *source={}; return result;
}
macro dynamic::AnyElement? value(dynamic::Registry* registry, el::Element description, Type source, component::RenderFn{Type} render)
{
    $assert !$defined(Type.dispose) : "Disposable prepared elements require explicit adopt";
    return adopt(registry,description,&source,render);
}
macro void? @downcast_mut(dynamic::AnyElement source; @body(Context context))
{
    dynamic::Borrow borrow=dynamic::begin_borrow(source,Type)!;
    defer dynamic::end_borrow(borrow,Type)!!;
    Context context={borrow}; @body(context);
}
fn Type*? payload(Context context, bool require_value=true) @private
{
    dynamic::Data* data=dynamic::borrow_data(context.borrow,Type)!;
    if (require_value && !data.info.has_value) return dynamic::ELEMENT_EMPTY~;
    return data.operations.value(data.payload);
}
macro Type? Context.read(self)
{
    $assert !$defined(Type.dispose) : "Disposable element payloads require explicit clone_owned or typed operations";
    return *payload(self)!;
}
macro void? Context.set(self, Type value)
{
    $assert !$defined(Type.dispose) : "Disposable element payload replacement requires explicit adopt";
    Type* target=payload(self,false)!; *target=value;
    dynamic::borrow_data(self.borrow,Type)!.info.has_value=true;
}
macro Type? Context.clone_owned(self)
{
    $assert $defined(Type.clone) : "Element payload cloning requires an explicit clone method";
    return payload(self)!.clone();
}
fn Type? Context.take_state(self)
{
    Type* value=payload(self)!; Type result=*value; *value={};
    dynamic::borrow_data(self.borrow,Type)!.info.has_value=false; return result;
}
fn void? Context.adopt(self, Type* source)
{
    if (!source) return el::CUSTOM_INVALID~;
    Type* target=payload(self,false)!;
    if (source == target) return el::CUSTOM_INVALID~;
    dynamic::Data* data=dynamic::borrow_data(self.borrow,Type)!;
    bool had_value=data.info.has_value;
    Type old=*target; *target=*source; *source={}; data.info.has_value=true;
    data.working=true; defer data.working=false;
    $if $defined(Type.dispose): if (had_value) old.dispose(); $endif
}
