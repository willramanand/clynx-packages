module text::editing;
excuse { INVALID_HISTORY, HISTORY_DIVERGED }
const HISTORY_LIMIT = 16;
// Plain copied values, no native resources. Keep large History objects out of
// per-entity stores; callers can allocate one explicitly for an editing session.
struct History { Buffer[HISTORY_LIMIT] states; uint count, cursor; ulong expected_revision; }
fn void? validate_history(History* history, Buffer* current) @private
{
    validate(current)!;
    if (!history || history.count > HISTORY_LIMIT || (!history.count && history.cursor) || (history.count && history.cursor >= history.count)) return INVALID_HISTORY~;
    // Caller-owned history must not be edited through a pointer to one of its
    // internal snapshots. This is an ordinary branch in unchecked builds too.
    uptr start = (uptr)history;
    uptr value = (uptr)current;
    if (value >= start && value - start < History::size) return INVALID_HISTORY~;
    for (uint i = 0; i < history.count; i++) validate(&history.states[i])!;
    if (history.count && (current.revision != history.expected_revision || current.multiline != history.states[history.cursor].multiline || current.value()! != history.states[history.cursor].value()!)) return HISTORY_DIVERGED~;
}
fn void History.clear(&self) { self.count = 0; self.cursor = 0; self.expected_revision = 0; }
fn void record(History* history, Buffer* current, Buffer candidate) @private
{
    if (!history.count) { history.states[0] = *current; history.count = 1; history.cursor = 0; }
    // Capture the selection immediately before this content edit.
    history.states[history.cursor] = *current;
    history.count = history.cursor + 1; // a new edit discards its redo branch
    if (history.count == HISTORY_LIMIT)
    {
        for (uint i = 1; i < HISTORY_LIMIT; i++) history.states[i - 1] = history.states[i];
        history.count--; history.cursor--;
    }
    history.states[history.count++] = candidate;
    history.cursor = history.count - 1;
    history.expected_revision = candidate.revision;
    *current = candidate;
}
fn Change? History.replace(&self, Buffer* current, String insert)
{
    validate_history(self, current)!;
    Buffer candidate = *current;
    Change change = candidate.replace(insert)!;
    if (change.text_changed) { record(self, current, candidate); }
    else { *current = candidate; }
    return change;
}
fn Change? History.command(&self, Buffer* current, Command command, bool extend = false)
{
    validate_history(self, current)!;
    Buffer candidate = *current;
    Change change = candidate.command(command, extend)!;
    if (change.text_changed) { record(self, current, candidate); }
    else { *current = candidate; }
    return change;
}
// Geometry-driven navigation changes only selection, but must retain the same
// history/divergence checks as command-based navigation.
fn Change? History.select(&self, Buffer* current, uint anchor, uint caret)
{
    validate_history(self, current)!;
    return current.select(anchor, caret);
}
fn Change? restore(History* history, Buffer* current, bool redo) @private
{
    validate_history(history, current)!;
    if (!history.count || (redo ? history.cursor + 1 == history.count : history.cursor == 0)) return {};
    if (current.revision == ulong::max) return REVISION_EXHAUSTED~;
    uint cursor = redo ? history.cursor + 1 : history.cursor - 1;
    Buffer candidate = history.states[cursor];
    candidate.revision = current.revision + 1;
    Change change = {true, current.selected.anchor != candidate.selected.anchor || current.selected.caret != candidate.selected.caret};
    *current = candidate;
    history.cursor = cursor; history.expected_revision = candidate.revision;
    return change;
}
fn Change? History.undo(&self, Buffer* current) => restore(self, current, false);
fn Change? History.redo(&self, Buffer* current) => restore(self, current, true);
