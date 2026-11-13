module ui::elements;
import accessibility,ui::accessibility,text::grapheme,text::editing;
alias a11y=module accessibility;alias sem=module ui::accessibility;
fn void? project_editor_text(State* state,uint index) @private
{
    SemanticTree* runtime=state.semantics;SemanticEntry* entry=&runtime.draft.entries[index];NodeData* source=&state.nodes[index];
    a11y::Frame frame=runtime.frame;String value=(String)state.text[source.text_offset:source.text_length];
    text::editing::Selection selection=source.style.selection;
    if(entry.description && entry.description.value.has_editor_text)
    {value=entry.description.value.strings[(uint)a11y::StringProperty.VALUE];selection=entry.description.value.editor_selection;}
    else if(entry.description && (entry.description.value.string_mask&(1U<<(uint)a11y::StringProperty.VALUE)) && entry.description.value.strings[(uint)a11y::StringProperty.VALUE]!=value)return sem::INVALID_SEMANTICS~;
    text::grapheme::Boundaries boundaries=text::grapheme::boundaries(value)!;
    entry.offsets=mem::new_array(uint,boundaries.count);foreach(i,offset:boundaries.offsets[:boundaries.count])entry.offsets[i]=offset;
    char[text::grapheme::LIMIT] lengths;
    for(uint i=1;i<boundaries.count;i++){uint length=boundaries.offsets[i]-boundaries.offsets[i-1];if(length>255)return a11y::CAPACITY~;lengths[i-1]=(char)length;}
    (void)frame.leaf(entry.text_run,a11y::Role.TEXT_RUN,true)!;
    frame.text(entry.text_run,a11y::StringProperty.VALUE,value)!;
    frame.character_lengths(entry.text_run,lengths[:boundaries.count-1])!;
    uint anchor=uint::max;uint caret=uint::max;
    foreach(i,offset:entry.offsets){if(offset==selection.anchor)anchor=(uint)i;if(offset==selection.caret)caret=(uint)i;}
    if(anchor==uint::max || caret==uint::max)return a11y::INVALID_PROPERTY~;
    frame.selection(entry.node,{{entry.text_run,anchor},{entry.text_run,caret}})!;
}
