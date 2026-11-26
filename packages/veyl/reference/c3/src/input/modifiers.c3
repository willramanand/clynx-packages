// Original C3 adaptation of selected GPUI standalone modifier recognition.
// Pinned window.rs dispatch_key_event / key_dispatch.rs references: port-map.md.
module input;
import platform;
struct ModifierState
{
    Modifiers modifiers;
    bool caps_lock, used;
    Key recognized;
}
fn Key modifier_key(Modifiers modifiers)
{
    switch (modifiers)
    {
        case SHIFT: return Key.MODIFIER_SHIFT;
        case CONTROL: return Key.MODIFIER_CONTROL;
        case ALT: return Key.MODIFIER_ALT;
        case SUPER: return Key.MODIFIER_SUPER;
        case FUNCTION: return Key.MODIFIER_FUNCTION;
        default: return Key.NONE;
    }
}
fn bool ModifierState.valid(self) => valid_modifiers(self.modifiers) &&
    (self.recognized == Key.NONE || (self.recognized >= Key.MODIFIER_SHIFT && self.recognized <= Key.MODIFIER_FUNCTION));
fn void ModifierState.cancel(&self) { self.used = true; self.recognized = Key.NONE; }
// Values only. Baseline sync reconciles modifiers held before focus return.
fn Key? ModifierState.update(&self, Event event)
{
    if (!self.valid() || !event.valid()) return INVALID_EVENT~;
    ModifierState stage = *self; stage.recognized = Key.NONE;
    if (event.key_text.mode == KeyTextMode.REPLAY) { *self = stage; return Key.NONE; }
    switch (event.kind)
    {
        case Kind.MODIFIERS_SYNC:
            stage.modifiers = event.modifiers; stage.caps_lock = event.caps_lock; stage.used = true;
        case Kind.MODIFIERS_CHANGED:
            if (!event.modifiers && modifier_key(stage.modifiers) != Key.NONE && !stage.used && stage.caps_lock == event.caps_lock)
            {
                stage.recognized = modifier_key(stage.modifiers);
            }
            if (!stage.modifiers && modifier_key(event.modifiers) != Key.NONE) { stage.used = false; }
            else if (event.modifiers && modifier_key(event.modifiers) == Key.NONE) { stage.used = true; }
            if (stage.modifiers && event.modifiers && stage.modifiers != event.modifiers) stage.used = true;
            if (stage.caps_lock != event.caps_lock) stage.used = true;
            stage.modifiers = event.modifiers; stage.caps_lock = event.caps_lock;
        case Kind.KEY_DOWN: case Kind.TEXT: case Kind.PRESS: case Kind.WHEEL: case Kind.WHEEL_HORIZONTAL:
            stage.used = true;
        case Kind.CANCEL: case Kind.KEYBOARD_LAYOUT: case Kind.RESIZE:
        case Kind.FOCUS_IN: case Kind.FOCUS_OUT:
        case Kind.COMPOSITION_START: case Kind.COMPOSITION_UPDATE: case Kind.COMPOSITION_COMMIT:
            stage.cancel();
        default:
    }
    *self = stage; return stage.recognized;
}
// Selected Zed f0d896f2c18a543335eb155f729d36b624695591 platform/keystroke.rs:517-642
// Modifiers helpers (Apache-2.0). Original C3 adaptation over the bit-flag value:
// the pinned `&App` argument becomes the explicit operating system, so callers
// pass App platform facts instead of a hidden global (Windows: secondary = CONTROL).
fn bool Modifiers.modified(self) => (bool)(self & ALL_MODIFIERS);
fn uint Modifiers.number_of_modifiers(self)
{
    uint count = 0;
    foreach (bit : (Modifiers[]){ SHIFT, CONTROL, ALT, SUPER, FUNCTION }) { if (self & bit) count++; }
    return count;
}
fn Modifiers secondary_key(platform::OperatingSystem os) => os == platform::OperatingSystem.MACOS ? SUPER : CONTROL;
fn bool Modifiers.secondary(self, platform::OperatingSystem os) => (bool)(self & secondary_key(os));
fn bool Modifiers.is_subset_of(self, Modifiers other) => (other & self) == self;
