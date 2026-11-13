// Selected tab_stop.rs and div.rs paint registration semantics, Zed Industries,
// Apache-2.0, f0d896f2c18a543335eb155f729d36b624695591.
// Paths contain signed group indices then leaf index; equal groups do not gain
// an invented identity component. Both banks live in a private heap allocation.
module ui::elements;
import gpui;
struct TabGroup {int index;bool enabled;}
struct TabEntry @private {ElementId id;int[DEPTH+1] path;uint depth,ordinal;bool stop;}
struct TabBank @private {TabEntry[] entries;uint count;} // entries reserved to limits.nodes
struct TabOrder @private {TabBank[2] banks;uint current;}
fn Element Element.tab_group(self,int index=0){self.tab_grouping={index,true};return self;}
fn Element Element.no_tab_group(self){self.tab_grouping={};return self;}
// Registration requires a prepaint focus candidate and dedupes ids, so candidate_focus_count
// bounds the bank (each TabEntry carries a DEPTH+1 path: size to candidates, not nodes).
fn void? begin_tab_order(State* state) @private
{TabBank* bank=&state.tab_order.banks[1-state.tab_order.current];bank.count=0;@stable_ensure(bank.entries,state.candidate_focus_count,state.limits.nodes)!;}
fn void register_tab_node(State* state,uint index) @private
{
    NodeData* node=&state.nodes[index];
    if(!focus_entry(state.candidate_focus[:state.candidate_focus_count],node.id).id.slot)return;
    TabBank* bank=&state.tab_order.banks[1-state.tab_order.current];
    foreach(&entry:bank.entries[:bank.count])if(entry.id.equals(node.id))return;
    // At most one entry per candidate id; begin_tab_order sized the bank.
    TabEntry* entry=&bank.entries[bank.count];*entry={.id=node.id,.ordinal=bank.count};
    for(uint depth=1;depth<=node.path.depth;depth++)
    {
        foreach(&parent:state.nodes[:state.node_count])
        {
            if(parent.path.depth!=depth || !parent.style.tab_grouping.enabled)continue;
            if(path_equals(&parent.path,&node.path) || path_ancestor(&parent.path,&node.path))entry.path[entry.depth++]=parent.style.tab_grouping.index;
        }
    }
    gpui::FocusInfo info=node.focus_tracker.app ? node.focus_tracker.info()!!:(gpui::FocusInfo){0,true};
    entry.path[entry.depth++]=info.tab_index;entry.stop=info.tab_stop;bank.count++;
}
fn bool tab_after(TabEntry* left,TabEntry* right) @private
{
    uint count=left.depth<right.depth ? left.depth:right.depth;
    for(uint i=0;i<count;i++){if(left.path[i]!=right.path[i])return left.path[i]>right.path[i];}
    return left.depth!=right.depth ? left.depth>right.depth:left.ordinal>right.ordinal;
}
fn void complete_tab_order(State* state) @private
{
    // C3's existing retained virtual focused row keeps keyboard metadata despite
    // empty clipping. Preserve that extension after ordinary paint registration.
    foreach(index,&node:state.nodes[:state.node_count])
    {if(node_displayed(state,(uint)index) && node_visible(state,(uint)index) && variable_retained_focus_node(state,node))register_tab_node(state,(uint)index);}
    TabBank* bank=&state.tab_order.banks[1-state.tab_order.current];
    for(uint i=1;i<bank.count;i++)
    {
        TabEntry next=bank.entries[i];uint at=i;
        while(at && tab_after(&bank.entries[at-1],&next)){bank.entries[at]=bank.entries[at-1];at--;}
        bank.entries[at]=next;
    }
}
fn void commit_tab_order(State* state) @private {state.tab_order.current=1-state.tab_order.current;}
