module ui::accessibility;
import accessibility,ui::elements @public,ui::text_input,text::editing @public,gpui;
alias el=module ui::elements;alias a11y=module accessibility;alias edit=module text::editing;
// Projection omits an empty run another run follows in a shared text root.
fn String? published_value(el::SemanticEntry* entry,a11y::Snapshot* snapshot) @private
{return entry.run_omitted ? "" : snapshot.string(entry.text_run,a11y::StringProperty.VALUE);}
fn el::SemanticEntry*? checked_editor(Registry* registry,String expected_value) @private
{
    a11y::ActionRequest request=*registry.request;
    el::SemanticEntry* entry=el::semantic_target(registry.tree,request)!;
    bool custom=entry.description && entry.description.value.has_editor_text;
    if((!entry.editable && !custom) || entry.disabled || (entry.description && entry.description.value.flags & ((1U<<(uint)a11y::Flag.READ_ONLY)|(1U<<(uint)a11y::Flag.DISABLED))))return a11y::INVALID_REQUEST~;
    a11y::Snapshot* snapshot=registry.tree.state.semantics.store.state.current;
    a11y::Node node;snapshot.copy_node(entry.node,&node)!;
    if(node.role!=a11y::Role.TEXT_INPUT && node.role!=a11y::Role.MULTILINE_TEXT_INPUT)return a11y::INVALID_REQUEST~;
    switch(request.action)
    {
        case a11y::Action.SET_VALUE:
        case a11y::Action.REPLACE_SELECTED_TEXT:
            if(request.data.kind!=a11y::DataKind.VALUE)return a11y::INVALID_REQUEST~;
        case a11y::Action.SET_TEXT_SELECTION:break;
        default:return a11y::INVALID_REQUEST~;
    }
    if(published_value(entry,snapshot)! != expected_value)return ui::text_input::STALE_TEXT~;
    return entry;
}
// Custom editors stage their own history/composition. This checks the current
// scoped publication and committed text before their caller-owned transaction.
fn void? Control.validate_editor(self,String expected_value)
{(void)checked_editor(scope_registry(self.scope)!,expected_value)!;}
fn edit::Selection? Control.selection(self,String expected_value)
{
    Registry* registry=scope_registry(self.scope)!;
    el::SemanticEntry* entry=checked_editor(registry,expected_value)!;
    a11y::ActionRequest request=*registry.request;
    if(request.action!=a11y::Action.SET_TEXT_SELECTION)return a11y::INVALID_REQUEST~;
    a11y::TextPosition anchor=request.data.selection.anchor; a11y::TextPosition focus=request.data.selection.focus;
    if(entry.run_omitted || anchor.node!=entry.text_run || focus.node!=entry.text_run || anchor.character>=entry.offsets.len || focus.character>=entry.offsets.len)return a11y::INVALID_REQUEST~;
    return {entry.offsets[anchor.character],entry.offsets[focus.character]};
}
fn edit::Change? Control.edit(self,ui::text_input::Controller* controller,edit::Buffer* buffer)
{
    Registry* registry=scope_registry(self.scope)!;
    if(!controller || !buffer)return a11y::INVALID_REQUEST~;
    if((uptr)buffer>=(uptr)controller && (uptr)buffer-(uptr)controller<ui::text_input::Controller::size)return edit::INVALID_HISTORY~;
    a11y::ActionRequest request=*registry.request;el::SemanticEntry* entry=el::semantic_target(registry.tree,request)!;
    if(!entry.editable || entry.disabled || (entry.description && entry.description.value.flags & ((1U<<(uint)a11y::Flag.READ_ONLY)|(1U<<(uint)a11y::Flag.DISABLED))))return a11y::INVALID_REQUEST~;
    a11y::Snapshot* snapshot=registry.tree.state.semantics.store.state.current;
    if(published_value(entry,snapshot)! != buffer.value()!)return ui::text_input::STALE_TEXT~;
    edit::History* staged=mem::new(edit::History);defer mem::free(staged);
    if(controller.target.equals(entry.element))*staged=controller.history;
    edit::validate_history(staged,buffer)!;
    edit::Buffer candidate=*buffer;edit::Change change;
    switch(request.action)
    {
        case a11y::Action.SET_VALUE:
            if(request.data.kind!=a11y::DataKind.VALUE)return a11y::INVALID_REQUEST~;
            change=staged.set_value(&candidate,(String)request.data.value[:request.data.length])!;
        case a11y::Action.REPLACE_SELECTED_TEXT:
            change=staged.replace(&candidate,(String)request.data.value[:request.data.length])!;
        case a11y::Action.SET_TEXT_SELECTION:
            a11y::TextPosition anchor=request.data.selection.anchor; a11y::TextPosition focus=request.data.selection.focus;
            if(entry.run_omitted || anchor.node!=entry.text_run || focus.node!=entry.text_run || anchor.character>=entry.offsets.len || focus.character>=entry.offsets.len)return a11y::INVALID_REQUEST~;
            change=candidate.select(entry.offsets[anchor.character],entry.offsets[focus.character])!;
        default:return a11y::INVALID_REQUEST~;
    }
    // All validation/history work precedes visible caller state changes.
    *buffer=candidate;controller.history=*staged;controller.target=entry.element;controller.drag={};
    bool composition=controller.cancel_composition();
    if(change.changed() || composition)registry.app.invalidate()!;
    return change;
}
