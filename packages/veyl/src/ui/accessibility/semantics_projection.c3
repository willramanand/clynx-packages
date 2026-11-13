module ui::elements;
import accessibility @public,accessibility::action_handlers,accessibility::action_values,ui::accessibility @public;
import text::grapheme,ui,gpui,input::listeners;
alias a11y=module accessibility;alias sem=module ui::accessibility;
struct SemanticCapture @private {sem::Handler handler;Tree* tree;}
fn void SemanticCapture.dispose(&self){self.handler.dispose();*self={};}
fn void? semantic_callback(action_values::View{SemanticCapture} capture,a11y::Store* store,a11y::ActionRequest request) @private
{
    SemanticCapture* value=a11y::action_payload(capture.scope,SemanticCapture)!;
    if(&value.tree.state.semantics.store!=store)return sem::STALE_SEMANTICS~;
    sem::invoke(value.handler,value.tree,request)!;
}
fn a11y::NodeId? allocate_semantic_id(SemanticTree* runtime) @private
{if(runtime.next_node==ulong::max)return GENERATION_EXHAUSTED~;return (a11y::NodeId)runtime.next_node++;}
fn void? prepare_semantic_entries(State* state) @private
{
    SemanticTree* runtime=state.semantics;
    if(runtime.draft.used<state.node_count)runtime.draft.used=state.node_count;
    // Retained identities keep their accessibility node ids (first prior match wins).
    SemanticEntry[] prior=runtime.current.entries[:runtime.current.used];
    foreach(i,&old:prior)index_slot(state,old.element,(uint)i);
    defer foreach(&old:prior)unindex_slot(state,old.element);
    foreach(index,&source:state.nodes[:state.node_count])
    {
        SemanticEntry* entry=&runtime.draft.entries[index];entry.element=source.id;entry.path=source.path;entry.bounds=source.bounds;
        entry.editable=source.style.editable;entry.disabled=source.style.disabled;
        uint at=indexed_slot(state,source.id);
        if(at && prior[at-1].element.equals(source.id)){entry.node=prior[at-1].node;entry.text_run=prior[at-1].text_run;}
        if(!entry.node){entry.node=allocate_semantic_id(runtime)!;entry.text_run=allocate_semantic_id(runtime)!;}
    }
}
// Pushes and describes one displayed node; returns whether editor text runs
// follow its children. Kept out of the recursive walk so each tree level costs
// only project_semantic_node's small frame (Semantics is several KB).
fn bool? project_semantic_self(State* state,uint index) @noinline @private
{
    SemanticTree* runtime=state.semantics;SemanticEntry* entry=&runtime.draft.entries[index];NodeData* source=&state.nodes[index];
    sem::Semantics properties;if(entry.description)properties=entry.description.value;
    a11y::Role role=properties.has_role ? properties.role : a11y::Role.GENERIC_CONTAINER;
    if(properties.has_editor_text && (source.style.editable || (role!=a11y::Role.TEXT_INPUT && role!=a11y::Role.MULTILINE_TEXT_INPUT)))return sem::INVALID_SEMANTICS~;
    a11y::Frame frame=runtime.frame;entry.exposed=frame.push(entry.node,role)!;
    if(entry.exposed)
    {
        frame.bounds(entry.node,{entry.bounds.x,entry.bounds.y,entry.bounds.width,entry.bounds.height},state.device_scale)!;
        foreach(i,value:properties.strings)if(properties.string_mask&(1U<<(uint)i))frame.text(entry.node,(a11y::StringProperty)i,value)!;
        foreach(i,value:properties.numbers)if(value.present)frame.number(entry.node,(a11y::NumberProperty)i,value.value)!;
        foreach(i,value:properties.indices)if(value.present)frame.index(entry.node,(a11y::IndexProperty)i,value.value)!;
        for(uint i=0;i<18;i++)if(properties.flags&(1U<<i))frame.flag(entry.node,(a11y::Flag)i)!;
        if(source.style.disabled)frame.flag(entry.node,a11y::Flag.DISABLED)!;
        if(source.style.clips)frame.flag(entry.node,a11y::Flag.CLIPS_CHILDREN)!;
        frame.selected(entry.node,properties.selected.value,properties.selected.present)!;
        frame.expanded(entry.node,properties.expanded.value,properties.expanded.present)!;
        frame.toggled(entry.node,properties.toggled.value,properties.toggled.present)!;
        frame.orientation(entry.node,properties.orientation.value,properties.orientation.present)!;
        frame.live(entry.node,properties.live.value,properties.live.present)!;
        frame.direction(entry.node,properties.direction.value,properties.direction.present)!;
        bool clickable=(bool)source.style.action;
        for(uint action=0;action<3;action++)if(properties.builtin_actions&(1U<<action))frame.support(entry.node,(a11y::Action)action)!;
        if(state.listeners)foreach(listener:state.listeners.draft.nodes[index].owners.items[:state.listeners.draft.nodes[index].owners.count])if(listener.spec()!.kind==input::listeners::Kind.CLICK)clickable=true;
        if(!source.style.disabled)
        {
            if(clickable)frame.support(entry.node,a11y::Action.CLICK)!;
            if(source.style.accepts_focus)frame.support(entry.node,a11y::Action.FOCUS)!;
        }
        // Drawable projects nodes in prepaint; Div registers handlers only in paint.
        foreach(handler:properties.handlers[:properties.handler_count])
        {
            if(!node_visible(state,index)){frame.support(entry.node,handler.action()!)!;continue;}
            SemanticCapture capture={handler.clone()!,state.owner};defer capture.dispose();
            action_handlers::adopt{SemanticCapture}(frame,entry.node,handler.action()!,&capture,&semantic_callback)!;
        }
        String value=(String)state.text[source.text_offset:source.text_length];
        if((role==a11y::Role.LABEL || source.style.editable) && !(properties.string_mask&(1U<<(uint)a11y::StringProperty.VALUE)))frame.text(entry.node,a11y::StringProperty.VALUE,value)!;
    }
    return entry.exposed && (source.style.editable || properties.has_editor_text);
}
fn void? finish_semantic_node(State* state,uint index,bool editor) @noinline @private
{
    // Drawable invokes a11y_synthetic_children AFTER child prepaint and before
    // popping the parent node. Keep that order even for an editor container.
    if(editor)project_editor_text(state,index)!;
    a11y::Frame frame=state.semantics.frame;frame.pop()!;
}
fn void? project_semantic_node(State* state,uint index) @private
{
    if(!node_displayed(state,index))return;
    bool editor=project_semantic_self(state,index)!;
    for(uint child=state.nodes[index].first_child;child;child=state.nodes[child-1].next_sibling)project_semantic_node(state,child-1)!;
    finish_semantic_node(state,index,editor)!;
}
fn void? prepare_semantics(State* state) @private
{
    if(!state.semantics || !state.semantics.building)return;
    SemanticTree* runtime=state.semantics;
    // A second attempted commit after admission failure never appends a second
    // projection. The visual transaction must abort/rebuild after any fault.
    if(runtime.draft.epoch)return sem::STALE_SEMANTICS~;
    runtime.draft.epoch=state.epoch;prepare_semantic_entries(state)!;
    if(runtime.frame.store)
    {
        project_semantic_node(state,0)!;
        ElementId focused=painted_semantic_focus(state);
        SemanticEntry[] drafted=runtime.draft.entries[:runtime.draft.used];
        foreach(&entry:drafted)if(entry.exposed && entry.element.equals(focused)){runtime.frame.focus(entry.node)!;break;}
        foreach(&entry:drafted)
        {
            if(!entry.exposed || !entry.description)continue;
            if(entry.description.value.active_descendant)(void)runtime.frame.active_descendant(entry.node)!;
            foreach(relation:entry.description.value.relations[:entry.description.value.relation_count])
            {
                a11y::NodeId target;
                foreach(&other:drafted)if(other.exposed && path_equals(&other.path,&relation.target)){target=other.node;break;}
                if(!target)return sem::INVALID_SEMANTICS~;
                runtime.frame.relate(entry.node,relation.kind,target)!;
            }
        }
    }
    if(runtime.frame.store)(void)a11y::prepare_frame_commit(runtime.frame)!;
}
fn void publish_semantics(State* state) @private
{
    if(!state.semantics || !state.semantics.building)return;
    SemanticTree* runtime=state.semantics;SemanticBank* prior=runtime.current;
    runtime.current=runtime.draft;runtime.draft=prior;runtime.building=false;
    if(runtime.frame.store && a11y::publish_prepared_frame(&runtime.frame)!!)runtime.published_epoch=state.committed_epoch;
    drop_semantic_bank(prior);
}
