module ui::elements;
import accessibility,ui::accessibility,text::grapheme,text::editing;
alias a11y=module accessibility;alias sem=module ui::accessibility;
fn a11y::Role semantic_role(SemanticEntry* entry) @private
{return entry.description && entry.description.value.has_role ? entry.description.value.role : a11y::Role.GENERIC_CONTAINER;}
fn String editor_value(State* state,uint index) @private
{
    SemanticEntry* entry=&state.semantics.draft.entries[index];
    if(entry.description && entry.description.value.has_editor_text)return entry.description.value.strings[(uint)a11y::StringProperty.VALUE];
    return (String)state.text[state.nodes[index].text_offset:state.nodes[index].text_length];
}
// Text-range roots of the native consumer (AccessKit Node::supports_text_ranges);
// mirrors native/accessibility/src/model.rs text_root.
fn bool text_root(a11y::Role role) @private
{
    switch(role)
    {
        case a11y::Role.LABEL:case a11y::Role.DOCUMENT:case a11y::Role.TERMINAL:case a11y::Role.TEXT_INPUT:
        case a11y::Role.MULTILINE_TEXT_INPUT:case a11y::Role.SEARCH_INPUT:case a11y::Role.DATE_INPUT:
        case a11y::Role.DATE_TIME_INPUT:case a11y::Role.WEEK_INPUT:case a11y::Role.MONTH_INPUT:case a11y::Role.TIME_INPUT:
        case a11y::Role.EMAIL_INPUT:case a11y::Role.NUMBER_INPUT:case a11y::Role.PASSWORD_INPUT:
        case a11y::Role.PHONE_NUMBER_INPUT:case a11y::Role.URL_INPUT:case a11y::Role.EDITABLE_COMBO_BOX:case a11y::Role.SPIN_BUTTON:
            return true;
        default:return false;
    }
}
struct EditorRuns @private {uint[] roots,links,order;bool[] marked;uint count;}
// Mirrors project_semantic_node order: an editor run follows its children.
fn void collect_editor_runs(State* state,uint index,uint root,EditorRuns* runs) @private
{
    if(!node_displayed(state,index))return;
    SemanticEntry* entry=&state.semantics.draft.entries[index];NodeData* source=&state.nodes[index];
    a11y::Role role=semantic_role(entry);bool exposed=role!=a11y::Role.GENERIC_CONTAINER;
    uint inner=root;
    if(exposed && text_root(role)){runs.links[index]=root;inner=index+1;}
    for(uint child=source.first_child;child;child=state.nodes[child-1].next_sibling)collect_editor_runs(state,child-1,inner,runs);
    if(exposed && (source.style.editable || (entry.description && entry.description.value.has_editor_text))){runs.roots[index]=inner;runs.order[runs.count++]=index;}
}
// The native bridge rejects (rule B, model.rs empty_runs_last) an empty TextRun
// that any later TextRun follows, in preorder, inside a shared text-root
// ancestor: consumer paragraph navigation never returns there. Such an empty
// editor run is omitted; its editor stays exposed without run or selection.
// Walk runs backward: each kept run marks its text-root ancestors.
fn void? plan_editor_runs(State* state) @private
{
    uint count=state.node_count;if(!count)return;
    EditorRuns runs={.roots=mem::new_array(uint,count),.links=mem::new_array(uint,count),.order=mem::new_array(uint,count),.marked=mem::new_array(bool,count)};
    defer{mem::free(runs.roots);mem::free(runs.links);mem::free(runs.order);mem::free(runs.marked);}
    collect_editor_runs(state,0,0,&runs);
    for(uint i=runs.count;i>0;i--)
    {
        uint index=runs.order[i-1];SemanticEntry* entry=&state.semantics.draft.entries[index];
        entry.run_omitted=false;
        if(!editor_value(state,index).len)for(uint root=runs.roots[index];root;root=runs.links[root-1])if(runs.marked[root-1]){entry.run_omitted=true;break;}
        if(entry.run_omitted)continue;
        for(uint root=runs.roots[index];root && !runs.marked[root-1];root=runs.links[root-1])runs.marked[root-1]=true;
    }
}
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
    uint anchor=uint::max;uint caret=uint::max;
    foreach(i,offset:entry.offsets){if(offset==selection.anchor)anchor=(uint)i;if(offset==selection.caret)caret=(uint)i;}
    if(anchor==uint::max || caret==uint::max)return a11y::INVALID_PROPERTY~;
    // An omitted empty run takes the selection that points into it.
    if(entry.run_omitted)return;
    (void)frame.leaf(entry.text_run,a11y::Role.TEXT_RUN,true)!;
    frame.text(entry.text_run,a11y::StringProperty.VALUE,value)!;
    frame.character_lengths(entry.text_run,lengths[:boundaries.count-1])!;
    frame.selection(entry.node,{{entry.text_run,anchor},{entry.text_run,caret}})!;
}
