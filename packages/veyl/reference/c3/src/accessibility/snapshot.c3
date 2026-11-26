module accessibility;
import platform, gpui;
fn void? Store.copy_snapshot(&self,Snapshot* output)
{
    State* state=store_state(self)!;
    if (!output || output==state.current || (state.draft && output==state.draft.snapshot)) return INVALID_OUTPUT~;
    if (!state.current) return NO_SNAPSHOT~;
    *output=*state.current;
}
fn void? snapshot_header(Snapshot* snapshot) @private
{
    if (!snapshot || !snapshot.tree || !snapshot.revision || !snapshot.thread) return INVALID_SNAPSHOT~;
    if (snapshot.thread!=platform::thread_id()) return gpui::WRONG_THREAD~;
    if (!snapshot.data.count || snapshot.data.count>NODE_LIMIT || snapshot.data.text_count>TEXT_LIMIT ||
        snapshot.data.character_count>CHARACTER_LIMIT || snapshot.data.relation_count>RELATION_LIMIT) return INVALID_SNAPSHOT~;
}
fn bool? Snapshot.valid(&self)
{ snapshot_header(self)!; return data_valid(&self.data); }
fn uint? snapshot_node(Snapshot* snapshot,NodeId id) @private
{
    snapshot_header(snapshot)!;
    uint index=find(&snapshot.data,id); if (!index) return INVALID_NODE~;
    if (!node_valid(&snapshot.data,&snapshot.data.nodes[index-1],true)) return INVALID_SNAPSHOT~;
    return index-1;
}
fn uint? Snapshot.count(&self) { snapshot_header(self)!; return self.data.count; }
fn void? Snapshot.copy_node(&self,NodeId id,Node* output)
{
    uint index=snapshot_node(self,id)!;
    if (!output) return INVALID_OUTPUT~;
    *output=self.data.nodes[index];
}
fn NodeStamp? Snapshot.stamp(&self,NodeId id)
{ uint index=snapshot_node(self,id)!; return {self.tree,self.revision,id,self.data.nodes[index].incarnation}; }
fn NodeId? Snapshot.focus(&self) { snapshot_header(self)!; return self.data.reported_focus; }
fn NodeId? Snapshot.real_focus(&self) { snapshot_header(self)!; return self.data.real_focus; }
fn bool? Snapshot.has_string(&self,NodeId id,StringProperty property)
{
    uint index=snapshot_node(self,id)!;
    if ((uint)property>19) return INVALID_PROPERTY~;
    return self.data.nodes[index].strings[(uint)property].present;
}
fn String? Snapshot.string(&self,NodeId id,StringProperty property)
{
    uint index=snapshot_node(self,id)!;
    if ((uint)property>19) return INVALID_PROPERTY~;
    TextRef text=self.data.nodes[index].strings[(uint)property];
    if (!text.present) return MISSING_PROPERTY~;
    return (String)self.data.text[text.offset:text.length];
}
fn char[]? Snapshot.character_lengths(&self,NodeId id)
{
    uint index=snapshot_node(self,id)!; ByteRef units=self.data.nodes[index].characters;
    if (!units.present) return MISSING_PROPERTY~;
    return self.data.characters[units.offset:units.length];
}
fn uint? Snapshot.children(&self,NodeId id,NodeId[] output)
{
    (void)snapshot_node(self,id)!; uint count=0;
    foreach (index,node : self.data.nodes[:self.data.count]) if (index && node.parent==id) count++;
    if (output.len<count) return CAPACITY~;
    uint cursor=0; foreach (index,node : self.data.nodes[:self.data.count]) if (index && node.parent==id) output[cursor++]=node.id;
    return count;
}
fn uint? Snapshot.relations(&self,NodeId id,RelationKind kind,NodeId[] output)
{
    (void)snapshot_node(self,id)!;
    if ((uint)kind>4) return INVALID_PROPERTY~;
    uint count=0; foreach (relation : self.data.relations[:self.data.relation_count]) if (relation.source==id && relation.kind==kind) count++;
    if (output.len<count) return CAPACITY~;
    uint cursor=0; foreach (relation : self.data.relations[:self.data.relation_count]) if (relation.source==id && relation.kind==kind) output[cursor++]=relation.target;
    return count;
}
