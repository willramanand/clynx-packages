module ui::elements;
import accessibility @public,ui::accessibility @public,gpui;
alias a11y=module accessibility;alias sem=module ui::accessibility;
fn SemanticTree*? semantic_publication(Tree* tree,a11y::ActionRequest request) @private
{
    State* state=validate_tree(tree)!;SemanticTree* runtime=state.semantics;
    if(!runtime || runtime.host_retired || !runtime.store.state.current || runtime.published_epoch!=state.committed_epoch || state.layout_dirty)return sem::STALE_SEMANTICS~;
    a11y::Snapshot* snapshot=runtime.store.state.current;
    if(request.target.tree!=snapshot.tree || request.target.revision!=snapshot.revision)return a11y::STALE_NODE~;
    bool current=false;
    foreach(node:snapshot.data.nodes[:snapshot.data.count])if(node.id==request.target.id && node.incarnation==request.target.incarnation){current=true;break;}
    if(!current)return a11y::STALE_NODE~;
    if(!request.data.valid(request.action))return a11y::INVALID_REQUEST~;
    return runtime;
}
fn SemanticEntry*? semantic_target(Tree* tree,a11y::ActionRequest request) @private
{
    SemanticTree* runtime=semantic_publication(tree,request)!;
    foreach(&entry:runtime.current.entries[:runtime.current.used])if(entry.exposed && entry.node==request.target.id)return entry;
    return a11y::STALE_NODE~;
}
fn sem::SemanticDispatch? Tree.dispatch_accessibility(&self,a11y::ActionRequest request)
{
    State* state=validate_tree(self)!;
    if(state.active || listener_tree_busy(self) || (state.semantics && state.semantics.delivering))return FRAME_BUSY~;
    if(self.app.global_mutating)return gpui::GLOBAL_BUSY~;
    (void)semantic_publication(self,request)!;
    uint guard=enter_listener_tree(self)!;defer leave_listener_tree(guard);
    SemanticTree* runtime=state.semantics;runtime.delivering=true;defer runtime.delivering=false;
    a11y::Dispatch result=runtime.store.dispatch(request)!;
    ElementId target;
    if(result.delivered || result.fallback!=a11y::Builtin.NONE)target=semantic_target(self,request)!.element;
    return {result.delivered,result.fallback,target,result};
}
