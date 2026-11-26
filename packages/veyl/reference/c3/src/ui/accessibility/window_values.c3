module ui::windows;
import ui::accessibility @public,accessibility,ui::elements @public,gpui;
alias sem=module ui::accessibility;alias a11y=module accessibility;alias el=module ui::elements;
fn void? AnyWindowHandle.enable_accessibility(self,String title="",bool force_disabled=false)
{Context scope=begin_context(self)!;defer end_context(scope);context_data(scope)!.tree.enable_accessibility(title,force_disabled)!;}
fn bool? AnyWindowHandle.request_accessibility(self,bool requested)
{Context scope=begin_context(self)!;defer end_context(scope);return context_data(scope)!.tree.request_accessibility(requested);}
fn void? AnyWindowHandle.set_accessibility_title(self,String title)
{Context scope=begin_context(self)!;defer end_context(scope);context_data(scope)!.tree.set_accessibility_title(title)!;}
fn sem::Status? AnyWindowHandle.semantic_status(self)=>access(self)!.tree.accessibility_status();
fn void? AnyWindowHandle.copy_accessibility_snapshot(self,a11y::Snapshot* output)=>access(self)!.tree.copy_accessibility_snapshot(output);
fn sem::SemanticDispatch? AnyWindowHandle.dispatch_accessibility(self,a11y::ActionRequest request)
{Context scope=begin_context(self)!;defer end_context(scope);return context_data(scope)!.tree.dispatch_accessibility(request);}
fn void? apply_semantic_focus(AnyWindowHandle handle,sem::SemanticDispatch result) @private
{
    Context scope=begin_context(handle)!;defer end_context(scope);Record* record=context_data(scope)!;
    if(result.fallback==a11y::Builtin.FOCUS){record.tree.focus(result.element)!;}
    else if(result.fallback==a11y::Builtin.BLUR){record.tree.focus({})!;}
    handle.refresh()!;
}
