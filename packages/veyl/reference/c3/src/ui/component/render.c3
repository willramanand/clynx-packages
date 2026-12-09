// Typed eager RenderOnce adaptation: consumed payload builds a keyed subtree.
module ui::component <Type>;
import ui::elements @public;
alias el=module ui::elements;
alias RenderFn = fn void?(Type* value, el::ComposeContext context);
fn void dispose_value(Type* value, el::State* state) @private
{
    bool busy=state.custom_busy; state.custom_busy=true; defer state.custom_busy=busy;
    $if $defined(Type.dispose): value.dispose(); $endif
}
fn el::Node? adopt(el::Frame frame, el::Node parent, el::Element description, Type* source, RenderFn render)
{
    (void)el::require_phase(frame,el::Phase.BUILD)!;
    if (!source || !render) return el::INVALID_COMPOSITION~;
    el::ComposeContext context=el::begin_composition(frame,parent,description,el::NamespaceKind.COMPONENT,Type)!;
    return render_admitted(context,source,render);
}
fn el::Node? render_admitted(el::ComposeContext context, Type* source, RenderFn render) @private
{
    el::Frame frame=context.frame;
    Type value=*source; *source={};
    el::State* state=el::validate_frame(frame)!!;
    defer dispose_value(&value,state);
    defer el::end_composition(context)!!;
    el::Node root=context.root()!;
    if (catch err=render(&value,context)) { el::poison_composition(frame); return err~; }
    if (state.compose_failed || state.custom_failed) return el::COMPOSITION_FAILED~;
    return root;
}
macro el::Node? add(el::Frame frame, el::Node parent, el::Element description, Type value, RenderFn render)
{
    $assert !$defined(Type.dispose) : "Disposable components require explicit adopt";
    return adopt(frame,parent,description,&value,render);
}
