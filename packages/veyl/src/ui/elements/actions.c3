// Original C3 adaptation of GPUI window.rs capture/bubble action dispatch.
// Pinned source and deliberate differences: docs/port-map.md. No Rust copied.
module ui::elements;
import ui, input::bindings;
excuse { INVALID_ACTION, INVALID_ROUTE, STALE_ROUTE }
const ACTION_LISTENERS = 8;
enum ActionPhase { CAPTURE, BUBBLE }
struct ActionListener { ui::Action action; ActionPhase phase; }
struct ActionNode { ElementId id; ActionListener[ACTION_LISTENERS] listeners; uint count; bindings::Context context; uint named_index; }
struct ActionEntry { ElementId handler; ui::Action action; ActionPhase phase; }
struct ActionRoute
{
    ulong tree, committed_epoch;
    ElementId origin;
    ui::Action action;
    ActionEntry[DEPTH * 2] entries;
    uint count, cursor;
    bool blocked, stopped;
}
struct ActionStep { bool present; ActionEntry entry; }
fn Element listen(Element element, ui::Action action, ActionPhase phase) @private
{
    if (element.action_listener_count >= ACTION_LISTENERS)
    {
        element.action_listener_count = ACTION_LISTENERS + 1; return element;
    }
    element.action_listeners[element.action_listener_count++] = {action, phase};
    return element;
}
fn Element Element.on_action(self, ui::Action action) => listen(self, action, ActionPhase.BUBBLE);
fn Element Element.capture_action(self, ui::Action action) => listen(self, action, ActionPhase.CAPTURE);
fn bool valid_action_listeners(Element element) @private
{
    if (element.action_listener_count > ACTION_LISTENERS) return false;
    for (uint i = 0; i < element.action_listener_count; i++)
    {
        ActionListener listener = element.action_listeners[i];
        if (!listener.action || listener.phase < ActionPhase.CAPTURE || listener.phase > ActionPhase.BUBBLE) return false;
        for (uint j = 0; j < i; j++)
        {
            ActionListener prior = element.action_listeners[j];
            if (prior.action == listener.action && prior.phase == listener.phase) return false;
        }
    }
    return true;
}
fn bool ancestor(Path prefix, Path target) @private
{
    if (!prefix.depth || prefix.depth > target.depth || target.depth > DEPTH) return false;
    for (uint i = 0; i < prefix.depth; i++) if (!path_segment_equal(prefix,target,i)) return false;
    return true;
}
fn void? append_action(State* state, ActionRoute* route, Path origin, uint depth, ActionPhase phase) @private
{
    foreach (node : state.actions[:state.action_count])
    {
        Path path = state.slots[node.id.slot - 1].path;
        if (path.depth != depth || !ancestor(path, origin)) continue;
        foreach (listener : node.listeners[:node.count])
        {
            if (listener.action != route.action || listener.phase != phase) continue;
            if (route.count == DEPTH * 2) return CAPACITY~;
            route.entries[route.count++] = {node.id, listener.action, phase};
        }
    }
}
fn ActionRoute? Tree.action_route(&self, ui::Action action, ElementId target = {})
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!action) return INVALID_ACTION~;
    if (!target.slot) target = state.focused.slot ? state.focused : state.action_root;
    Slot* origin = resolve(self, target)!;
    ActionRoute result = {.tree = self.identity, .committed_epoch = state.committed_epoch, .origin = target, .action = action};
    for (uint depth = 1; depth <= origin.path.depth; depth++) append_action(state, &result, origin.path, depth, ActionPhase.CAPTURE)!;
    for (uint depth = origin.path.depth; depth > 0; depth--) append_action(state, &result, origin.path, depth, ActionPhase.BUBBLE)!;
    return result;
}
fn ActionStep? Tree.next_action(&self, ActionRoute* route)
{
    State* state = validate_tree(self)!;
    if (state.active) return FRAME_BUSY~;
    if (state.layout_dirty) return STALE_LAYOUT~;
    if (!route || !route.action || route.count > DEPTH * 2 || route.cursor > route.count) return INVALID_ROUTE~;
    if (route.tree != self.identity || route.committed_epoch != state.committed_epoch) return STALE_ROUTE~;
    Slot* origin = resolve(self, route.origin)!;
    if (route.blocked || route.stopped || route.cursor == route.count) return {};
    ActionEntry entry = route.entries[route.cursor];
    if (entry.action != route.action || entry.phase < ActionPhase.CAPTURE || entry.phase > ActionPhase.BUBBLE) return INVALID_ROUTE~;
    Slot* handler = resolve(self, entry.handler)!;
    if (!ancestor(handler.path, origin.path)) return INVALID_ROUTE~;
    bool registered = false;
    foreach (node : state.actions[:state.action_count])
    {
        if (!node.id.equals(entry.handler)) continue;
        foreach (listener : node.listeners[:node.count])
        {
            if (listener.action == entry.action && listener.phase == entry.phase) registered = true;
        }
    }
    if (!registered) return STALE_ROUTE~;
    route.cursor++; route.blocked = entry.phase == ActionPhase.BUBBLE;
    return {true, entry};
}
fn void ActionRoute.propagate(&self) { self.blocked = false; }
fn void ActionRoute.stop(&self) { self.stopped = true; }
