# Mixed-font lines

`text::FontRun` contains a positive UTF8 byte `length` and a copied `Font`.
`text::font_runs(value, entries)` validates and copies at most 16 entries into
`FontRuns`. Their lengths must cover the complete valid single line, with splits
only at Unicode scalar boundaries. Adjacent identical canonical fonts coalesce;
unused storage is zeroed. Zero-length entries, partial coverage, scalar splits
and oversized/forged counts reject. The common font size remains an integer
1–128px, as in the existing atlas API.

```c3
text::FontRun[2] spans = {
    {5, text::font("Segoe UI", 400)!},
    {5, text::font("Segoe UI", 700)!}
};
// Both spaces and punctuation count toward UTF8 lengths.
text::Run run = atlas.prepare_runs("HelloWorld", 20, spans[..])!;
scene.shaped_run(run, 12, 16, ui::rgb(0xffffff))!;
```

`Atlas.prepare_runs`, `prepare_runs_region`, `measure_runs`, `caret_runs`,
`hit_runs` and `selection_runs` accept the original line, common size and a slice
of FontRun values. Geometry offsets are UTF8 byte offsets. Crop arguments are
horizontal pixel start/span, matching `prepare_region`. The complete line shapes
in one native layout; separate substrings are never independently measured and
concatenated. The native backend converts copied lengths to UTF16 ranges. Fonts
from different files, including identical family names, and their feature values
apply to their own ranges. Atlas keys include the complete canonical span list.

For copied per-run colors/backgrounds/solid decorations, use the separate
[styled-text API](styled-text.md), added in T109.

For static elements, call `.shaped_label(value, size, color).font_runs(spans)`.
The slice is borrowed until Frame admission. Frame copies active values and text;
the erased-element registry copies them when its description is created. Calling
`.font(...)`, `.label(...)` or `.shaped_label(...)` clears a prior run list.
An empty list means the existing single-font behavior. Run formatting on editable
fields rejects. All runs currently share one foreground color.

Font selectors remain borrowed weak source identities. Copying a run into a Frame,
erased description or cache does not acquire a FontFile lease. Keep source owners
and registry storage alive under the existing [font ownership rules](fonts.md).
Validation, including cache hits, rejects retired sources. Temporary native layouts
acquire independent leases for every source and release layouts before typography,
collections and source pins. Failed range setup/rasterization does not publish an
atlas run or replace a committed Frame. Public values contain no native pointers.

Selected UTF8 length/font semantics follow pinned GPUI FontRun/TextRun conversion
and its Windows single-layout ranged formatting. This is a monochrome font-run
slice, not full TextRun or StyledText parity. [Styled text](styled-text.md) provides
per-run colors/backgrounds/solid decorations and retains paint boundaries;
[line options](line-options.md) add shared pixel height/tracking. Rich editable
text, wrapping/truncation, inherited TextStyle defaults, explicit fallbacks,
variation axes and other-platform text remain. Identical adjacent font-only runs
are coalesced.

Microsoft documents native [collection ranges](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritetextlayout-setfontcollection)
and [family ranges](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritetextlayout-setfontfamilyname).
See [T108 evidence](validation-history.md#validation-t108) for executed scope and limitations.
