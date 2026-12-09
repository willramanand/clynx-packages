module ui::text_input;
import ui::elements @public, text::editing, text::composition, input, platform::clipboard,input::listeners;
alias el = module ui::elements;
alias edit = module text::editing;
excuse { STALE_TEXT }
// Caller-owned session state. Allocate explicitly; no implicit resource cleanup.
struct Controller
{
    edit::History history;
    composition::Session composition;
    el::ElementId target, drag;
    uint anchor;
    bool composing;
}
// Returns whether presentation may have changed. Caller invalidates/rebuilds
// when cancelling outside dispatch; this is value state, without OS effects.
fn bool Controller.cancel_composition(&self)
{
    bool changed = self.composing || self.composition.active;
    self.composition.cancel(); self.composing = false; return changed;
}
fn void Controller.cancel_pointer(&self) { self.drag = {}; }
fn edit::DispatchOutcome? Controller.dispatch_outcome(&self, el::Tree* tree, el::ElementId target, edit::Buffer* buffer, input::Event event, clipboard::Service clipboard = {},listeners::DefaultToken default_token={})
{
    if (!event.valid()) return input::INVALID_EVENT~;
    if (!tree.focused()!.equals(target) || !tree.edit_action()!)
    {
        self.drag = {};
        if (self.cancel_composition()) tree.app.invalidate()!;
        return {};
    }
    if(!el::consume_listener_default(tree,default_token,event.kind)!)return {};
    if (!self.target.equals(target))
    {
        self.history.clear(); self.drag = {}; self.target = target;
        if (self.cancel_composition()) tree.app.invalidate()!;
    }
    composition::Preview preview;
    String expected = buffer.value()!;
    bool provisional = self.composition.active;
    if (provisional) { preview = self.composition.preview(buffer)!; expected = preview.value()!; }
    if (tree.text_value(target)! != expected) return STALE_TEXT~;
    switch (event.kind)
    {
        case input::Kind.COMPOSITION_START:
            (void)self.cancel_composition(); self.drag = {};
            self.composition.begin(buffer)!; self.composing = true; return {.handled=true};
        case input::Kind.COMPOSITION_UPDATE:
            if (!self.composing) return {};
            composition::Session updated = self.composition;
            if (!updated.active) updated.begin(buffer)!;
            updated.update(buffer, event.composition.value()!, event.composition.anchor, event.composition.caret)!;
            self.composition = updated;
            return {.handled=true};
        case input::Kind.COMPOSITION_COMMIT:
            if (!self.composing) return {};
            composition::Session finalized = self.composition;
            if (!finalized.active) finalized.begin(buffer)!;
            edit::Change change = finalized.commit(buffer, &self.history, event.composition.value()!)!;
            self.composition = finalized; return {change,true};
        case input::Kind.COMPOSITION_END:
            (void)self.cancel_composition(); return {.handled=true};
        case input::Kind.PRESS:
            if (!event.primary()) return {};
            text::TextHit hit = tree.text_hit(target, event.x, event.y)!;
            uint position = hit.offset;
            if (provisional)
            {
                edit::Range range = buffer.range()!;
                if (position > preview.marked.start)
                {
                    position = position >= preview.marked.end ? range.end + position - preview.marked.end :
                        hit.trailing ? range.end : range.start;
                }
            }
            if (self.cancel_composition()) tree.app.invalidate()!;
            uint offset = buffer.snap(position, hit.trailing)!;
            uint anchor = (event.modifiers & input::SHIFT) ? buffer.selection()!.anchor : offset;
            edit::Change change = buffer.select(anchor, offset)!;
            self.drag = target; self.anchor = anchor; return {change,true};
        case input::Kind.MOVE:
            if (!self.drag.equals(target) || !tree.pointer_down()!) return {};
            text::TextHit hit = tree.text_hit(target, event.x, event.y)!;
            return {buffer.select(self.anchor, buffer.snap(hit.offset, hit.trailing)!)!,true};
        case input::Kind.RELEASE:
            if (!event.primary()) return {};
            if (!self.drag.equals(target)) return {};
            text::TextHit hit = tree.text_hit(target, event.x, event.y)!;
            uint offset = buffer.snap(hit.offset, hit.trailing)!;
            edit::Change change = buffer.select(self.anchor, offset)!;
            self.drag = {}; return {change,true};
        case input::Kind.CANCEL:
        case input::Kind.FOCUS_OUT:
        case input::Kind.RESIZE:
        case input::Kind.KEYBOARD_LAYOUT:
            self.drag = {};
            if (self.cancel_composition()) tree.app.invalidate()!;
            return {};
        case input::Kind.TEXT:
        case input::Kind.KEY_DOWN:
            self.drag = {};
            if (event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER) return {};
            if (event.kind == input::Kind.KEY_DOWN && (event.modifiers & input::FUNCTION) &&
                !(event.key_text.mode == input::KeyTextMode.REPLAY && event.key_text.length)) return {};
            bool composition_consumed=false;
            if (self.composing)
            {
                if (event.kind != input::Kind.KEY_DOWN || (event.key != input::Key.ESCAPE && event.key != input::Key.TAB)) return {};
                composition_consumed=event.key==input::Key.ESCAPE;
                if (self.cancel_composition()) tree.app.invalidate()!;
            }
            if (event.kind == input::Kind.KEY_DOWN && (event.modifiers & input::CONTROL) && !(event.modifiers & (input::ALT | input::SUPER | input::FUNCTION)) &&
                !(event.key_text.mode == input::KeyTextMode.REPLAY && event.key_text.length))
            {
                if (event.key == input::Key.C || event.key == input::Key.X || event.key == input::Key.V)
                {
                    return {self.history.clipboard(buffer, event.key, clipboard)!,true};
                }
            }
            if (event.kind == input::Kind.KEY_DOWN && (event.key == input::Key.LEFT || event.key == input::Key.RIGHT) &&
                !(event.modifiers & (input::CONTROL | input::ALT | input::SUPER | input::FUNCTION)) &&
                !(event.key_text.mode == input::KeyTextMode.REPLAY && event.key_text.length))
            {
                edit::Selection selected = tree.text_move(target, buffer.selection()!, event.key == input::Key.RIGHT,
                    (bool)(event.modifiers & input::SHIFT))!;
                return {self.history.select(buffer, selected.anchor, selected.caret)!, true};
            }
            edit::DispatchOutcome outcome=self.history.dispatch_outcome(buffer,event,true)!;
            outcome.handled|=composition_consumed;return outcome;
        default: return {};
    }
}

// Existing clients keep change-only behavior; the key consumer uses the outcome.
fn edit::Change? Controller.dispatch(&self,el::Tree* tree,el::ElementId target,edit::Buffer* buffer,input::Event event,clipboard::Service clipboard={},listeners::DefaultToken default_token={})
{return self.dispatch_outcome(tree,target,buffer,event,clipboard,default_token)!.change;}
