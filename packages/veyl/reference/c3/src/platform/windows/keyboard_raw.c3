module platform::windows::keyboard @private;
import input, input::keyboard;
alias kb = module input::keyboard;
struct Label { uint length; char[64] storage; }
struct Entry { uint key, flags; Label plain, shifted; }
struct Snapshot { Label id; uint count; Entry[64] entries; }
extern fn int capture(Snapshot* output) @cname("platform_keyboard_snapshot");
extern fn uint fact(uint index) @cname("platform_keyboard_fact");
const uint[] FACTS = {
    (uint)Label::size, (uint)Entry::size, (uint)Snapshot::size,
    (uint)$reflect(Label.storage).offset, (uint)$reflect(Entry.flags).offset, (uint)$reflect(Entry.plain).offset,
    (uint)$reflect(Entry.shifted).offset, (uint)$reflect(Snapshot.count).offset, (uint)$reflect(Snapshot.entries).offset,
    kb::LIMIT, 64
};
fn void? normalize(Snapshot* source, kb::Snapshot* output)
{
    if (!source || !output || source.count > kb::LIMIT || source.id.length != 8) return kb::INVALID_LAYOUT~;
    foreach (byte : source.id.storage[:8])
    {
        if (!((byte >= '0' && byte <= '9') || (byte >= 'a' && byte <= 'f') || (byte >= 'A' && byte <= 'F'))) return kb::INVALID_LAYOUT~;
    }
    kb::Entry[kb::LIMIT] entries;
    for (uint i = 0; i < source.count; i++)
    {
        Entry* raw = &source.entries[i];
        if (raw.key > (uint)input::LAST_KEY || raw.flags > 3 || raw.plain.length > 64 || raw.shifted.length > 64) return kb::INVALID_LAYOUT~;
        kb::Entry* entry = &entries[i]; entry.key = (input::Key)raw.key;
        entry.plain_dead = (bool)(raw.flags & 1); entry.shifted_dead = (bool)(raw.flags & 2);
        if (raw.plain.length) entry.plain = kb::label((String)raw.plain.storage[:raw.plain.length])!;
        if (raw.shifted.length) entry.shifted = kb::label((String)raw.shifted.storage[:raw.shifted.length])!;
    }
    kb::snapshot((String)source.id.storage[:8], entries[:source.count], output)!;
}
