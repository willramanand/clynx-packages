# Explicit font fallback

`FontRegistry` now owns ordered fallback policies as well as font files. A policy
contains up to eight copied family/source selections. The named-family form is:

```c3
String[2] names={"Segoe UI Symbol","Segoe UI Emoji"};
text::FontFallbacks policy=text::font_fallbacks(&registry,names[..])!;
defer policy.release()!!;
text::Font selected=text::font("Segoe UI")!.with_fallbacks(policy)!;
```

For bundled fonts, pass family selectors from explicitly owned FontFiles:

```c3
text::Font[1] targets={alternate_file.select("My Alternate Family")!};
text::FontFallbacks policy=text::font_fallback_sources(&registry,targets[..])!;
defer policy.release()!!;
text::Font primary=primary_file.select("My Primary Family")!;
text::Font selected=primary.with_fallbacks(policy)!;
```

The policy copies its inputs and explicitly pins bundled target files. Callers
can release the original target-file owners after construction. The primary
file still needs its own owner. Source selectors for fallback targets identify
families, rather than independent face styling: weight 400, normal slant/stretch,
no features and no nested fallback policy are required. Native fallback chooses
a target face using the primary requested face properties. This prevents silently
dropping caller styling or creating nested ownership cycles.

`FontFallbacks.clone` acquires another lease. Assignment aliases one lease;
`take` explicitly clears its source; `release` retires a lease. `dispose` supports
explicit deferred cleanup. `downgrade` and checked `WeakFontFallbacks.upgrade`
follow ordinary main-thread registry rules. `family_count` and
`copy_family(index,output)` return the copied names in caller order, including
unavailable named targets. Short output leaves the destination unchanged.

`Font.with_fallbacks` stores a checked weak identity. Copying the Font into a
description or entity does not retain its policy. Keep a policy owner alive
while using that selector. Native layouts explicitly pin the policy while they
exist; the policy in turn keeps target files alive. Final release invalidates
borrowed selectors, including before exact raster/paragraph cache hits and in
hidden clamped source spans. Already admitted copied pixels need no font owner.
`with_fallbacks({})` clears the optional policy before validating the remaining
primary selector.

Clones share a policy identity. Separately constructed equivalent lists have
separate identities and separate font/cache keys; this is not GPUI's content-based
Arc/Vec equality. An empty list is legal and produces an explicitly owned system-
tail policy. There are 64 policy resource slots and 256 policy leases per parent
registry. Storage is allocated lazily on the heap; the ordinary FontRegistry value
does not inline every copied list. Source pins also consume existing file leases.
Native construction and lease/source-pin capacity failures clean up their staged
resources. Parent storage must stay at a stable address and outlive every escaped
handle/selector use, including closed tombstones. Runtime checks remain enabled
in optimized builds; these conventions do not claim implicit retention, enforced
moves, memory safety, Arc semantics or OS sandboxing.

On Windows, each admitted family's actual native Unicode coverage is appended in
caller order, followed by the system fallback mappings. Unavailable named families
are skipped; explicit bundled-source failures reject construction. The first
layout font supplies the fallback policy, following pinned GPUI Windows behavior.
This is not independent per-range fallback-policy application. Existing static,
rich, wrapped/LF/overflow, color text and editable/geometry paths use the same Font
selector. Primary-family existence remains strict; this feature does not add the
broader TextSystem primary-resolution stack or virtual font aliases.

Each font file still has a private collection and its own loader registration,
factory reference and explicit lifetime. Windows font loading, fallback mapping
and text layout use a compatible shared factory context so in-memory targets can
resolve during fallback. This neither installs fonts nor gives each resource an
isolated native factory. Microsoft documents the selected [coverage mapping](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_2/nf-dwrite_2-idwritefontfallbackbuilder-addmapping)
and [system-tail ordering](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_2/nf-dwrite_2-idwritefontfallbackbuilder-addmappings).

`character_metrics` remains an explicit primary-face query: an unmapped character
can still report glyph zero there while shaped text resolves a fallback. Missing-
glyph reporting/services, virtual aliases, primary-resolution stacks, complete
retained metrics/cache/font facades, broad language/DPI/performance qualification
and macOS/Linux adapters remain open. TEXT-08 is still unearned.

Run `tools/check-font-fallbacks.ps1` for focused actual native/ownership checks,
with `-Unchecked` for optimized guards. See [T121 evidence](validation-history.md#validation-t121).

Fallback source selectors may now use [FontSet](font-sets.md) collections as well
as individual files. The same explicit source pin owns the aggregate while native
coverage mappings and formats/ranges use it. Constituent files remain alive until
the last dependent collection owner releases. The first-format policy is unchanged.
