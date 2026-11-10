// Original bounded C3 adaptation of the pinned GPUI context.rs is_superset
// structural heuristic. This is not a complete Boolean implication solver.
module input::context;
struct Coverage @private
{
    Predicate* left;
    Predicate* right;
    char[NODE_LIMIT * NODE_LIMIT] equality, covers;
}
fn bool same_node(Coverage* state, uint left, uint right) @private
{
    uint index = left * NODE_LIMIT + right;
    if (state.equality[index]) return state.equality[index] == 2;
    Node a = state.left.nodes[left]; Node b = state.right.nodes[right];
    bool result = a.operation == b.operation;
    if (result)
    {
        if (a.operation == Operation.IDENTIFIER) { result = equal(token(state.left, left), token(state.right, right)); }
        else
        {
            result = same_node(state, a.left, b.left);
            if (result && a.operation != Operation.NOT) result = same_node(state, a.right, b.right);
        }
    }
    state.equality[index] = result ? 2 : 1; return result;
}
fn bool covers_node(Coverage* state, uint left, uint right) @private
{
    uint index = left * NODE_LIMIT + right;
    if (state.covers[index]) return state.covers[index] == 2;
    bool result = same_node(state, left, right);
    Node a = state.left.nodes[left]; Node b = state.right.nodes[right];
    if (!result)
    {
        if (a.operation == Operation.OR) { result = covers_node(state, a.left, right) || covers_node(state, a.right, right); }
        else if (b.operation == Operation.DESCENDANT) { result = covers_node(state, left, b.right); }
        else if (b.operation == Operation.AND) { result = covers_node(state, left, b.left) || covers_node(state, left, b.right); }
    }
    state.covers[index] = result ? 2 : 1; return result;
}
fn bool? Predicate.is_superset(&self, Predicate* other)
{
    if (!other || !self.valid() || !other.valid()) return INVALID_PREDICATE~;
    Coverage* state = mem::new(Coverage); defer mem::free(state);
    state.left = self; state.right = other;
    return covers_node(state, self.root, other.root);
}
