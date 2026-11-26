// Named contexts publish with the existing keyed frame, independently of Element
// value copies. Context strings/ASTs and scope snapshots never retain OS state.
module ui::elements;
import input::context, input::bindings, input;
fn void? Frame.named_context(self, Node node, input::context::KeyContext* context)
{
    State* state = require_phase(self, Phase.BUILD)!;
    NodeData* data = validate_node(self, node)!;
    confine_tooltip(state,node.index)!;
    if (state.uniform_build && !path_equals(&state.nodes[state.uniform_row].path,&data.path) &&
        !path_ancestor(&state.nodes[state.uniform_row].path,&data.path)) return WRONG_PHASE~;
    if (!context || !context.valid()) return input::context::INVALID_CONTEXT~;
    state.candidate_named_contexts[node.index] = *context;
    data.context_index = node.index + 1;
}
fn void? collect_scopes(State* state, Path* target, bindings::ScopePath* output) @private
{
    output.count = 0;
    for (uint depth = 1; depth <= target.depth; depth++)
    {
        foreach (node : state.actions[:state.action_count])
        {
            Path* path = &state.slot_paths[node.id.slot - 1];
            if ((!node.context && !node.named_index) || path.depth != depth || !ancestor(path, target)) continue;
            if (output.count == bindings::CONTEXT_LIMIT || node.named_index > state.limits.nodes) return CAPACITY~;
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
    Path* path = resolve_path(self, target)!;
    bindings::ScopePath* stage = mem::new(bindings::ScopePath); defer mem::free(stage);
    collect_scopes(state, path, stage)!;
    *output = *stage;
}
struct ConditionalDispatch @private { bindings::ScopePath scopes; bindings::ResolvedKeymap resolved; }
fn ConditionalDispatch*? conditional_dispatch(Tree* tree, bindings::NamedKeymap* map, ElementId captured_origin = {}) @private
{
    State* state = validate_tree(tree)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!map || !map.valid()) return bindings::INVALID_MAP~;
    ConditionalDispatch* stage = mem::new(ConditionalDispatch);
    defer catch { mem::free(stage); }
    ElementId origin = captured_origin.slot ? captured_origin : (state.focused.slot ? state.focused : state.action_root);
    tree.key_scopes(origin, &stage.scopes)!;
    map.resolve(&stage.scopes, &stage.resolved)!;
    return stage;
}
fn void mark_named(Tree* tree, bindings::NamedKeymap* map, ChordResult* output) @private
{
    State* state = validate_tree(tree)!!;
    bool issued = false;
    foreach (&item : output.storage[:output.count])
    {
        if (item.kind != ChordKind.COMMAND) continue;
        if (!issued) { state.command_generation++; state.command_map = *map; issued = true; }
        item.command.named = true; item.command.named_generation = state.command_generation;
    }
}
fn void? Tree.key_chords_when(&self, bindings::NamedKeymap* map, input::Event event, ulong now, ChordResult* output, bool composing = false, bool consume_modifier = false)
{key_chords_when_impl(self,map,event,now,output,composing,consume_modifier)!;}
fn void? key_chords_when_impl(Tree* self, bindings::NamedKeymap* map, input::Event event, ulong now, ChordResult* output, bool composing, bool consume_modifier, ElementId captured_origin = {}) @private
{
    if (!output || !event.valid()) return input::INVALID_EVENT~;
    ConditionalDispatch* stage = conditional_dispatch(self, map, captured_origin)!; defer mem::free(stage);
    if (validate_tree(self)!!.command_generation == ulong::max) return GENERATION_EXHAUSTED~;
    key_chords_impl(self, &stage.resolved.map, event, now, output, composing, &stage.resolved.contexts, &stage.scopes, map, consume_modifier, captured_origin)!;
    mark_named(self, map, output);
}
fn void? Tree.expire_chords_when(&self, bindings::NamedKeymap* map, ulong now, ChordResult* output, bool composing = false)
{
    if (!output) return input::INVALID_EVENT~;
    ConditionalDispatch* stage = conditional_dispatch(self, map)!; defer mem::free(stage);
    if (validate_tree(self)!!.command_generation == ulong::max) return GENERATION_EXHAUSTED~;
    expire_chords_impl(self, &stage.resolved.map, now, output, composing, &stage.resolved.contexts, &stage.scopes, map)!;
    mark_named(self, map, output);
}
fn ActionRoute? Tree.binding_route_when(&self, bindings::NamedKeymap* map, KeyMatch match, bool composing = false)
{return binding_route_when_impl(self,map,match,composing);}
fn ActionRoute? binding_route_when_impl(Tree* self, bindings::NamedKeymap* map, KeyMatch match, bool composing, ElementId captured_origin = {}) @private
{
    if (!match.named) return STALE_ROUTE~;
    ConditionalDispatch* stage = conditional_dispatch(self, map, captured_origin)!; defer mem::free(stage);
    State* state = validate_tree(self)!;
    if (!match.named_generation || match.named_generation != state.command_generation || !state.command_map.same(map)) return STALE_ROUTE~;
    return binding_route_impl(self, &stage.resolved.map, match, composing, &stage.resolved.contexts, true, captured_origin);
}
// Caller asks for another candidate only when dispatch did not handle the
// previous action (or deliberately propagated). Copies do not grant exclusivity.
fn bool? Tree.next_binding_when(&self, bindings::NamedKeymap* map, KeyMatch* match, bool composing = false)
{
    if (!match || !match.named) return STALE_ROUTE~;
    ConditionalDispatch* stage = conditional_dispatch(self, map)!; defer mem::free(stage);
    State* state = validate_tree(self)!;
    if (!match.named_generation || match.named_generation != state.command_generation || !state.command_map.same(map)) return STALE_ROUTE~;
    (void)binding_route_impl(self, &stage.resolved.map, *match, composing, &stage.resolved.contexts, true)!;
    if (!stage.resolved.map.ordered) return false;
    bindings::Sequence keys = match.keys;
    bindings::Candidates candidates = stage.resolved.map.candidates(keys, stage.resolved.contexts.storage[:stage.resolved.contexts.count], match.repeat, &match.evidence)!;
    uint next = match.candidate_index + 1;
    if (next >= candidates.count) return false;
    match.candidate_index = next; match.action = candidates.storage[next].action; match.context = candidates.storage[next].context;
    return true;
}
// Informational copied snapshots. These wrappers use committed focus/scopes but
// do not dispatch or promise a handler; use the normal checked route to invoke.
fn void? Tree.bindings_for_action_when(&self, bindings::NamedKeymap* map, ui::Action action, bindings::BindingList* output)
{
    if (!output) return bindings::INVALID_BINDING~;
    ConditionalDispatch* stage = conditional_dispatch(self, map)!; defer mem::free(stage);
    map.bindings_for_action_in(action, &stage.scopes, output)!;
}
fn void? Tree.possible_bindings_when(&self, bindings::NamedKeymap* map, bindings::Stroke[] prefix, bindings::BindingList* output)
{
    if (!output) return bindings::INVALID_BINDING~;
    ConditionalDispatch* stage = conditional_dispatch(self, map)!; defer mem::free(stage);
    map.possible_next(prefix, &stage.scopes, output)!;
}
