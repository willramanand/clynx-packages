module text::editing;
import input, platform::clipboard;
fn Change? History.clipboard(&self, Buffer* current, input::Key key, clipboard::Service service)
{
    validate_history(self, current)!;
    switch (key)
    {
        case input::Key.C:
        case input::Key.X:
            Range range = current.range()!;
            if (range.start == range.end) return {};
            String value = current.value()!;
            Buffer candidate = *current;
            Change change;
            if (key == input::Key.X) change = candidate.replace("")!;
            service.write(value[range.start:range.end - range.start])!;
            if (key == input::Key.X) record(self, current, candidate);
            return change;
        case input::Key.V:
            char[LIMIT] bytes;
            sz length = service.read(bytes[..])!;
            if (length < 0 || length > bytes.len) return clipboard::CAPACITY~;
            return self.replace(current, (String)bytes[:length]);
        default: return input::INVALID_EVENT~;
    }
}
