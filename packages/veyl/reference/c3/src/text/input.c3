module text::editing;
import input, text::unicode;
// A recognized edit may be a no-op (for example Backspace at the start).
// Report actual branch recognition separately from presentation changes.
struct DispatchOutcome { Change change; bool handled; }
// Application supplies current focus eligibility; this model owns no UI handles.
fn DispatchOutcome? History.dispatch_outcome(&self, Buffer* current, input::Event event, bool active)
{
    if (!event.valid()) return input::INVALID_EVENT~;
    if (!active) return {};
    if (event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER) return {};
    if (event.kind == input::Kind.TEXT)
    {
        if (!current) return INVALID_BUFFER~;
        char[4] bytes;
        String value = input::encode(event.scalar, bytes[..])!;
        if (!(current.multiline ? unicode::multiline(value) : unicode::single_line(value))) return {};
        return {self.replace(current, value)!,true};
    }
    // A failed shortcut already consumed its native message. Replay owns the
    // complete text for that key and must not request another native translation.
    if (event.kind == input::Kind.KEY_DOWN && event.key_text.mode == input::KeyTextMode.REPLAY && event.key_text.length)
    {
        return {self.replace(current, event.key_text.value()!)!,true};
    }
    if (event.kind != input::Kind.KEY_DOWN || (event.modifiers & (input::ALT | input::SUPER | input::FUNCTION))) return {};
    bool shift = (bool)(event.modifiers & input::SHIFT);
    if (event.modifiers & input::CONTROL)
    {
        switch (event.key)
        {
            case input::Key.A: return {self.command(current, Command.SELECT_ALL)!,true};
            case input::Key.Z: return {shift ? self.redo(current)! : self.undo(current)!,true};
            case input::Key.Y: return {self.redo(current)!,true};
            case input::Key.HOME: return {self.command(current, Command.DOCUMENT_HOME, shift)!,true};
            case input::Key.END: return {self.command(current, Command.DOCUMENT_END, shift)!,true};
            case input::Key.LEFT: return {self.command(current, Command.WORD_LEFT, shift)!,true};
            case input::Key.RIGHT: return {self.command(current, Command.WORD_RIGHT, shift)!,true};
            case input::Key.BACKSPACE: return {self.command(current, Command.DELETE_WORD_LEFT)!,true};
            case input::Key.DELETE: return {self.command(current, Command.DELETE_WORD_RIGHT)!,true};
            default: return {};
        }
    }
    switch (event.key)
    {
        case input::Key.ENTER:
            if (!current) return INVALID_BUFFER~;
            if (!current.multiline) return {};
            return {self.replace(current, "\n")!,true};
        case input::Key.LEFT: return {self.command(current, Command.LEFT, shift)!,true};
        case input::Key.RIGHT: return {self.command(current, Command.RIGHT, shift)!,true};
        case input::Key.HOME: return {self.command(current, Command.HOME, shift)!,true};
        case input::Key.END: return {self.command(current, Command.END, shift)!,true};
        case input::Key.BACKSPACE: return {self.command(current, Command.BACKSPACE)!,true};
        case input::Key.DELETE: return {self.command(current, Command.DELETE)!,true};
        default: return {};
    }
}

// Legacy API preserves its original change-only result.
fn Change? History.dispatch(&self,Buffer* current,input::Event event,bool active)
{return self.dispatch_outcome(current,event,active)!.change;}
