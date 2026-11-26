// Selected Zed f0d896f2c18a543335eb155f729d36b624695591 keymap/context.rs:29-113
// (new_with_defaults, primary, secondary, is_empty, clear, extend; Apache-2.0).
// Original bounded C3 adaptation over the copied KeyContext value: secondary
// returns a copied context, extend is staged so CAPACITY leaves self unchanged.
module input::context;
import platform;
fn KeyContext? new_with_defaults(platform::OperatingSystem os)
{
    String name;
    switch (os)
    {
        case platform::OperatingSystem.WINDOWS: name = "windows";
        case platform::OperatingSystem.MACOS: name = "macos";
        case platform::OperatingSystem.LINUX: name = "linux";
        default: return INVALID_CONTEXT~;
    }
    KeyContext result; (void)result.set("os", name)!; return result;
}
fn bool? KeyContext.is_empty(&self)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    return self.count == 0;
}
fn void? KeyContext.clear(&self)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    *self = {};
}
fn int primary_index(KeyContext* context) @private
{
    foreach (index, entry : context.storage[:context.count]) { if (!entry.has_value) return (int)index; }
    return -1;
}
// Primary entry = first identifier without a value (usually the component name).
fn Value? KeyContext.primary(&self)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    int index = primary_index(self);
    if (index < 0) return {};
    return {self.storage[index].key, true};
}
fn KeyContext? KeyContext.secondary(&self)
{
    if (!self.valid()) return INVALID_CONTEXT~;
    int primary = primary_index(self); KeyContext result;
    foreach (index, entry : self.storage[:self.count]) { if ((int)index != primary) result.storage[result.count++] = entry; }
    return result;
}
// Appends entries whose key is absent; existing keys keep their first value.
fn void? KeyContext.extend(&self, KeyContext* other)
{
    if (!other || !self.valid() || !other.valid()) return INVALID_CONTEXT~;
    KeyContext stage = *self;
    foreach (entry : other.storage[:other.count]) (void)insert(&stage, entry.key, entry.value, entry.has_value)!;
    *self = stage;
}
