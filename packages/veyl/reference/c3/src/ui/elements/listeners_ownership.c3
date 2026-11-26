// Zed GPUI Div listener lifetime/paint registration concepts, Apache-2.0,
// f0d896f2c18a543335eb155f729d36b624695591. Explicit bounded C3 owner banks.
module ui::elements;
import platform::cursor;
import input::listeners @public,gpui @public,input,ui;
import ui::input_handler;
alias listeners=module input::listeners;
struct ListenerNode @private
{
    platform::cursor::Request drag_cursor;
    listeners::Set owners; ElementId id; Path path; ui::Rect bounds,hit; HitboxId hitbox;
    ui::input_handler::Handler input_handler;
    listeners::MouseDown down,captured; ulong key_generation; input::Key key;
    bool pending,captured_down,enabled,focusable,click,aux,drag_source,drag_spent,hover;
}
// `nodes`/`order` are reserved to limits.nodes and committed through
// node_capacity (grow_side_stores); `used` bounds the entries ever written.
struct ListenerBank @private { ListenerNode[] nodes; uint[] order; uint count, used; bool has_listeners; }
struct ListenerTree @private
{
    ListenerBank* current; ListenerBank* draft; ulong serial,focus_generation;
    listeners::DefaultToken token; input::Kind token_kind;
    bool building,default_blocked,token_used;
}
struct EventResult { ui::Action action; bool propagate,default_prevented,consumed; listeners::DefaultToken token; }
fn Element? Element.listen(self,listeners::Listener listener)
{
    (void)listener.spec()!;
    if(self.event_listeners.count==listeners::PER_ELEMENT_LIMIT)return CAPACITY~;
    self.event_listeners.items[self.event_listeners.count++]=listener;return self;
}
fn listeners::Set? clone_listeners(listeners::Set source,gpui::App* app) @private
{
    if(!source.valid())return INVALID_ELEMENT~;
    validate_drag_listeners(&source)!;
    listeners::Set result;defer catch drop_listeners(&result);
    foreach(listener:source.items[:source.count])
    {
        (void)listener.spec()!;
        if(listener.registry.app!=app)return gpui::WRONG_APP~;
        result.items[result.count++]=listener.clone()!;
    }
    return result;
}
fn void drop_listeners(listeners::Set* set) @private
{
    while(set.count){set.items[--set.count].dispose();}*set={};
}
fn void? grow_listener_bank(ListenerBank* bank,sz count,TreeLimits limits) @private
{@stable_ensure(bank.nodes,count,limits.nodes)!;@stable_ensure(bank.order,count,limits.nodes)!;}
fn void release_listener_bank(ListenerBank* bank,TreeLimits limits) @private
{if(!bank)return;@stable_release(bank.nodes,limits.nodes);@stable_release(bank.order,limits.nodes);mem::free(bank);}
fn ListenerTree*? ensure_listener_tree(State* state) @private
{
    if(state.listeners)return state.listeners;
    ListenerTree* runtime=mem::new(ListenerTree);
    defer catch {release_listener_bank(runtime.current,state.limits);release_listener_bank(runtime.draft,state.limits);mem::free(runtime);}
    runtime.current=mem::new(ListenerBank);runtime.draft=mem::new(ListenerBank);
    foreach(bank:(ListenerBank*[]){runtime.current,runtime.draft})
    {
        @stable_reserve(bank.nodes,state.limits.nodes)!;@stable_reserve(bank.order,state.limits.nodes)!;
        grow_listener_bank(bank,state.node_capacity,state.limits)!;
    }
    runtime.focus_generation=1;state.listeners=runtime;
    return runtime;
}
fn void drop_listener_bank(ListenerBank* bank) @private
{
    foreach(&node:bank.nodes[:bank.used]){drop_listeners(&node.owners);node.input_handler.dispose();}
    @stable_clear(bank.nodes,bank.used);bank.count=0;bank.used=0;bank.has_listeners=false;
}
fn void? reset_listener_draft(State* state,listeners::Set* root,ui::input_handler::Handler* input_handler) @private
{
    if(!state.listeners && !root.count && !input_handler.registry)return;
    ListenerTree* runtime=ensure_listener_tree(state)!;
    uint guard=enter_listener_tree(state.owner)!;defer leave_listener_tree(guard);
    drop_listener_bank(runtime.draft);runtime.building=true;runtime.token={};
    runtime.draft.used=1;runtime.draft.nodes[0].owners=*root;*root={};
    runtime.draft.nodes[0].input_handler=input_handler.take();
}
fn void publish_listener_node(State* state,uint index,listeners::Set* owners,ui::input_handler::Handler* input_handler) @private
{
    if(!owners.count && !input_handler.registry)return;
    // Frame.add created the tree before admitting the node.
    ListenerTree* runtime=state.listeners;
    if(runtime.draft.used<=index)runtime.draft.used=index+1;
    runtime.building=true;runtime.draft.nodes[index].owners=*owners;*owners={};
    runtime.draft.nodes[index].input_handler=input_handler.take();
}
fn void abort_listeners(State* state) @private
{
    if(!state.listeners || !state.listeners.building)return;
    uint guard=enter_listener_tree(state.owner)!!;defer leave_listener_tree(guard);
    drop_listener_bank(state.listeners.draft);state.listeners.building=false;
}
fn void? close_listeners(State* state) @private
{
    if(!state.listeners)return;
    uint guard=enter_listener_tree(state.owner)!;defer leave_listener_tree(guard);
    ListenerTree* runtime=state.listeners;
    drop_listener_bank(runtime.draft);drop_listener_bank(runtime.current);
    release_listener_bank(runtime.draft,state.limits);release_listener_bank(runtime.current,state.limits);mem::free(runtime);state.listeners=null;
}
fn void prepare_listener_nodes(State* state) @private
{
    if(!state.listeners)return;
    ListenerBank* bank=state.listeners.draft;bank.count=0;bank.has_listeners=false;
    if(bank.used<state.node_count)bank.used=state.node_count;
    foreach(index,&source:state.nodes[:state.node_count])
    {
        ListenerNode* node=&bank.nodes[index];
        node.id=source.id;node.path=source.path;node.bounds=source.bounds;
        node.hit=source.bounds.intersection(source.clip_bounds)!!;
        node.enabled=node_visible(state,(uint)index) && !source.style.disabled && node.hit.width>0 && node.hit.height>0;
        foreach (&ancestor:state.nodes[:state.node_count])if(ancestor.style.disabled && path_ancestor(&ancestor.path,&source.path))node.enabled=false;
        node.drag_cursor=source.style.mouse_cursor;node.focusable=source.style.accepts_focus;node.click=false;node.aux=false;node.drag_source=false;node.drag_spent=false;node.hover=false;node.hitbox=source.hitbox;
        foreach(listener:node.owners.items[:node.owners.count])
        {
            listeners::Spec spec=listener.spec()!!;
            node.click|=spec.kind==listeners::Kind.CLICK;node.aux|=spec.kind==listeners::Kind.AUX_CLICK;node.drag_source|=spec.kind==listeners::Kind.DRAG_START;node.hover|=spec.kind==listeners::Kind.HOVER;
        }
    }
}
fn void paint_listeners(State* state,uint index) @private
{
    paint_cursor_node(state,index);
    if(!state.listeners)return;
    ListenerBank* bank=state.listeners.draft;ListenerNode* node=&bank.nodes[index];
    if(node.owners.count && node.enabled)bank.has_listeners=true;
    bank.order[bank.count++]=index;
}
fn void commit_listeners(State* state) @private
{
    if(!state.listeners)return;
    ListenerTree* runtime=state.listeners;ListenerBank* candidate=runtime.draft;
    // Pending mouse/key state follows retained keyed identity across render.
    ListenerNode[] prior=runtime.current.nodes[:runtime.current.used];
    foreach(i,&old:prior)index_slot(state,old.id,(uint)i);
    foreach(&node:candidate.nodes[:candidate.used])
    {
        uint at=indexed_slot(state,node.id);
        if(!at || !prior[at-1].id.equals(node.id))continue;
        ListenerNode* old=&prior[at-1];
        node.down=old.down;node.pending=old.pending;node.key=old.key;node.key_generation=old.key_generation;
    }
    foreach(&old:prior)unindex_slot(state,old.id);
    ListenerBank* previous=runtime.current;runtime.current=candidate;runtime.draft=previous;
    runtime.building=false;runtime.token={};runtime.token_used=true;
    // Retain the old owners through visual/semantic publication. Their final
    // disposal can call arbitrary application code, including font invalidation.
}
fn void retire_listeners(State* state) @private
{
    if(state.listeners)drop_listener_bank(state.listeners.draft);
}
fn bool has_node_listeners(State* state,uint index) @private => state.listeners && state.listeners.draft.nodes[index].owners.count>0;
fn bool has_event_listeners(State* state) @private => state.listeners && state.listeners.current.has_listeners;
fn void cancel_listener_pending(State* state) @private
{
    if(!state.listeners)return;
    foreach(&node:state.listeners.current.nodes[:state.listeners.current.used]){node.pending=false;node.captured_down=false;node.key=input::Key.NONE;node.key_generation=0;}
}
fn void listener_focus_boundary(State* state) @private
{
    if(!state.listeners)return;
    if(state.listeners.focus_generation==ulong::max){cancel_listener_pending(state);state.listeners.focus_generation=1;}
    else {state.listeners.focus_generation++;}
}
fn listeners::DefaultToken? Tree.default_token(&self)
{
    State* state=validate_tree(self)!;
    if(state.active || listener_tree_busy(self))return FRAME_BUSY~;
    if(!has_event_listeners(state))return (listeners::DefaultToken){};
    if(!state.listeners.token.present() || state.listeners.token_used)return listeners::STALE_DEFAULT_TOKEN~;
    return state.listeners.token;
}
// A caller explicitly cancels a pending editor default rather than reusing it.
fn void? Tree.cancel_default(&self,listeners::DefaultToken token)
{(void)consume_listener_default(self,token)!;}
fn bool? consume_listener_default(Tree* tree,listeners::DefaultToken token,input::Kind kind=input::Kind.NONE) @private
{
    State* state=validate_tree(tree)!;
    if(state.active || listener_tree_busy(tree))return FRAME_BUSY~;
    if(!has_event_listeners(state))
    {if(token.present())return listeners::STALE_DEFAULT_TOKEN~;return true;}
    if(!token.present())return listeners::MISSING_DEFAULT_TOKEN~;
    ListenerTree* runtime=state.listeners;
    if(runtime.token_used || token.tree!=tree.identity || token.epoch!=state.committed_epoch || token.serial!=runtime.token.serial || !token.serial || runtime.token.tree!=tree.identity)return listeners::STALE_DEFAULT_TOKEN~;
    runtime.token_used=true;runtime.token={};
    if(kind!=input::Kind.NONE && runtime.token_kind!=kind)return listeners::STALE_DEFAULT_TOKEN~;
    return !runtime.default_blocked;
}
