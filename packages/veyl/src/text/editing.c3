// Original value-state editing model. Offsets are UTF8 bytes, navigation is by
// scalar; grapheme-aware movement and platform composition are separate layers.
module text::editing;
import text::unicode;
excuse { INVALID_BUFFER, INVALID_SELECTION, INVALID_TEXT, CAPACITY, REVISION_EXHAUSTED }
const LIMIT = 2048;
struct Selection { uint anchor, caret; }
struct Range { uint start, end; }
struct Change { bool text_changed, selection_changed; }
fn bool Change.changed(self) => self.text_changed || self.selection_changed;
struct Buffer
{
    char[LIMIT] storage;
    uint length;
    Selection selected;
    ulong revision;
}
enum Command { LEFT, RIGHT, HOME, END, BACKSPACE, DELETE, SELECT_ALL }
fn bool boundary(String value, uint offset) @private =>
    (sz)offset <= value.len && ((sz)offset == value.len || (value[offset] & 0xc0) != 0x80);
fn bool admitted(String value) @private
{
    return unicode::single_line(value);
}
fn void? validate(Buffer* buffer) @private
{
    if (!buffer || buffer.length > LIMIT) return INVALID_BUFFER~;
    String value = (String)buffer.storage[:buffer.length];
    if (!admitted(value) || !boundary(value, buffer.selected.anchor) || !boundary(value, buffer.selected.caret)) return INVALID_BUFFER~;
}
fn String? Buffer.value(&self) { validate(self)!; return (String)self.storage[:self.length]; }
fn Selection? Buffer.selection(&self) { validate(self)!; return self.selected; }
fn Range? Buffer.range(&self)
{
    validate(self)!;
    return self.selected.anchor < self.selected.caret ?
        (Range){self.selected.anchor, self.selected.caret} : (Range){self.selected.caret, self.selected.anchor};
}
fn Change? Buffer.select(&self, uint anchor, uint caret)
{
    String value = self.value()!;
    if (!boundary(value, anchor) || !boundary(value, caret)) return INVALID_SELECTION~;
    bool changed = self.selected.anchor != anchor || self.selected.caret != caret;
    self.selected = {anchor, caret};
    return {.selection_changed = changed};
}
fn Change? Buffer.replace(&self, String insert)
{
    validate(self)!;
    if (insert.len > LIMIT) return CAPACITY~;
    if (!admitted(insert)) return INVALID_TEXT~;
    Range range = self.range()!;
    uint removed = range.end - range.start;
    if ((uint)insert.len > LIMIT - (self.length - removed)) return CAPACITY~;
    String prior = (String)self.storage[range.start:removed];
    bool text_changed = prior != insert;
    if (text_changed && self.revision == ulong::max) return REVISION_EXHAUSTED~;
    uint caret = range.start + (uint)insert.len;
    Change change = {text_changed, self.selected.anchor != caret || self.selected.caret != caret};
    if (!text_changed) { self.selected = {caret, caret}; return change; }
    // A caller may insert a borrowed slice of this buffer. Copy before shifting.
    char[LIMIT] copied;
    foreach (index, c : insert) copied[index] = c;
    uint next_length = self.length - removed + (uint)insert.len;
    if ((uint)insert.len > removed)
    {
        for (uint i = self.length; i > range.end; i--) self.storage[i - 1 - removed + (uint)insert.len] = self.storage[i - 1];
    }
    else
    {
        for (uint i = range.end; i < self.length; i++) self.storage[i - removed + (uint)insert.len] = self.storage[i];
    }
    foreach (index, c : copied[:insert.len]) self.storage[range.start + (uint)index] = c;
    for (uint i = next_length; i < self.length; i++) self.storage[i] = 0;
    self.length = next_length; self.selected = {caret, caret}; self.revision++;
    return change;
}
fn Buffer? buffer(String value = "")
{
    Buffer result;
    (void)result.replace(value)!;
    return result;
}
fn uint previous(String value, uint offset) @private
{
    if (!offset) return 0;
    offset--;
    while (offset && (value[offset] & 0xc0) == 0x80) offset--;
    return offset;
}
fn uint next(String value, uint offset) @private
{
    if ((sz)offset == value.len) return offset;
    offset++;
    while ((sz)offset < value.len && (value[offset] & 0xc0) == 0x80) offset++;
    return offset;
}
fn Change? Buffer.command(&self, Command command, bool extend = false)
{
    String value = self.value()!;
    Range range = self.range()!;
    uint caret = self.selected.caret;
    switch (command)
    {
        case Command.LEFT: caret = !extend && range.start != range.end ? range.start : previous(value, caret);
        case Command.RIGHT: caret = !extend && range.start != range.end ? range.end : next(value, caret);
        case Command.HOME: caret = 0;
        case Command.END: caret = self.length;
        case Command.SELECT_ALL: return self.select(0, self.length);
        case Command.BACKSPACE:
        case Command.DELETE:
            Buffer candidate = *self;
            if (range.start == range.end)
            {
                if (command == Command.BACKSPACE) { candidate.selected.anchor = previous(value, caret); }
                else { candidate.selected.anchor = next(value, caret); }
            }
            Change change = candidate.replace("")!;
            *self = candidate;
            return change;
        default: return INVALID_SELECTION~;
    }
    return self.select(extend ? self.selected.anchor : caret, caret);
}
