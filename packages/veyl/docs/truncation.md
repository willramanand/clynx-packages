# Copied single-line truncation

`Atlas.truncate`, `truncate_runs` and `truncate_styled` return copied UTF8 text
and, for the latter two, canonical copied font/style spans. They measure text;
they do not publish atlas pixels, placement, strings or cache entries. Prepare
the returned text with the existing ordinary or rich atlas API when painting.

```c3
text::TruncatedText shortened=atlas.truncate(
    "A long title",20,120,font,text::TruncateFrom.END,"…")!!;
text::Run painted=atlas.prepare(shortened.value()!!,20,font)!!;
```

All three methods take `value`, `size` and `width`, followed by the font selector
or font/style slice, `from` (default END), `affix` (default `…`) and `LineOptions`.
START and MIDDLE are explicit alternatives. Rich output supplies `styles`;
font-run output supplies `fonts`, with checked `.entries[:.count]` slices. The
`value()` view borrows the result's copied byte array; keep that result alive.
Font selectors remain checked weak source identities, not retained font owners.

The whole original string is first shaped with its actual fonts/features/options.
If its advance fits, the original text and spans return intact. This avoids
truncating ligatures or kerned text merely because isolated character advances
are wider. Otherwise a scoped single-font wrapper measures isolated scalars,
using the first run's font for mixed/rich input. That follows GPUI's single base
font wrapper; it is not a per-run optimal fit solver. The tracking option is an
original extension and uses the configured isolated-character layouts too.

The selected pinned rules are intentionally preserved:

- START/END remember a cut when consumed advance plus affix width is **strictly
  less** than the width, and detect overflow when the consumed width's floor
  exceeds it. END trims trailing Unicode whitespace and ASCII punctuation.
- MIDDLE divides the remaining content budget two thirds to the front and one
  third to the back. If the affix consumes that budget, only the affix remains.
- The affix can exceed the width. The returned result is not a guaranteed-fit
  contract; later shaping/context and mixed fonts can also alter its advance.
  START preserves the pinned initial-cut behavior: a zero budget on multiple
  scalars can return the affix plus everything after the first scalar.
- Cuts are UTF8 scalar boundaries, matching the selected source algorithm.
  Truncation does not promise grapheme or original ligature preservation at a
  cut; the returned text is reshaped when prepared.

At an exact style boundary END and MIDDLE attach the affix to the following
source run; START attaches it to the preceding removed run. A cut within a run
uses that run. Foreground, font/features/source, background and decorations are
copied. Surviving prefix/suffix spans are clipped and identical adjacent spans
coalesce; zero-length spans are omitted. Empty custom affixes are supported.

For independent layout work, `truncation_plan(value, advances, width,
affix_width, from)` accepts exactly one finite nonnegative isolated advance per
Unicode scalar. Its `TruncationPlan` has source `prefix_end`, `suffix_start`,
direction and `truncated` state. `.apply`, `.apply_fonts` and `.apply_styles`
validate these source boundaries, apply a custom affix, and return copied values.
These pure helpers do not perform the native shaped-fit guard. Caller-supplied
plans are revalidated; they are not source identity or lifetime certificates.

Limits are 2048 UTF8 bytes for source, affix and output, 16 font/style spans, and
width/aggregate isolated advances up to 1,000,000 pixels. Capacity, invalid
UTF8/controls, malformed metrics/plans/spans, thread violations and expired font
sources return explicit faults in optimized builds too. Native layouts and font
pins are scoped and released on failure. There is no retained native owner.

This increment is a single-line foundation. Wrapped limits, LF paragraph
truncation, responsive Element options and full inherited TextStyle integration
remain open. Broad language/bidi, DPI, accessibility, performance and other-platform
qualification remain separate. See [T117 evidence](validation-t117.md).
