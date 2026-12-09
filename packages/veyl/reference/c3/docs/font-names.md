# Copied font-family snapshots

`TextSystem.all_font_names(&registry)` returns an explicit FontNames owner. It
copies the installed-family snapshot and current provider families, sorts exact
UTF8 bytes and removes duplicates. Matching regular/bold faces appear as one
family. Case is preserved. Added fonts appear in subsequent snapshots.

```c3
text::FontNames names=system.all_font_names(&registry)!;
defer names.release()!!;
for (uint i=0;i<names.family_count()!;i++)
{
    char[512] bytes;
    uint length=names.copy_family(i,bytes[..])!;
    // Use bytes[:length]; the copy has no required trailing zero.
}
```

Names are immutable copies. Font clear, additions, provider replacement/unset and
service closure do not change an existing snapshot. Snapshots retain no native
font collection, file, provider or text-service owner. Only their FontRegistry
header and explicit name-resource owner must remain live. A new snapshot reads
the current sources; there is no live OS font-database notification service.

The persistent resource packs only actual UTF8 bytes and index spans. Temporary
bounded sorting storage and the native installed snapshot close before the call
returns. Failed enumeration or late object/lease admission closes staged data
without changing the service, provider or font/resolution caches.

Each source and the final unique union support up to 4,096 families. Names support
up to 511 UTF8 bytes; existing font-selector family limits are separate. Invalid
enumerated strings fail TEXT_FAILED, and source/union overflow fails TEXT_FULL.
`copy_family` checks its index and caller capacity before writing. It returns the
byte length without a trailing-zero requirement.

FontNames supports explicit clone/take/release/dispose/downgrade and checked weak
upgrade. Assignment aliases a lease; it does not retain. Its registry lazily owns
a 64-resource/256-lease table. Registry close rejects live snapshots before freeing
tables. Owner-thread, anchor, foreign/stale/closed and lease guards remain enabled
in optimized builds. Registry storage must outlive escaped owners and weak values;
these conventions do not establish memory safety or compiler-enforced moves.

See [T132 evidence](validation-history.md#validation-t132). Broader physical-glyph/row/paint/reporting/
Window services and platform/language/DPI/IME/accessibility/performance qualification
remain.
