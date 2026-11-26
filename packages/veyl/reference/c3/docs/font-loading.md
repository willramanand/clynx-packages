# Adding fonts to a text service

`TextSystem.add_fonts(&registry, FontBytes[])` adds copied byte fonts to that
service's configured collection. `FontBytes` is a borrowed value containing one
`char[] bytes` slice; the input storage is needed only for the call. The backend
copies the bytes before returning. For already loaded files, use
`add_font_files(&registry, FontFile[])`; inputs are borrowed and independently
cloned into the replacement collection.

```c3
text::FontBytes[2] inputs={{regular_bytes},{bold_bytes}};
system.add_fonts(&registry,inputs[..])!;
text::FontId title=system.resolve_font(text::font("Project Family",700)!)!;
```

Both methods append to the existing immutable provider. Existing native sources
precede additions, preserving families and style matching. A configured installed
snapshot can also be extended. The new collection clones the flattened constituent
file pins and aggregates the original native set with new files. It does not keep
a recursive chain of old collection owners. Old collections remain live only
while independently owned lines, policies, selectors' explicit owners or callers
retain them.

The whole batch stages before publication. Invalid later bytes/files, file-pin
capacity, native aggregation, collection admission, provider-clone or epoch failure
releases staged resources and preserves the prior provider, FontIds and resolution
cache. Successful nonempty addition advances the font epoch. LineCache refreshes
on its next guarded operation; independently returned old lines and wrappers
retain their original native layouts. Empty additions validate their service and
registry, then leave configuration and generation unchanged.

There are at most 64 cumulative constituent files, including duplicates. The
private native aggregation path allows the original collection plus 64 additions.
Existing file/collection resource and lease limits can reject a batch sooner,
depending on other live owners. A provider with 64 files must be replaced or unset
before more files can be added. No font is installed into the OS, no other service
or Atlas is rebound automatically, and existing immutable fallback policies retain
their original source snapshots. Use the service's provider-aware fallback factory
to create policies for newly added families.

Public interfaces use explicit C3 values, slices, faults and owners. Assignment
does not retain; parent registry storage must outlive owners and weak values.
Main-thread and lifetime checks remain enabled in optimized builds. These
conventions do not establish compiler-enforced moves, memory safety or OS sandboxing.

See [provider semantics](font-provider.md) and [T131 evidence](validation-history.md#validation-t131).
The [copied family snapshot](font-names.md) includes installed and added families.
Full glyph/row/paint/Window services and broad platform,
language/DPI/IME/accessibility/performance qualification remain.
