module ui::text_input;
import ui::elements, text::editing, input, platform::clipboard;
alias el = module ui::elements;
alias edit = module text::editing;
excuse { STALE_TEXT }
// Caller-owned session state. Allocate explicitly; no implicit resource cleanup.
struct Controller { edit::History history; el::ElementId target, drag; uint anchor; }
fn edit::Change? Controller.dispatch(&self, el::Tree* tree, el::ElementId target, edit::Buffer* buffer, input::Event event, clipboard::Service clipboard = {})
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
            text::TextHit hit = tree.text_hit(target, event.x, event.y)!;
            uint offset = buffer.snap(hit.offset, hit.trailing)!;
            uint anchor = (event.modifiers & input::SHIFT) ? buffer.selection()!.anchor : offset;
            edit::Change change = buffer.select(anchor, offset)!;
            self.drag = target; self.anchor = anchor; return change;
        case input::Kind.MOVE:
            if (!self.drag.equals(target) || !tree.pointer_down()!) return {};
            text::TextHit hit = tree.text_hit(target, event.x, event.y)!;
            return buffer.select(self.anchor, buffer.snap(hit.offset, hit.trailing)!);
        case input::Kind.RELEASE:
            if (!self.drag.equals(target)) return {};
            text::TextHit hit = tree.text_hit(target, event.x, event.y)!;
            uint offset = buffer.snap(hit.offset, hit.trailing)!;
            edit::Change change = buffer.select(self.anchor, offset)!;
            self.drag = {}; return change;
        case input::Kind.CANCEL:
        case input::Kind.FOCUS_OUT:
        case input::Kind.RESIZE: self.drag = {}; return {};
        case input::Kind.TEXT:
        case input::Kind.KEY_DOWN:
            self.drag = {};
            if (event.kind == input::Kind.KEY_DOWN && (event.modifiers & input::CONTROL) && !(event.modifiers & input::ALT))
            {
                if (event.key == input::Key.C || event.key == input::Key.X || event.key == input::Key.V)
                {
                    return self.history.clipboard(buffer, event.key, clipboard);
                }
            }
            return self.history.dispatch(buffer, event, true);
        default: return {};
    }
}
