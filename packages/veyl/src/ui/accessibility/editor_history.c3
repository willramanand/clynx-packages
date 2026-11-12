// C3 accessibility SetValue uses the same bounded History/Buffer transaction.
// Preserve the real pre-edit selection in undo, not a staged select-all caret.
module text::editing;
fn Change? History.set_value(&self,Buffer* current,String value)
{
    validate_history(self,current)!;Buffer candidate=*current;
    (void)candidate.select(0,candidate.length)!;Change change=candidate.replace(value)!;
    change.selection_changed=current.selected.anchor!=candidate.selected.anchor || current.selected.caret!=candidate.selected.caret;
    if(change.text_changed){record(self,current,candidate);}else{*current=candidate;}
    return change;
}
