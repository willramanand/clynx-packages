# Copied shaped text and wrap plans

`Atlas.shape(utf8, size, font, options)`, `shape_runs` and `shape_styled` return a
copied `ShapedLine`. The latter two accept the same FontRun/TextRun slices as
existing whole-line atlas requests. Font owners and registry storage must remain
valid during admission. The returned value owns its UTF8 bytes and geometry; it
holds no native layout, font pointer or source lease and survives font teardown.
These calls change no atlas pixels, placement or cache metadata.

Logical `clusters[:count]` cover the source exactly, with UTF8 start/end byte
offsets, left edge, advance width and an RTL flag. `visual[:count]` is a stable
permutation sorted by left edge, then logical ordinal. Native Windows queries use
DirectWrite cluster metrics and hit-test positions; UTF16 lengths convert to UTF8
at the private adapter boundary. Feature settings, font spans, rich paint boundaries
and explicit height/tracking apply through the existing whole-line layout.

`shaped_line(utf8, clusters, width, height)` constructs the same checked copied
value for another backend. Source length and cluster count are bounded by 2048;
input must be a single line. Geometry must be finite, widths/heights nonnegative
and coordinates bounded by 1,000,000 pixels. `ShapedLine.canonical()` validates
source coverage and the stored visual permutation again. Public value fields do
not confer trust after caller mutation.

`line_breaks(utf8)` returns copied ordered UTF8 opportunities, including zero and
the final byte offset, for at most 2048 bytes. It accepts strict UTF8 including
hard breaks; single-line restrictions belong to shaped snapshots. The private
service uses the pinned GPUI ICU 2.3.0 `new_for_non_complex_scripts` configuration
with compiled data and defaults disabled. It is also used by portable checks;
those checks execute real ICU, with no DirectWrite or window backend.

`line.wrap_plan(width, max_lines = 0)` filters those opportunities to actual
shaped-cluster starts and applies the selected GPUI greedy segment-transition,
last-opportunity and emergency-boundary rules. Width zero is permitted and never
splits the first cluster. A plan contains up to 64 `WrapRow` values. `first..last`
is a half-open range into the shaped line's **visual permutation**, not a UTF8
range. `origin` and `width` refer to the original unwrapped geometry. Retain the
unchanged source snapshot alongside its plan; the plan carries no owning handle.

Zero `max_lines` means no requested clamp, subject to the capacity: needing 65
rows returns `TEXT_FULL`. An explicit limit from 1 through 64 stops adding
boundaries and sets `clamped` on overflow. The last row retains the remaining
source geometry, so it can exceed the requested width. This is a line-boundary
plan, not ellipsis insertion or removal of the remaining source text. Invalid
arguments reject before publication. The private native/ICU output adapters stage
work so failed count, UTF8/UTF16, capacity and hit queries preserve caller output.

```c3
text::ShapedLine line = atlas.shape("AB AB", 20, selected_font)!!;
text::WrapPlan plan = line.wrap_plan(35)!!;
foreach (row : plan.rows[:plan.count])
{
    foreach (ordinal : line.visual[row.first:row.last-row.first])
    {
        text::ShapedCluster cluster = line.clusters[ordinal];
        // cluster.start/end index line.storage; x is in the unwrapped line.
    }
}
```

The snapshot uses DirectWrite cluster geometry rather than exporting GPUI's full
per-glyph run representation. Visual sorting, tied/zero-width clusters and native
fallback can differ from that representation. Focused synthetic RTL/CJK and native
original-font tests are evidence for the stated rules, not full Unicode/bidi or
cross-font fidelity qualification. [Wrapped mono/font-run raster](wrapped-text.md) and
[responsive labels](responsive-text.md) now use this foundation. LF paragraphs
combine it as described below; wrapped hit/caret geometry and
start/end/middle/custom-affix truncation remain subsequent integration work.
T112 itself did not enable Element wrapping; T114 adds an explicit static-label opt-in.

Normal builds are locked and offline. `tools/bootstrap-text.ps1` explicitly fills
the project-local cache; all dependency versions/checksums match pinned GPUI.
See [dependency notices](../third_party/text-dependencies.md),
[source map](port-map.md) and [executed checks](validation-history.md#validation-t112).

[LF paragraphs](paragraphs.md) now combine these physical-line operations into
hard/empty/trailing lines with global source spans, aligned staged masks and
fractional native phase. Static shaped labels detect LF automatically. Truncation,
wrapped editing and the documented broad qualifications remain open.
