module text::editing;
import input, text::unicode;
// Application supplies current focus eligibility; this model owns no UI handles.
fn Change? History.dispatch(&self, Buffer* current, input::Event event, bool active)
{
    if (!event.valid()) return input::INVALID_EVENT~;
    if (!active) return {};
    if (event.key_text.mode == input::KeyTextMode.PREFER_CHARACTER) return {};
    if (event.kind == input::Kind.TEXT)
    {
        char[4] bytes;
        String value = input::encode(event.scalar, bytes[..])!;
        if (!unicode::single_line(value)) return {};
        return self.replace(current, value);
    }
    // A failed shortcut already consumed its native message. Replay owns the
    // complete text for that key and must not request another native translation.
    if (event.kind == input::Kind.KEY_DOWN && event.key_text.mode == input::KeyTextMode.REPLAY && event.key_text.length)
    {
        return self.replace(current, event.key_text.value()!);
    }
    if (event.kind != input::Kind.KEY_DOWN || (event.modifiers & (input::ALT | input::SUPER | input::FUNCTION))) return {};
    bool shift = (bool)(event.modifiers & input::SHIFT);
    if (event.modifiers & input::CONTROL)
    {
        switch (event.key)
        {
            case input::Key.A: return self.command(current, Command.SELECT_ALL);
            case input::Key.Z: return shift ? self.redo(current) : self.undo(current);
            case input::Key.Y: return self.redo(current);
            default: return {};
        }
    }
    switch (event.key)
    {
        case input::Key.LEFT: return self.command(current, Command.LEFT, shift);
        case input::Key.RIGHT: return self.command(current, Command.RIGHT, shift);
        case input::Key.HOME: return self.command(current, Command.HOME, shift);
        case input::Key.END: return self.command(current, Command.END, shift);
        case input::Key.BACKSPACE: return self.command(current, Command.BACKSPACE);
        case input::Key.DELETE: return self.command(current, Command.DELETE);
        default: return {};
    }
}
