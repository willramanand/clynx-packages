// Image cache keys and sources (W3B step 3). Adapts pinned GPUI f0d896f2
// crates/gpui/src/elements/img.rs ImageSource/Resource and
// crates/gpui/src/elements/image_cache.rs RetainAllImageCache keying,
// Copyright Zed Industries, Apache-2.0; see third_party/gpui/LICENSE-APACHE.txt.
// Deviation (design D2): pinned keys by a 64-bit FxHash of the Resource alone;
// here every key keeps its exact bytes and lookups compare them after the hash,
// so two sources with equal hashes never alias one image.
module image_cache;
import image, std::core::mem;

enum SourceKind : uint { EMBEDDED, PATH, BYTES, OWNER }

// Borrowed until Cache.load returns; load copies what it keeps (BYTES copied,
// names and paths copied into the key). OWNER is passed through uncached.
struct ImageSource { SourceKind kind; String text; char[] bytes; image::Owner owner; }

fn ImageSource embedded(String name) => { .kind = SourceKind.EMBEDDED, .text = name };
fn ImageSource path(String absolute) => { .kind = SourceKind.PATH, .text = absolute };
fn ImageSource bytes(char[] encoded) => { .kind = SourceKind.BYTES, .bytes = encoded };
fn ImageSource owner(image::Owner value) => { .kind = SourceKind.OWNER, .owner = value };

// Owned exact key: kind + 64-bit hash + a private copy of the name, path or
// encoded bytes. Ordinary assignment aliases; dispose exactly one alias.
struct Key { SourceKind kind; ulong hash; char[] data; }

// Test hook (wic fail_at / image::cancel_at_poll pattern): when non-zero every
// key hashes to this value, forcing collisions so exact compare is observable.
tlocal ulong force_hash;

// FNV-1a 64 over the kind tag then the bytes. Not a security boundary: equal
// hashes only make lookups compare more bytes.
fn ulong key_hash(SourceKind kind, char[] data)
{
    if (force_hash) return force_hash;
    ulong value = 0xcbf29ce484222325;
    value = (value ^ (ulong)kind.ordinal) * 0x100000001b3;
    foreach (byte : data) value = (value ^ (ulong)byte) * 0x100000001b3;
    return value;
}

fn char[] source_data(ImageSource source) @private => source.kind == SourceKind.BYTES ? source.bytes : (char[])source.text;

// Copies the identifying bytes. Callers bound data.len before calling.
fn Key make_key(ImageSource source) @private
{
    char[] data = source_data(source);
    char[] copy = data.len ? mem::new_array(char, data.len) : {};
    foreach (i, byte : data) copy[i] = byte;
    return { source.kind, key_hash(source.kind, data), copy };
}

// Exact compare: kind, hash, length and every byte.
fn bool Key.matches(&self, SourceKind kind, ulong hash, char[] data)
{
    if (self.kind != kind || self.hash != hash || self.data.len != data.len) return false;
    foreach (i, byte : data) if (self.data[i] != byte) return false;
    return true;
}

fn void Key.dispose(&self)
{
    if (self.data.len) mem::free(self.data);
    *self = {};
}
