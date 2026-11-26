module input::bindings;
import input::keystroke, platform;
fn Sequence? parse_keys(String source, platform::OperatingSystem os)
{
    keystroke::Sequence logical = keystroke::parse_sequence_with_os(source, os)!;
    Sequence result = {.count = logical.count};
    for (uint i = 0; i < logical.count; i++) result.storage[i] = logical.storage[i].to_named()!;
    return result;
}
fn uint? NamedKeymap.add_binding_text(&self, String source, BindingSpec spec, platform::OperatingSystem os)
{
    Sequence keys = parse_keys(source, os)!;
    return self.add_binding(keys.storage[:keys.count], spec);
}
