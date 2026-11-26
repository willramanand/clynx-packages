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

## Wrapped and LF truncation output (T118)

`Atlas.truncate_wrapped`, `truncate_wrapped_runs` and `truncate_wrapped_styled`
take `value`, `size`, `width` and `max_lines`, then the font selector or spans,
direction, affix and line options. A line budget of 1..64 is explicit. LF source
text and font/style spans crossing LF are supported. Affixes remain single-line.
The copied result's `paragraph` flag makes `value()` admit strict LF paragraphs.
Existing single-line methods keep rejecting LF.

`truncation_wrapped_plan(value, advances, width, max_lines, affix_width, from,
space_width)` exposes the corresponding pure plan. Advances include exactly one
zero entry for each LF; `space_width` is the isolated ASCII-space advance used
for source continuation indentation. END walks the pinned ICU word boundaries
and counts explicit newlines. On the final allowed line it remembers positions
whose text plus affix is **less than or equal** to the width, and cuts on strict
overflow. Source continuation indentation uses at most 256 leading space bytes.
Empty-line boundaries are consumed so they cannot block later word opportunities.

For START the source uses a flat width×line-budget; MIDDLE uses one flat width.
A one-line budget also uses the flat algorithm. These wrapped methods preserve
that behavior, including the absence of the ordinary API's honest shaped-fit
shortcut. For example a ligature that fits through `truncate` can be reduced
through a one-line `truncate_wrapped` request. No stronger fit policy is implied.

A newline on the final line adds an affix only when real, non-whitespace content
follows. Whitespace-only trailing physical lines return unchanged. Consequently
truncation output is separate from painting's visible line clamp. Likewise,
mixed-font advances or an overwide affix can overflow after reshaping. This API
does not promise that preparing the result without a clamp fits the requested
row count.

Use `.apply_paragraph`, `.apply_paragraph_fonts` or `.apply_paragraph_styles` to
apply a plan to LF source text independently. They copy and canonicalize spans
using the same affix inheritance rules. Per-scalar native layouts remain scoped;
temporary width scratch is explicitly freed. Successful and failed measurement
leave prior atlas data unchanged.

Responsive Element controls and visible clamps are described below. Full
inherited TextStyle integration remains open. Broad language/bidi, DPI, accessibility, performance and
other-platform qualification remain separate. See [T117](validation-history.md#validation-t117) and
[T118 evidence](validation-history.md#validation-t118).

T119 connects these values to responsive static labels with copied overflow
options and explicit visible row limits. It also exposes non-wrapped LF
`truncate_paragraph/_runs/_styled`, whose honest fit guard checks each physical
line before the flat source decision. See [responsive overflow](responsive-overflow.md).
