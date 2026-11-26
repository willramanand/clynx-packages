// Original value-state editing model. Offsets are UTF8 bytes, navigation is by
// extended grapheme; visual bidi movement and platform composition remain separate.
module text::editing;
import text::unicode, text::grapheme;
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
    // Explicit opt-in. A default/zero-initialized Buffer stays single-line.
    bool multiline;
}
enum Command { LEFT, RIGHT, HOME, END, BACKSPACE, DELETE, SELECT_ALL, WORD_LEFT, WORD_RIGHT, DELETE_WORD_LEFT, DELETE_WORD_RIGHT, DOCUMENT_HOME, DOCUMENT_END }
fn bool boundary(String value, uint offset) @private =>
    (sz)offset <= value.len && ((sz)offset == value.len || (value[offset] & 0xc0) != 0x80);
fn bool admitted(String value, bool multiline = false) @private
{
    return multiline ? unicode::multiline(value) : unicode::single_line(value);
}
fn void? validate(Buffer* buffer) @private
{
    if (!buffer || buffer.length > LIMIT) return INVALID_BUFFER~;
    String value = (String)buffer.storage[:buffer.length];
    if (!admitted(value, buffer.multiline) || !boundary(value, buffer.selected.anchor) || !boundary(value, buffer.selected.caret)) return INVALID_BUFFER~;
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    if (!stops.contains(buffer.selected.anchor) || !stops.contains(buffer.selected.caret)) return INVALID_BUFFER~;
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
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    if (!stops.contains(anchor) || !stops.contains(caret)) return INVALID_SELECTION~;
    bool changed = self.selected.anchor != anchor || self.selected.caret != caret;
    self.selected = {anchor, caret};
    return {.selection_changed = changed};
}
fn Change? Buffer.replace(&self, String insert)
{
    validate(self)!;
    if (insert.len > LIMIT) return CAPACITY~;
    if (!admitted(insert, self.multiline)) return INVALID_TEXT~;
    Range range = self.range()!;
    uint removed = range.end - range.start;
    if ((uint)insert.len > LIMIT - (self.length - removed)) return CAPACITY~;
    String prior = (String)self.storage[range.start:removed];
    bool text_changed = prior != insert;
    if (text_changed && self.revision == ulong::max) return REVISION_EXHAUSTED~;
    uint caret = range.start + (uint)insert.len;
    if (!text_changed)
    {
        Change change = {false, self.selected.anchor != caret || self.selected.caret != caret};
        self.selected = {caret, caret}; return change;
    }
    // Stage independent value storage. Borrowed insertion bytes still refer to
    // the original buffer, so candidate shifts cannot overwrite their source.
    Buffer candidate = *self;
    uint next_length = self.length - removed + (uint)insert.len;
    if ((uint)insert.len > removed)
    {
        for (uint i = self.length; i > range.end; i--) candidate.storage[i - 1 - removed + (uint)insert.len] = candidate.storage[i - 1];
    }
    else
    {
        for (uint i = range.end; i < self.length; i++) candidate.storage[i - removed + (uint)insert.len] = candidate.storage[i];
    }
    foreach (index, c : insert) candidate.storage[range.start + (uint)index] = c;
    for (uint i = next_length; i < self.length; i++) candidate.storage[i] = 0;
    grapheme::Boundaries stops = grapheme::boundaries((String)candidate.storage[:next_length])!;
    caret = stops.ceil(caret)!;
    Change change = {true, self.selected.anchor != caret || self.selected.caret != caret};
    candidate.length = next_length; candidate.selected = {caret, caret}; candidate.revision++;
    *self = candidate;
    return change;
}
fn Buffer? buffer(String value = "")
{
    Buffer result;
    (void)result.replace(value)!;
    return result;
}
fn Buffer? multiline_buffer(String value = "")
{
    Buffer result = {.multiline = true};
    (void)result.replace(value)!;
    return result;
}
// Physical LF line, excluding its separator. A caret directly before LF
// belongs to the preceding line; the byte after LF begins the next line.
fn Range? Buffer.line_range(&self, uint offset)
{
    String value = self.value()!;
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    if (!stops.contains(offset)) return INVALID_SELECTION~;
    uint start = offset; uint end = offset;
    while (start && value[start - 1] != '\n') start--;
    while (end < self.length && value[end] != '\n') end++;
    return {start, end};
}
fn uint? previous(String value, uint offset) @private
{
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    uint prior = 0;
    foreach (stop : stops.offsets[:stops.count])
    {
        if (stop >= offset) return prior;
        prior = stop;
    }
    return prior;
}
fn uint? next(String value, uint offset) @private
{
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    foreach (stop : stops.offsets[:stops.count]) if (stop > offset) return stop;
    return (uint)value.len;
}
fn uint? Buffer.snap(&self, uint offset, bool forward)
{
    String value = self.value()!;
    if (!boundary(value, offset)) return INVALID_SELECTION~;
    grapheme::Boundaries stops = grapheme::boundaries(value)!;
    return forward ? stops.ceil(offset) : stops.floor(offset);
}
fn Change? Buffer.command(&self, Command command, bool extend = false)
{
    String value = self.value()!;
    Range range = self.range()!;
    uint caret = self.selected.caret;
    switch (command)
    {
        case Command.LEFT: caret = !extend && range.start != range.end ? range.start : previous(value, caret)!;
        case Command.RIGHT: caret = !extend && range.start != range.end ? range.end : next(value, caret)!;
        case Command.WORD_LEFT: caret = !extend && range.start != range.end ? range.start : word_previous(value, caret)!;
        case Command.WORD_RIGHT: caret = !extend && range.start != range.end ? range.end : word_next(value, caret)!;
        case Command.HOME: caret = self.multiline ? self.line_range(caret)!.start : 0;
        case Command.END: caret = self.multiline ? self.line_range(caret)!.end : self.length;
        case Command.DOCUMENT_HOME: caret = 0;
        case Command.DOCUMENT_END: caret = self.length;
        case Command.SELECT_ALL: return self.select(0, self.length);
        case Command.BACKSPACE:
        case Command.DELETE:
        case Command.DELETE_WORD_LEFT:
        case Command.DELETE_WORD_RIGHT:
            Buffer candidate = *self;
            if (range.start == range.end)
            {
                switch (command)
                {
                    case Command.BACKSPACE: candidate.selected.anchor = previous(value, caret)!;
                    case Command.DELETE: candidate.selected.anchor = next(value, caret)!;
                    case Command.DELETE_WORD_LEFT: candidate.selected.anchor = word_previous(value, caret)!;
                    case Command.DELETE_WORD_RIGHT: candidate.selected.anchor = word_next(value, caret)!;
                    default: return INVALID_SELECTION~;
                }
            }
            Change change = candidate.replace("")!;
            *self = candidate;
            return change;
        default: return INVALID_SELECTION~;
    }
    return self.select(extend ? self.selected.anchor : caret, caret);
}
