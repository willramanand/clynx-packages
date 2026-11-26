// Selected pending_input inspection behavior, GPUI window.rs at Zed
// f0d896f2c18a543335eb155f729d36b624695591 (Apache-2.0).
// Copied bounded C3 output; layout-sensitive names require captured evidence.
module input::bindings;
import input, input::keystroke, input::keyboard;

struct PendingInputSnapshot
{
    input::keystroke::Keystroke[SEQUENCE_LIMIT] keystrokes;
    uint count, duration_ms, remaining_ms;
    bool has_timeout, paused;
}
fn bool PendingInputSnapshot.valid(&self)
{
    if (self.count > SEQUENCE_LIMIT) return false;
    if (!self.count) return !self.duration_ms && !self.remaining_ms && !self.has_timeout && !self.paused;
    if (!self.duration_ms || self.duration_ms > 60000 || (self.paused && !self.has_timeout) ||
        (self.has_timeout ? self.remaining_ms > self.duration_ms : self.remaining_ms != uint::max)) return false;
    foreach (&stroke : self.keystrokes[:self.count]) { if (!stroke.valid()) return false; }
    return true;
}
// Use the actual received stroke, never a matched binding's display label.
fn input::keystroke::Keystroke? received_keystroke(Keymap* map, input::Event event) @private
{
    input::keystroke::Keystroke result = input::keystroke::from_named({event.key, event.modifiers})!;
    if (input::keyboard::candidate(event.key))
    {
        if (!map.has_keyboard || !map.keyboard.valid()) return input::keyboard::UNAVAILABLE~;
        bool found;
        foreach (&entry : map.keyboard.storage[:map.keyboard.count])
        {
            if (entry.key != event.key) continue;
            result.key = (event.modifiers & input::SHIFT) ? entry.shifted : entry.plain;
            result.modifiers &= ~input::SHIFT;
            found = result.key.length != 0; break;
        }
        if (!found) return input::keyboard::UNAVAILABLE~;
    }
    if (event.key_text.length)
    {
        result.input.present = true; result.input.length = event.key_text.length;
        result.input.storage = event.key_text.storage;
    }
    if (!result.valid()) return input::keystroke::INVALID_KEYSTROKE~;
    return result;
}
// Query does not expire or advance the resolver. Stage before publishing so a
// bad clock, unavailable layout or invalid resolver leaves caller output intact.
fn void? Resolver.pending_input(&self, ulong now, PendingInputSnapshot* output)
{
    if (!output) return INVALID_RESOLVER~;
    PendingStatus status = self.status(now)!;
    PendingInputSnapshot* value = mem::new(PendingInputSnapshot); defer mem::free(value);
    if (status.count)
    {
        value.count = status.count; value.duration_ms = status.duration_ms;
        value.remaining_ms = status.remaining_ms; value.has_timeout = status.has_timeout; value.paused = status.paused;
        for (uint i = 0; i < status.count; i++)
        {
            input::Event event = evidence_event(&self.evidence, self.buffered, i);
            value.keystrokes[i] = received_keystroke(&self.captured, event)!;
        }
    }
    if (!value.valid()) return INVALID_RESOLVER~;
    *output = *value;
}
