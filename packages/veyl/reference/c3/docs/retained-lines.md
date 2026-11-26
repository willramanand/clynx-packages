# Explicit retained shaped lines

`TextSystem.layout_line(text, size, FontId, options={})` returns an owned
`TextLine` with an original retained private native layout, copied UTF8 source,
canonical fonts/options and copied shaped-cluster snapshot. The service remains
at a stable main-thread address. Explicitly release each independent owner:

```c3
text::TextSystem system; system.init()!;
defer system.close()!!;
text::FontId font=system.resolve_font(selector)!;
text::TextLine line=system.layout_line("Hello",20,font)!;
defer line.release()!!;
text::Caret caret=line.caret(3)!;
```

`layout_line_runs(text,size,FontIdRun[],options={},empty_font={})` accepts up to
16 positive UTF8 byte-length/font-ID runs. IDs must belong to the same service
and current font epoch. Original source coverage and scalar boundaries are
checked before publication; adjacent equal selectors coalesce. Empty text with
no runs requires an explicit valid `empty_font`, or use `layout_line` directly.
Existing strict single-line UTF8/2048-byte and integer 1..128 shaping-size limits
apply. Mixed font files and feature selectors keep their original native layout.

A line has explicit `clone`, `take`, `release`, `dispose`, `downgrade` and checked
weak `upgrade` operations. Assignment aliases one lease; it does not retain.
Take clears the source by convention, not compiler-enforced moves. There are
64 live line resources and 256 leases per service. The resource lives on the heap
and retains one native layout. Cloning adds an independent lease to that resource,
without reshaping. Main-thread/anchor/provenance/liveness checks stay enabled in
optimized builds. The parent service storage must outlive escaped owners and
weak values. These conventions do not establish memory safety, shared-thread
ownership, Arc semantics or OS sandboxing.

Lines explicitly pin all copied font selectors' primary files and fallback
policies, including policies unused by the native first-format fallback rule.
Native layout ownership also keeps its scoped adapter pins. Construction stages
pins, native configuration and a valid copied cluster snapshot before publishing
an owner. Native/cluster/resource-capacity failure releases staged resources.
The final release closes the native layout before releasing C3 pins and storage.
Registry storage for font files/policies must outlive those uses.

Font IDs and retained line leases have independent lifetimes. `TextSystem.clear`
expires FontIds and their query caches; an existing TextLine retains its original
native geometry and pinned selectors. `TextSystem.close` returns `OWNERS_REMAIN`
while any line owner exists, before clearing faces, configuration or service state.
Release the lines, then close the service. Weak upgrades reject closed services
before touching freed registry storage. Copied selectors returned by a line are
ordinary weak values and can expire after its final owner releases.

`measurements` returns copied width, configured height/baseline and the native
layout's natural ascent/descent. The latter use native line coordinates; they are
separate from the signed primary-face FontMeasurements descent helpers.
`copy_text` copies exact original bytes into caller storage. `primary_font` and
`fonts` return copied canonical selectors. `snapshot` returns the existing copied
ShapedLine cluster/visual-order representation. Editing that copy changes no
retained state. No per-glyph native face pointer or full raw-glyph facade escapes.

`caret`, `hit_text` and `selection_regions` query the same original layout and
return copied geometry. Invalid UTF8 offsets, split scalars, ranges or nonfinite
hit coordinates reject. `wrap_plan(width,max_lines=0)` reuses the retained cluster
snapshot and the pinned ICU/source greedy wrapper, without opening a layout.
Neither these queries nor admission publishes atlas pixels.

This increment supplies independent retained line ownership and queries. The
previous/current-frame cache, reuse indices, retained-line atlas/Element painting,
full shaped glyph/font facade and Window/TextStyle integration remain separate.
This is not source Arc ownership. Retained line reuse does not claim measured
performance or broad typography/platform qualification. See [T125 evidence](validation-history.md#validation-t125).

The [explicit frame cache](line-cache.md) now retains unwrapped lines across
current/previous frames with checked range reuse. Returned TextLine owners remain
independent of cache pins. Wrapped cache reuse and explicit monochrome painting
are described below.

`TextLine.wrap` now creates an independently owned [WrappedLine](wrapped-lines.md)
with copied original-cluster rows and checked width/clamp options. It keeps the
same native original and source pins; wrapper clones use separate wrapper leases.
Full row geometry and styled/color retained painting remain separate.

Wrapped owners now participate in the [same explicit frame cache](line-cache.md)
through dual usage indices and atomic base/wrapper publication. Returned line and
wrapper owners remain independent of cache retirement.

[Original-layout atlas painting](retained-text-paint.md) now borrows TextLine and
WrappedLine owners directly for full/crop/wrapped monochrome coverage. It retains
the original native shaping and row plan; independently returned Run values use
the normal Scene painting path.
