module ui::accessibility;
import accessibility,ui::elements @public,ui::text_input,text::editing @public,gpui;
alias el=module ui::elements;alias a11y=module accessibility;alias edit=module text::editing;
fn edit::Change? Control.edit(self,ui::text_input::Controller* controller,edit::Buffer* buffer)
{
    Registry* registry=scope_registry(self.scope)!;
    if(!controller || !buffer)return a11y::INVALID_REQUEST~;
    if((uptr)buffer>=(uptr)controller && (uptr)buffer-(uptr)controller<ui::text_input::Controller::size)return edit::INVALID_HISTORY~;
    a11y::ActionRequest request=*registry.request;el::SemanticEntry* entry=el::semantic_target(registry.tree,request)!;
    if(!entry.editable || entry.disabled || (entry.description && entry.description.value.flags & ((1U<<(uint)a11y::Flag.READ_ONLY)|(1U<<(uint)a11y::Flag.DISABLED))))return a11y::INVALID_REQUEST~;
    a11y::Snapshot* snapshot=registry.tree.state.semantics.store.state.current;
    if(snapshot.string(entry.text_run,a11y::StringProperty.VALUE)! != buffer.value()!)return ui::text_input::STALE_TEXT~;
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
            if(anchor.node!=entry.text_run || focus.node!=entry.text_run || anchor.character>=entry.offsets.len || focus.character>=entry.offsets.len)return a11y::INVALID_REQUEST~;
            change=candidate.select(entry.offsets[anchor.character],entry.offsets[focus.character])!;
        default:return a11y::INVALID_REQUEST~;
    }
    // All validation/history work precedes visible caller state changes.
    *buffer=candidate;controller.history=*staged;controller.target=entry.element;controller.drag={};
    bool composition=controller.cancel_composition();
    if(change.changed() || composition)registry.app.invalidate()!;
    return change;
}
