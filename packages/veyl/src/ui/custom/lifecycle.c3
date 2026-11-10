// Explicit typed C3 ownership adaptation; no implicit destructor/copy hooks.
module ui::custom <Type, LayoutState, PrepaintState>;
import ui::elements @public;
import ui::layout;
alias el=module ui::elements;
alias ly=module ui::layout;
struct Layout { ly::Size intrinsic; LayoutState state; }
alias RequestFn = fn Layout?(Type* value, el::CustomContext context);
alias MeasureFn = fn ly::Size?(Type* value, LayoutState* layout, el::CustomContext context, ly::Measurement input);
alias PrepaintFn = fn PrepaintState?(Type* value, LayoutState* layout, el::CustomContext context);
alias PaintFn = fn void?(Type* value, LayoutState* layout, PrepaintState* prepaint, el::CustomContext context);
struct Callbacks { RequestFn request; PrepaintFn prepaint; PaintFn paint; MeasureFn measure; }
struct Box @private
{
    Type value;
    LayoutState layout;
    PrepaintState prepaint;
    Callbacks callbacks;
    bool has_layout, has_prepaint;
}
fn void drop(void* payload) @private
{
    Box* box=payload;
    $if $defined(PrepaintState.dispose): if (box.has_prepaint) box.prepaint.dispose(); $endif
    $if $defined(LayoutState.dispose): if (box.has_layout) box.layout.dispose(); $endif
    $if $defined(Type.dispose): box.value.dispose(); $endif
    mem::free(box);
}
fn void? request(void* payload, el::CustomContext context, ly::Size* intrinsic) @private
{
    Box* box=payload;
    Layout result=box.callbacks.request(&box.value,context)!;
    box.layout=result.state; box.has_layout=true; *intrinsic=result.intrinsic;
}
fn ly::Size? measure(void* payload, el::CustomContext context, ly::Measurement input) @private
{
    Box* box=payload; return box.callbacks.measure(&box.value,&box.layout,context,input);
}
fn void? prepaint(void* payload, el::CustomContext context) @private
{
    Box* box=payload;
    box.prepaint=box.callbacks.prepaint(&box.value,&box.layout,context)!; box.has_prepaint=true;
}
fn void? paint(void* payload, el::CustomContext context) @private
{
    Box* box=payload; box.callbacks.paint(&box.value,&box.layout,&box.prepaint,context)!;
}
fn el::Node? adopt(el::Frame frame, el::Node parent, el::Element description, Type* source, Callbacks callbacks)
{
    (void)el::require_phase(frame,el::Phase.BUILD)!;
    if (!source || !callbacks.request || !callbacks.prepaint || !callbacks.paint || description.is_container ||
        description.text.len || description.has_image || description.shaped || description.editable || description.has_tracker) return el::CUSTOM_INVALID~;
    Box* box=mem::new(Box); defer catch mem::free(box);
    box.value=*source; box.callbacks=callbacks;
    el::Node node=frame.add(parent,description)!;
    el::State* state=el::validate_frame(frame)!!;
    state.nodes[node.index].custom={.payload=box,.request=&request,.measure=callbacks.measure ? &measure : null,
        .prepaint=&prepaint,.paint=&paint,.drop=&drop};
    *source={};
    return node;
}
macro el::Node? add(el::Frame frame, el::Node parent, el::Element description, Type value, Callbacks callbacks)
{
    $assert !$defined(Type.dispose) : "Disposable custom elements require explicit adopt";
    return adopt(frame,parent,description,&value,callbacks);
}
