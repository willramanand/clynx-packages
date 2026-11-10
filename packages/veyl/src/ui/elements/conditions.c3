// Named contexts publish with the existing keyed frame, independently of Element
// value copies. Context strings/ASTs and scope snapshots never retain OS state.
module ui::elements;
import input::context, input::bindings, input;
fn void? Frame.named_context(self, Node node, input::context::KeyContext* context)
{
    State* state = require_phase(self, Phase.BUILD)!;
    NodeData* data = validate_node(self, node)!;
    if (!context || !context.valid()) return input::context::INVALID_CONTEXT~;
    state.candidate_named_contexts[node.index] = *context;
    data.context_index = node.index + 1;
}
fn void? collect_scopes(State* state, Path target, bindings::ScopePath* output) @private
{
    output.count = 0;
    for (uint depth = 1; depth <= target.depth; depth++)
    {
        foreach (node : state.actions[:state.action_count])
        {
            Path path = state.slots[node.id.slot - 1].path;
            if ((!node.context && !node.named_index) || path.depth != depth || !ancestor(path, target)) continue;
            if (output.count == bindings::CONTEXT_LIMIT || node.named_index > LIMIT) return CAPACITY~;
            bindings::ScopeFrame* scope = &output.storage[output.count++];
            *scope = {.numeric = node.context, .has_named = node.named_index != 0};
            if (node.named_index) scope.named = state.named_contexts[node.named_index - 1];
        }
    }
}
fn void? Tree.key_scopes(&self, ElementId target, bindings::ScopePath* output)
{
    if (!output) return bindings::INVALID_BINDING~;
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    Path path = resolve(self, target)!.path;
    bindings::ScopePath* stage = mem::new(bindings::ScopePath); defer mem::free(stage);
    collect_scopes(state, path, stage)!;
    *output = *stage;
}
struct ConditionalDispatch @private { bindings::ScopePath scopes; bindings::ResolvedKeymap resolved; }
fn ConditionalDispatch*? conditional_dispatch(Tree* tree, bindings::NamedKeymap* map) @private
{
    State* state = validate_tree(tree)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!map || !map.valid()) return bindings::INVALID_MAP~;
    ConditionalDispatch* stage = mem::new(ConditionalDispatch);
    defer catch { mem::free(stage); }
    ElementId origin = state.focused.slot ? state.focused : state.action_root;
    tree.key_scopes(origin, &stage.scopes)!;
    map.resolve(&stage.scopes, &stage.resolved)!;
    return stage;
}
fn void mark_named(ChordResult* output) @private
{
    foreach (&item : output.storage[:output.count]) { if (item.kind == ChordKind.COMMAND) item.command.named = true; }
}
fn void? Tree.key_chords_when(&self, bindings::NamedKeymap* map, input::Event event, ulong now, ChordResult* output, bool composing = false)
{
    if (!output || !event.valid()) return input::INVALID_EVENT~;
    ConditionalDispatch* stage = conditional_dispatch(self, map)!; defer mem::free(stage);
    key_chords_impl(self, &stage.resolved.map, event, now, output, composing, &stage.resolved.contexts, &stage.scopes, map)!;
    mark_named(output);
}
fn void? Tree.expire_chords_when(&self, bindings::NamedKeymap* map, ulong now, ChordResult* output, bool composing = false)
{
    if (!output) return input::INVALID_EVENT~;
    ConditionalDispatch* stage = conditional_dispatch(self, map)!; defer mem::free(stage);
    expire_chords_impl(self, &stage.resolved.map, now, output, composing, &stage.resolved.contexts, &stage.scopes, map)!;
    mark_named(output);
}
fn ActionRoute? Tree.binding_route_when(&self, bindings::NamedKeymap* map, KeyMatch match, bool composing = false)
{
    if (!match.named) return STALE_ROUTE~;
    ConditionalDispatch* stage = conditional_dispatch(self, map)!; defer mem::free(stage);
    return binding_route_impl(self, &stage.resolved.map, match, composing, &stage.resolved.contexts, true);
}
