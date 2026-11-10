module ui::text_input;
import ui::elements, text::editing, input;
alias el = module ui::elements;
alias edit = module text::editing;
excuse { STALE_TEXT }
// Caller-owned session state. Allocate explicitly; no implicit resource cleanup.
struct Controller { edit::History history; el::ElementId target, drag; uint anchor; }
fn edit::Change? Controller.dispatch(&self, el::Tree* tree, el::ElementId target, edit::Buffer* buffer, input::Event event)
{
    if (!event.valid()) return input::INVALID_EVENT~;
    if (!tree.focused()!.equals(target) || !tree.edit_action()!) { self.drag = {}; return {}; }
    if (tree.text_value(target)! != buffer.value()!) return STALE_TEXT~;
    if (!self.target.equals(target))
    {
        self.history.clear(); self.drag = {}; self.target = target;
    }
    switch (event.kind)
    {
        case input::Kind.PRESS:
            uint offset = tree.text_hit(target, event.x, event.y)!.offset;
            uint anchor = (event.modifiers & input::SHIFT) ? buffer.selection()!.anchor : offset;
            edit::Change change = buffer.select(anchor, offset)!;
            self.drag = target; self.anchor = anchor; return change;
        case input::Kind.MOVE:
            if (!self.drag.equals(target) || !tree.pointer_down()!) return {};
            return buffer.select(self.anchor, tree.text_hit(target, event.x, event.y)!.offset);
        case input::Kind.RELEASE:
            if (!self.drag.equals(target)) return {};
            uint offset = tree.text_hit(target, event.x, event.y)!.offset;
            edit::Change change = buffer.select(self.anchor, offset)!;
            self.drag = {}; return change;
        case input::Kind.CANCEL:
        case input::Kind.FOCUS_OUT:
        case input::Kind.RESIZE: self.drag = {}; return {};
        case input::Kind.TEXT:
        case input::Kind.KEY_DOWN:
            self.drag = {};
            return self.history.dispatch(buffer, event, true);
        default: return {};
    }
}
