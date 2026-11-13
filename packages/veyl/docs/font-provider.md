# Configured text-service font collections

`TextSystem.set_font_collection(collection)` explicitly clones an immutable
FontSet into that service. Unsourced family requests check this collection first,
then use the ordinary installed-family lookup when the family is absent. Requested
weight, slant, stretch, features and character-fallback policy are preserved.
An explicit file or collection selector takes priority and bypasses the provider.
The configuration does not install fonts or change another service or Atlas.

```c3
system.set_font_collection(collection)!;
text::FontId title=system.resolve_font(text::font("Project Family",700)!)!;
text::Font selected=system.select_font(text::font("Project Family",700)!)!;
// selected is a copied weak selector for the actual resolved source.
```

`has_font_collection` reports whether a provider is configured. `font_collection`
returns an independent explicit owner, or FONT_COLLECTION_UNSET. Passing the empty
FontSet to `set_font_collection()` unsets it. Repeating unset, or passing another
lease for the same immutable collection, preserves the font epoch and existing
FontIds. A different collection stages its owner and checks the epoch budget
before releasing cached faces and advancing the epoch. Clone or generation failure
leaves the provider and existing IDs intact.

Changing the provider invalidates old FontIds and the resolution cache. LineCache
drops its obsolete frame pins on the next guarded operation. Independently owned
TextLines and WrappedLines retain their original native layouts and source pins,
so their existing queries remain usable. `clear` invalidates font caches while
retaining provider configuration. `close` checks outstanding lines before releasing
fonts, the primary resolution stack and provider. Registry headers must outlive all
escaped collection/line/policy owners and weak selectors.

`FontSet.has_family(name)` returns a checked boolean. Confirmed absence is false;
a native lookup failure is TEXT_FAILED. Provider resolution propagates that failure
without negative caching or entering primary fallback. Existing selector validation,
main-thread, parent-anchor, lifetime and capacity checks remain enabled in optimized
builds. Family lookup follows the existing native alias mapping.

`system.font_fallbacks(&registry,names)` constructs an immutable character-fallback
policy with provider-aware source selection for up to eight names. Present names
pin the current collection; absent names retain the ordinary installed-source
behavior. Replacing the provider does not rewrite a previously created policy.
Create a new policy to use the replacement collection. Primary fallback-stack
candidates without explicit sources also resolve through the current provider.

`select_font` returns the actual resolved Font value for existing Atlas/Element
APIs; copying it does not retain. Its source collection must remain retained while
it is used. Hold an explicit collection owner if the selector must survive provider
replacement or release of the service's last source pin. [Font additions](font-loading.md)
now stage immutable provider extensions from copied bytes or existing files.
There is no automatic global Atlas/Element rebinding or OS font-database refresh.
[Copied available-family snapshots](font-names.md) include the current provider.
Broader glyph/row/paint
services and platform/language/DPI/IME/accessibility/performance qualification
remain. See [T130 evidence](validation-history.md#validation-t130).
