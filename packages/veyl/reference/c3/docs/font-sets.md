# Checked immutable font collections

`font_set(FontRegistry*, FontFile[])` creates an owned FontSet combining up to
64 existing files. It stages independent file clones, then builds one private
native collection. Families and matching styles are aggregated: separate regular
and bold files can be selected through one family. An empty collection is valid.
The operation does not install fonts or change the system font database.

```c3
text::FontFile[2] files={regular,bold};
text::FontSet collection=text::font_set(&registry,files[..])!;
defer collection.release()!!;
text::Font title=collection.select("Project Family",700)!;
```

`system_fonts(&registry)` creates an explicit read-only installed-family collection
from the private platform snapshot. It uses the same copied enumeration and
selector API. It does not activate fonts, install files or promise automatic
updates when the OS font database changes.

FontSet supplies checked `has_family`, `family_count`, `copy_family(index,caller_slice)` and
`select(family,weight=400,slant=NORMAL,stretch=NORMAL)`. Family output is copied
through bounded caller storage. Existing UTF8/family/face limits apply. Alias
expansion is shared with the existing native selection path. A missing collection
family fails explicitly; it does not silently select an installed primary family.
Character fallback remains the separately configured layout policy/system tail.

The owner has explicit clone/take/release/dispose/downgrade and checked weak
upgrade operations. Assignment aliases one lease; it does not retain. Each parent
registry lazily owns a 64-resource/256-lease collection table. Constituent files
may belong to other registries on the same owner thread; those registry headers
must also outlive the collection's pins. Inputs are FontFiles, so a collection
cannot recursively include itself through this API. Equivalent independent
collections have distinct source identities.

A Font selector stores a weak `source_set` for a collection, or its existing weak
`source` for an individual file. Both simultaneously are invalid. Canonical font
and every existing cache identity include the selected source kind/identity.
Copying a selector adds no owner. A private typed SourcePin unifies explicit
file/set ownership across native formats/ranges, fallback policies, primary
metrics, resolution stacks and retained lines. No raw native collection or loader
escapes the backend.

After successful construction, caller file owners can release. Layout/service/
policy/line pins can keep a collection live after its caller owner releases. Its
native collection closes before constituent file pins, so in-memory loaders
remain registered while dependent native resources exist. Native or late pin/
owner-capacity failure closes all staged resources. FontRegistry.close checks
fallback, collection and file owners before freeing lazy tables. Optimized thread,
anchor, foreign/stale/closed/lease checks apply. Parent storage must outlive escaped
owners/weak values; conventions do not establish memory safety, Arc/shared-thread
ownership, OS sandboxing or compiler-enforced moves.

The Windows adapter aggregates native font sets in a compatible shared factory
context, retaining explicit per-file loader lifetimes. Installed collection access
is read-only. The portable fake backend tests lifetime contracts, not parsing or
native matching. Other platform adapters remain unimplemented.

The [configured service provider](font-provider.md) adds provider-first resolution
and explicit epoch replacement. [Font additions](font-loading.md) extend the service's
collection with flattened file pins. [Copied available-family snapshots](font-names.md)
provide sorted unique installed/provider names. Broader glyph/reporting services and broad
font/language/DPI/IME/accessibility/performance/non-Windows qualification remain.
See [T129 evidence](validation-history.md#validation-t129).
