// Original C3 composition/identity adaptation. Pinned GPUI element.rs and view.rs
// source identities and remaining context/cache gaps: docs/api-audit.json.
module ui::elements;
import gpui;
excuse { INVALID_COMPOSITION, COMPOSITION_FAILED, STALE_COMPOSE_SCOPE, INVALID_VIEW }
enum NamespaceKind @private { COMPONENT, VIEW }
struct Namespace @private { typeid value_type; gpui::EntityId entity; ulong token; NamespaceKind kind; bool alive; }
struct ComposeEntry @private { ulong serial; uint root; }
struct ComposeContext { Frame frame; ulong serial; uint depth; }
struct NamespaceAdmission @private { Namespace value; uint index; }
fn bool same_namespace(Namespace value, NamespaceKind kind, typeid value_type, gpui::EntityId entity) @private =>
    value.alive && value.kind == kind && value.value_type == value_type && value.entity.equals(entity);
fn NamespaceAdmission? prepare_namespace(State* state, NamespaceKind kind, typeid value_type, gpui::EntityId entity) @private
{
    // O(distinct namespaces) per admission: live prefixes only, not the
    // node-capacity-sized stores (tree-capacity.md, linear-time fixes).
    foreach (i,value : state.namespace_candidates[:state.namespace_candidate_count])
    {
        if (same_namespace(value,kind,value_type,entity)) return {value,(uint)i};
    }
    Namespace value={.value_type=value_type,.entity=entity,.kind=kind,.alive=true};
    foreach (&prior : state.namespaces[:state.namespace_count])
    {
        if (same_namespace(*prior,kind,value_type,entity)) { value.token=prior.token; break; }
    }
    uint index=state.namespace_candidate_count;
    if (index >= state.namespace_candidates.len) return CAPACITY~;
    if (!value.token)
    {
        if (state.namespace_serial == ulong::max) return GENERATION_EXHAUSTED~;
        value.token=++state.namespace_serial;
    }
    return {value,index};
}
fn ComposeContext? begin_composition(Frame frame, Node parent, Element description, NamespaceKind kind, typeid value_type, gpui::EntityId entity={}) @private
{
    State* state=require_phase(frame,Phase.BUILD)!;
    if (state.compose_depth == DEPTH) return CAPACITY~;
    if (state.compose_serial == ulong::max) return GENERATION_EXHAUSTED~;
    NamespaceAdmission admission=prepare_namespace(state,kind,value_type,entity)!;
    Node root=frame.add(parent,description)!;
    state.namespace_candidates[admission.index]=admission.value;
    if (admission.index == state.namespace_candidate_count) state.namespace_candidate_count++;
    NodeData* node=&state.nodes[root.index];
    node.path.namespaces[node.path.depth-1]=admission.value.token;
    ulong serial=++state.compose_serial;
    state.compose_stack[state.compose_depth++]={serial,root.index};
    return {frame,serial,state.compose_depth};
}
fn State*? compose_scope(ComposeContext context) @private
{
    State* state=validate_frame(context.frame)!;
    if (!context.depth || context.depth != state.compose_depth || context.depth > DEPTH ||
        state.compose_stack[context.depth-1].serial != context.serial) return STALE_COMPOSE_SCOPE~;
    if (state.custom_busy) return WRONG_PHASE~;
    if (state.compose_failed) return COMPOSITION_FAILED~;
    if (state.phase != Phase.BUILD) return WRONG_PHASE~;
    return state;
}
fn void? end_composition(ComposeContext context) @private
{
    State* state=validate_frame(context.frame)!!;
    if (!context.depth || context.depth != state.compose_depth || state.compose_stack[context.depth-1].serial != context.serial)
    { return STALE_COMPOSE_SCOPE~; }
    state.compose_stack[--state.compose_depth]={};
}
fn Node? ComposeContext.root(self)
{
    State* state=compose_scope(self)!; return {self.frame,state.compose_stack[self.depth-1].root};
}
fn Node? ComposeContext.add(self, Element description) => self.frame.add(self.root()!,description);
fn Node? ComposeContext.child(self, Node parent, Element description)
{
    (void)compose_scope(self)!; return self.frame.add(parent,description);
}
fn gpui::App*? ComposeContext.app(self) { (void)compose_scope(self)!; return self.frame.tree.app; }
fn bool? ComposeContext.is_measurement(self) => compose_scope(self)!.measurement;
fn void poison_composition(Frame frame) @private { validate_frame(frame)!!.compose_failed=true; }
