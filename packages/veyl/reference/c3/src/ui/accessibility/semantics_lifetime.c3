module ui::elements;
import accessibility @public,ui::accessibility @public,gpui @public,text::unicode,ui;
import ui::dynamic @public;
alias a11y=module accessibility;alias sem=module ui::accessibility;
struct SemanticEntry @private
{
    sem::Owned* description;ElementId element;Path path;ui::Rect bounds;
    a11y::NodeId node,text_run;uint[] offsets;bool exposed,editable,disabled,run_omitted;
}
// `entries` is reserved to limits.nodes and committed through node_capacity
// (grow_side_stores); `used` bounds the entries ever written.
struct SemanticBank @private {SemanticEntry[] entries;uint used,text_count;ulong epoch;}
struct SemanticTree @private
{
    a11y::Store store;a11y::Frame frame;SemanticBank* current;SemanticBank* draft;
    char[a11y::PROPERTY_TEXT_LIMIT] title;uint title_length;
    ulong next_node,published_epoch,demand_serial,provider_generation,provider_revision;
    bool building,delivering,host_enabled,host_retired;
}
fn void? Tree.enable_accessibility(&self,String title="",bool force_disabled=false)
{
    State* state=validate_tree(self)!;
    if(state.active || listener_tree_busy(self))return FRAME_BUSY~;
    if(state.semantics)return gpui::ALREADY_INITIALIZED~;
    if(self.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(title.len>a11y::PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(title))return a11y::INVALID_PROPERTY~;
    SemanticTree* runtime=mem::new(SemanticTree);
    defer catch {release_semantic_bank(runtime.current,state.limits);release_semantic_bank(runtime.draft,state.limits);mem::free(runtime);}
    runtime.current=mem::new(SemanticBank);runtime.draft=mem::new(SemanticBank);
    foreach(bank:(SemanticBank*[]){runtime.current,runtime.draft})
    {@stable_reserve(bank.entries,state.limits.nodes)!;grow_semantic_bank(bank,state.node_capacity,state.limits)!;}
    runtime.store.init(self.app,force_disabled)!;
    runtime.next_node=1;
    foreach(i,byte:title)runtime.title[i]=byte;runtime.title_length=(uint)title.len;state.semantics=runtime;
}
fn bool? Tree.request_accessibility(&self,bool requested)
{
    State* state=validate_tree(self)!;
    if(!state.semantics)return a11y::NO_SNAPSHOT~;
    if(listener_tree_busy(self) || self.app.global_mutating)return FRAME_BUSY~;
    return state.semantics.store.request_active(requested);
}
fn SemanticTree*? semantic_title_admission(Tree* tree,String title) @private
{
    State* state=validate_tree(tree)!;
    if(state.active || listener_tree_busy(tree))return FRAME_BUSY~;
    if(tree.app.global_mutating)return gpui::GLOBAL_BUSY~;
    if(!state.semantics)return a11y::NO_SNAPSHOT~;
    if(title.len>a11y::PROPERTY_TEXT_LIMIT || !unicode::valid_utf8(title))return a11y::INVALID_PROPERTY~;
    return state.semantics;
}
fn void? Tree.set_accessibility_title(&self,String title)
{
    SemanticTree* runtime=semantic_title_admission(self,title)!;
    if((String)runtime.title[:runtime.title_length]==title)return;
    runtime.title={};foreach(i,byte:title)runtime.title[i]=byte;runtime.title_length=(uint)title.len;
    self.app.invalidate()!;
}
fn sem::Status? Tree.accessibility_status(&self)
{
    State* state=validate_tree(self)!;
    if(!state.semantics)return (sem::Status){};
    a11y::StoreStatus status=state.semantics.store.status()!;
    return {status.enabled,status.requested,status.active,status.needs_initial,status.revision,state.semantics.published_epoch};
}
fn void? Tree.copy_accessibility_snapshot(&self,a11y::Snapshot* output)
{
    State* state=validate_tree(self)!;
    if(state.active || listener_tree_busy(self))return FRAME_BUSY~;
    if(!state.semantics)return a11y::NO_SNAPSHOT~;
    state.semantics.store.copy_snapshot(output)!;
}
fn void? grow_semantic_bank(SemanticBank* bank,sz count,TreeLimits limits) @private
{@stable_ensure(bank.entries,count,limits.nodes)!;}
fn void release_semantic_bank(SemanticBank* bank,TreeLimits limits) @private
{if(!bank)return;@stable_release(bank.entries,limits.nodes);mem::free(bank);}
fn void drop_semantic_bank(SemanticBank* bank) @private
{
    foreach(&entry:bank.entries[:bank.used]){sem::drop_description(entry.description);mem::free(entry.offsets);}
    @stable_clear(bank.entries,bank.used);bank.used=0;bank.text_count=0;bank.epoch=0;
}
fn void abort_semantics(State* state) @private
{
    if(!state.semantics || !state.semantics.building)return;
    uint guard=enter_listener_tree(state.owner)!!;defer leave_listener_tree(guard);
    SemanticTree* runtime=state.semantics;
    if(runtime.frame.store)runtime.frame.dispose();drop_semantic_bank(runtime.draft);runtime.building=false;
}
fn void? begin_semantics(State* state,sem::SemanticRef root) @private
{
    if(!state.semantics || state.measurement)return;
    SemanticTree* runtime=state.semantics;
    if(runtime.building || runtime.delivering)return FRAME_BUSY~;
    // An inactive visual frame needs only keyed metadata, not an initial full
    // Snapshot allocation. A later activation waits for the next full frame.
    if(runtime.store.status()!.active)runtime.frame=runtime.store.begin_frame((String)runtime.title[:runtime.title_length])!;
    runtime.building=true;
    defer catch abort_semantics(state);
    if(runtime.frame.store)
    {
        if(!runtime.draft.used)runtime.draft.used=1;
        runtime.draft.entries[0].description=sem::copy_description(root,state.owner.app)!;
        if(runtime.draft.entries[0].description)runtime.draft.text_count=(uint)runtime.draft.entries[0].description.bytes.len;
    }
}
fn sem::Owned*? capture_semantics(State* state,sem::SemanticRef value) @private
{
    if(!state.semantics || !state.semantics.building || !state.semantics.frame.store)return null;
    sem::Owned* result=sem::copy_description(value,state.owner.app)!;defer catch sem::drop_description(result);
    if(result && result.bytes.len>(sz)(a11y::TEXT_LIMIT-state.semantics.draft.text_count))return a11y::CAPACITY~;
    return result;
}
fn void admit_semantics(State* state,uint index,sem::Owned* description) @private
{
    if(!state.semantics)return;
    if(state.semantics.draft.used<=index)state.semantics.draft.used=index+1;
    state.semantics.draft.entries[index].description=description;
    if(description)state.semantics.draft.text_count+=(uint)description.bytes.len;
}
fn void? close_semantics(State* state) @private
{
    if(!state.semantics)return;
    SemanticTree* runtime=state.semantics;
    if(runtime.building || runtime.delivering || runtime.store.state.delivering || runtime.store.state.draft)return FRAME_BUSY~;
    uint guard=enter_listener_tree(state.owner)!;defer leave_listener_tree(guard);
    runtime.store.close()!;drop_semantic_bank(runtime.draft);drop_semantic_bank(runtime.current);
    release_semantic_bank(runtime.draft,state.limits);release_semantic_bank(runtime.current,state.limits);mem::free(runtime);state.semantics=null;
}
fn bool semantic_cache_unsupported(State* state,uint index) @private
{return !state.nodes[index].style.semantic_description.empty() || (state.nodes[index].cache.description && !state.nodes[index].cache.description.value.semantic_description.empty()) || (state.semantics && state.semantics.draft.entries[index].description!=null);}
