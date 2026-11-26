module accessibility;
import text::unicode;
fn Frame? Store.begin_frame(&self,String title="",bool title_present=true)
{
    State* state=store_state(self)!;
    if (state.draft || state.delivering) return BUSY~;
    if (state.frame_serial==ulong::max) return GENERATION_EXHAUSTED~;
    if (title.len>PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(title)) return INVALID_PROPERTY~;
    Draft* draft=mem::new(Draft); draft.snapshot=mem::new(Snapshot); draft.listeners=mem::new(Listeners);
    draft.serial=++state.frame_serial; draft.active=active(state); draft.depth=1; draft.stack[0]=ROOT;
    draft.snapshot.tree=self.identity; draft.snapshot.thread=self.app.thread;
    Data* data=&draft.snapshot.data;
    data.count=1; data.nodes[0]={.id=ROOT,.parent=ROOT,.role=Role.WINDOW};
    if (title_present)
    {
        foreach (i,byte : title) data.text[i]=byte;
        data.text_count=(uint)title.len; data.nodes[0].strings[(uint)StringProperty.LABEL]={0,(uint)title.len,true};
    }
    state.draft=draft; return {self,self.identity,draft.serial};
}
fn bool? Frame.push(self,NodeId id,Role role,bool synthetic=false)
{
    Draft* draft=frame_state(self)!;
    if ((uint)role>181) return poison(draft,INVALID_NODE)~;
    if (draft.depth==DEPTH_LIMIT) return poison(draft,CAPACITY)~;
    NodeId parent=draft.stack[draft.depth-1];
    // GenericContainer mirrors GPUI Div role omission. Its descendants retain
    // their own stable IDs and attach to the nearest exposed ancestor.
    if (!draft.active || role==Role.GENERIC_CONTAINER) { draft.stack[draft.depth++]=parent; return false; }
    Data* data=&draft.snapshot.data;
    if (id==ROOT || find(data,id)) return poison(draft,DUPLICATE_NODE)~;
    if (data.count==NODE_LIMIT) return poison(draft,CAPACITY)~;
    data.nodes[data.count++]={.id=id,.parent=parent,.role=role,.synthetic=synthetic};
    draft.stack[draft.depth++]=id; return true;
}
fn void? Frame.pop(self)
{
    Draft* draft=frame_state(self)!;
    if (draft.depth<=1) return poison(draft,UNBALANCED_FRAME)~;
    draft.depth--;
}
fn bool? Frame.leaf(self,NodeId id,Role role,bool synthetic=false)
{ bool pushed=self.push(id,role,synthetic)!; self.pop()!; return pushed; }
fn void? Frame.focus(self,NodeId id)
{
    Draft* draft=frame_state(self)!; (void)frame_node(draft,id)!; Data* data=&draft.snapshot.data;
    if (data.has_focus) return poison(draft,INVALID_FOCUS)~;
    data.has_focus=true; data.real_focus=id; data.reported_focus=id;
}
fn bool? Frame.active_descendant(self,NodeId id)
{
    Draft* draft=frame_state(self)!; (void)frame_node(draft,id)!; Data* data=&draft.snapshot.data;
    if (!data.has_focus || !descendant(data,id,data.real_focus,true)) return false;
    if (data.has_active_descendant && data.active_descendant!=id) return poison(draft,INVALID_FOCUS)~;
    data.has_active_descendant=true; data.active_descendant=id; data.reported_focus=id; return true;
}
fn bool listeners_valid(Draft* draft) @private
{
    if (draft.listeners.count>LISTENER_LIMIT) return false;
    foreach (listener : draft.listeners.items[:draft.listeners.count])
    {
        uint index=find(&draft.snapshot.data,listener.node);
        if (!index || (uint)listener.action>21 || !listener.capture || !listener.payload || !listener.deliver || !listener.drop ||
            !(draft.snapshot.data.nodes[index-1].actions&(1U<<(uint)listener.action))) return false;
    }
    return true;
}
// Private two-phase publication for a retained visual/semantic transaction.
// Public mutation is sealed once prepared; the owning main-thread Tree holds
// the frame and its publication authority until scene commit or abort.
fn bool? prepare_frame_commit(Frame frame) @private
{
    Draft* draft=frame_state(frame,true,true)!; State* state=frame.store.state;
    if (draft.error) return draft.error~;
    if(draft.prepared)return draft.publish;
    if (draft.depth!=1) return poison(draft,UNBALANCED_FRAME)~;
    if (!data_valid(&draft.snapshot.data,false) || !listeners_valid(draft)) return poison(draft,INVALID_SNAPSHOT)~;
    // Source samples activation at frame start AND end. A halfway activation
    // waits for a new full frame; a halfway deactivation discards this update.
    if (!draft.active || !active(state)) {draft.prepared=true;return false;}
    if (state.revision==ulong::max) return poison(draft,GENERATION_EXHAUSTED)~;
    uint fresh=0;
    foreach (i,node : draft.snapshot.data.nodes[:draft.snapshot.data.count])
        if (i && (!state.current || !find(&state.current.data,node.id))) fresh++;
    if ((ulong)fresh>ulong::max-state.incarnation) return poison(draft,GENERATION_EXHAUSTED)~;
    ulong incarnation=state.incarnation;
    foreach (i,&node : draft.snapshot.data.nodes[:draft.snapshot.data.count])
    {
        uint old=state.current ? find(&state.current.data,node.id) : 0;
        node.incarnation=old ? state.current.data.nodes[old-1].incarnation : i ? ++incarnation : 1;
    }
    draft.snapshot.revision=state.revision+1;
    draft.prepared_incarnation=incarnation;draft.prepared=true;draft.publish=true;return true;
}
fn bool? publish_prepared_frame(Frame* frame) @private
{
    Draft* draft=frame_state(*frame,true,true)!;State* state=frame.store.state;
    if(!draft.prepared)return BUSY~;
    if(!draft.publish || !active(state)){dispose_draft(state);*frame={};return false;}
    Snapshot* old_snapshot=state.current; Listeners* old_listeners=state.listeners;
    state.current=draft.snapshot; state.listeners=draft.listeners;
    state.revision=draft.snapshot.revision; state.incarnation=draft.prepared_incarnation; state.needs_initial=false;
    draft.snapshot=null; draft.listeners=null; state.draft=null;
    mem::free(draft); *frame={};
    // Old resources retire only after complete publication. Main-thread callers
    // and independent copied snapshots never observe a partial new model.
    state.dropping=true; drop_listeners(old_listeners); if (old_snapshot) mem::free(old_snapshot); state.dropping=false;
    return true;
}
fn bool? Frame.commit(&self)
{(void)prepare_frame_commit(*self)!;return publish_prepared_frame(self);}
macro bool? Store.@frame(&self,String title; @body(Frame frame))
{
    Frame frame=self.begin_frame(title)!; defer frame.dispose();
    @body(frame);
    return frame.commit();
}
