# Rich clipboard items

`platform::clipboard::items` is separate from the existing strict plain-text
`platform::clipboard::Service` and editor copy/cut/paste controller.

Initialize an address-stable `Registry`, construct an immutable `Item` using
`item(registry, EntryDescription[])`, then explicitly release it before closing
the registry. Descriptions borrow their input only during construction; the
item owns copied payload bytes. `clone` creates an independent checked lease,
`take` clears its source, and ordinary assignment aliases a lease. No implicit
destructor, retain, compiler-enforced move or thread-safe sharing is provided.

Text entries retain UTF8 and optional metadata, including present empty
metadata. Images retain their declared format and encoded bytes; they are not
silently decoded renderer bitmaps. Files reuse copied `input::FilePaths`.
`Item.text` concatenates text entries without separators, falling back to path
displays only when the concatenation is empty. `Item.metadata` applies only to
an item containing exactly one text entry. All public reads copy into caller
storage after capacity admission. `decode_image` explicitly uses the existing
bounded PNG/JPEG renderer pipeline; `png` encodes an existing `image::Owner`.

Limits: eight entries; 64KiB each text/metadata; 4MiB each encoded image; 8MiB
aggregate payload; existing 32 paths, 64KiB path bytes and 4096 bytes per path.
Payload and registry storage live on the heap. Construction, copies and rich
reads reject malformed/capacity admission without publishing a partial item.
This stricter file admission differs from upstream's per-file skip behavior.

`platform::clipboard::items::system()` supplies the selected backend. Reads require an empty
output handle and preserve native format order, returning at most one text,
one image and one file entry. Windows rich text uses source UTF16 lossiness;
the existing plain service remains strict. Metadata uses the exact GPUI private
formats and SeaHash4.1.0 Rust string framing. Writing text replaces embedded NUL
with spaces before hashing; metadata itself retains source terminated-UTF16
behavior. Later entries overwrite the same native formats in source order;
an earlier matching metadata hash can remain after a later metadata-free text.

Windows writes stage conversion and allocations before `EmptyClipboard`.
`WriteResult` reports successful open/empty/close calls, successful
`SetClipboardData` calls (including replacement of the same format), the first
native failure, skipped entries and omitted compatibility copies. A late
failure can leave an empty clipboard or a published prefix. There is no OS
rollback guarantee. Unsupported entries still participate in the source's
initial empty operation; inspect the result rather than inferring delivery.
Writes require a current-thread active window before opening, a stronger C3
embedding precondition. Reads close their native scope before publishing the
new caller owner; a close attempt can fail as in the source guard.

PNG/GIF/JFIF/SVG encoded formats pass through unchanged. CF_DIB reads retain
the source BMP-prefix arithmetic with checked lengths/offsets. JPEG PNG
compatibility reuses the existing decoder (512px bounds/profile restrictions).
GIF/BMP/WebP/TIFF/ICO/PNM compatibility conversion is currently omitted and
reported explicitly; no broad codec support is claimed. File entries are
readable but deliberately skipped on write, matching the pinned adapter.
There is no Windows primary-selection or find-pasteboard API here.

Tests use fake clipboard tables only. SDK checks operate on app-owned pixels,
COM objects and synthetic HDROP memory; they never open the user clipboard,
create a window, change settings or inspect the filesystem. Actual clipboard
interoperability, delayed producers and broad platform/performance review
remain unqualified.
