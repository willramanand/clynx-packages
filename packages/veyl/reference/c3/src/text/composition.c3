// Original portable composition value model. A platform adapter must translate
// its native cursor units to checked UTF8 scalar offsets before calling update.
module text::composition;
import text::editing, text::unicode;
alias edit = module text::editing;
excuse { INACTIVE, ALREADY_ACTIVE, INVALID_SESSION, DIVERGED, INVALID_PREEDIT }
struct Session
{
    edit::Buffer base;
    char[edit::LIMIT] storage;
    uint length;
    edit::Selection selected;
    bool active;
}
// Preview is presentation data, not an editing Buffer. Provisional caret offsets
// may be inside a grapheme, as requested by the input method, but never a scalar.
struct Preview
{
    char[edit::LIMIT] storage;
    uint length;
    edit::Range marked;
    edit::Selection selected;
    bool multiline;
}
fn bool boundary(String value, uint offset) @private =>
    (sz)offset <= value.len && ((sz)offset == value.len || (value[offset] & 0xc0) != 0x80);
fn void? independent(Session* session, edit::Buffer* current) @private
{
    if (!session || !current) return INVALID_SESSION~;
    uptr start = (uptr)session;
    uptr value = (uptr)current;
    if (value >= start && value - start < Session::size) return INVALID_SESSION~;
}
fn void? validate(Session* session) @private
{
    if (!session) return INVALID_SESSION~;
    if (!session.active) return INACTIVE~;
    if (session.length > edit::LIMIT) return INVALID_SESSION~;
    String preedit = (String)session.storage[:session.length];
    if (!unicode::single_line(preedit) || !boundary(preedit, session.selected.anchor) || !boundary(preedit, session.selected.caret)) return INVALID_SESSION~;
    (void)session.base.value()!;
    edit::Range range = session.base.range()!;
    if (session.length > edit::LIMIT - (session.base.length - (range.end - range.start))) return INVALID_SESSION~;
}
fn void? matches(Session* session, edit::Buffer* current) @private
{
    independent(session, current)!;
    validate(session)!;
    String value = current.value()!;
    edit::Selection selection = current.selection()!;
    edit::Selection captured = session.base.selection()!;
    if (current.revision != session.base.revision || current.multiline != session.base.multiline || value != session.base.value()! ||
        selection.anchor != captured.anchor || selection.caret != captured.caret) return DIVERGED~;
}
fn void Session.cancel(&self) { *self = {}; }
fn void? Session.begin(&self, edit::Buffer* current)
{
    independent(self, current)!;
    if (self.active) return ALREADY_ACTIVE~;
    (void)current.value()!;
    Session candidate;
    candidate.base = *current; candidate.active = true;
    *self = candidate;
}
fn String? Session.preedit(&self)
{
    validate(self)!;
    return (String)self.storage[:self.length];
}
fn void? Session.update(&self, edit::Buffer* current, String preedit, uint anchor, uint caret)
{
    matches(self, current)!;
    if (preedit.len > edit::LIMIT) return edit::CAPACITY~;
    if (!unicode::single_line(preedit) || !boundary(preedit, anchor) || !boundary(preedit, caret)) return INVALID_PREEDIT~;
    edit::Range range = self.base.range()!;
    if ((uint)preedit.len > edit::LIMIT - (self.base.length - (range.end - range.start))) return edit::CAPACITY~;
    // Borrowed bytes can alias self.storage or self.base. Publish only after the
    // independent candidate is complete, so copying never overwrites its source.
    Session candidate = *self;
    foreach (index, byte : preedit) candidate.storage[index] = byte;
    for (sz i = preedit.len; i < self.length; i++) candidate.storage[i] = 0;
    candidate.length = (uint)preedit.len; candidate.selected = {anchor, caret};
    *self = candidate;
}
fn Preview? Session.preview(&self, edit::Buffer* current)
{
    matches(self, current)!;
    edit::Range range = self.base.range()!;
    Preview result = {.multiline = self.base.multiline};
    uint cursor = 0;
    for (uint i = 0; i < range.start; i++) result.storage[cursor++] = self.base.storage[i];
    result.marked.start = cursor;
    for (uint i = 0; i < self.length; i++) result.storage[cursor++] = self.storage[i];
    result.marked.end = cursor;
    for (uint i = range.end; i < self.base.length; i++) result.storage[cursor++] = self.base.storage[i];
    result.length = cursor;
    result.selected = {range.start + self.selected.anchor, range.start + self.selected.caret};
    return result;
}
fn String? Preview.value(&self)
{
    if (self.length > edit::LIMIT || self.marked.start > self.marked.end || self.marked.end > self.length) return INVALID_PREEDIT~;
    String value = (String)self.storage[:self.length];
    if (!(self.multiline ? unicode::multiline(value) : unicode::single_line(value)) || !boundary(value, self.marked.start) || !boundary(value, self.marked.end) ||
        !boundary(value, self.selected.anchor) || !boundary(value, self.selected.caret) ||
        self.selected.anchor < self.marked.start || self.selected.anchor > self.marked.end ||
        self.selected.caret < self.marked.start || self.selected.caret > self.marked.end) return INVALID_PREEDIT~;
    return value;
}
fn edit::Change? Session.commit(&self, edit::Buffer* current, edit::History* history, String final_text)
{
    matches(self, current)!;
    // History.replace validates and stages its candidate before publishing. A
    // failure keeps this session available for explicit cancellation or retry.
    edit::Change change = history.replace(current, final_text)!;
    self.cancel();
    return change;
}
