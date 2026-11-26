// Styled one-shot frame canvas over checked ui::custom phase ownership.
// Pinned canvas.rs prepaint-result-to-paint semantics, Zed, Apache-2.0.
module ui::canvas <Type,PrepaintState>;
import ui::elements @public,ui::custom,ui::dynamic,ui::layout;
alias el=module ui::elements;
alias dynamic=module ui::dynamic;
alias PrepaintFn=fn PrepaintState?(Type* value,el::CustomContext context);
alias PaintFn=fn void?(Type* value,PrepaintState* prepared,el::CustomContext context);
struct Callbacks { PrepaintFn prepaint; PaintFn paint; }
struct LayoutState @private { uint unused; }
struct Value @private { Type value; Callbacks callbacks; }
fn void Value.dispose(&self)
{ $if $defined(Type.dispose): self.value.dispose(); $endif self.value={}; }
alias CustomLayout=custom::Layout{Value,LayoutState,PrepaintState};
alias CustomCallbacks=custom::Callbacks{Value,LayoutState,PrepaintState};
fn CustomLayout? request(Value* value,el::CustomContext context) @private => {};
fn PrepaintState? prepaint(Value* value,LayoutState* layout,el::CustomContext context) @private
{ return value.callbacks.prepaint(&value.value,context); }
fn void? paint(Value* value,LayoutState* layout,PrepaintState* prepared,el::CustomContext context) @private
{ value.callbacks.paint(&value.value,prepared,context)!; }
fn CustomCallbacks callbacks() @private => {&request,&prepaint,&paint,null};
fn el::Node? adopt(el::Frame frame,el::Node parent,el::Element description,Type* source,Callbacks functions)
{
    if (!source || !functions.prepaint || !functions.paint) return el::CUSTOM_INVALID~;
    Value value={*source,functions};
    el::Node node=custom::adopt{Value,LayoutState,PrepaintState}(frame,parent,description,&value,callbacks())!;
    *source={}; return node;
}
macro el::Node? add(el::Frame frame,el::Node parent,el::Element description,Type value,Callbacks functions)
{ $assert !$defined(Type.dispose) : "Disposable canvas values require explicit adopt"; return adopt(frame,parent,description,&value,functions); }
fn dynamic::AnyElement? prepare(dynamic::Registry* registry,el::Element description,Type* source,Callbacks functions)
{
    if (!source || !functions.prepaint || !functions.paint) return el::CUSTOM_INVALID~;
    Value value={*source,functions};
    dynamic::AnyElement result=custom::prepare{Value,LayoutState,PrepaintState}(registry,description,&value,callbacks())!;
    *source={}; return result;
}
