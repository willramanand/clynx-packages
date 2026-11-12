# Remaining text-service work

The pinned lexical inventory has 31 eligible methods across TextSystem (21),
WindowTextSystem (6) and LineWrapper (4). LineWrapperHandle has no independent
eligible methods: its Drop/Deref/DerefMut implementations are implementation
details. These counts describe this selected scope, not all text APIs or a
coverage denominator. No current global mapping changes follow from this note.

The next implementation packages should reuse delivered engines:

1. Carry fractional font sizes through retained layout, cache keys and private
   native shaping. Metric scaling already accepts fractional sizes, including
   authored 15.5px cases. TextSystem.layout_width and retained layout still take
   integer sizes. Changes need native fractional caret/glyph/width evidence and
   cache-separation checks; an integer rounding adapter would leave this gap.
2. Compose the retained WindowTextSystem services. LineCache already supplies
   frame reuse and retained layouts; T152 supplies forced glyph positions and
   independent painting. Source shape_line additionally retains decoration runs;
   layout_line converts TextRun descriptors into resolved FontId runs while
   respecting decoration boundaries. Source shape_text consumes styles across LF
   boundaries and applies a global wrap-line clamp. Existing Atlas rich paragraph
   painting supplies useful behavior but does not alone implement that retained
   service. No native window is required by the source constructor.
3. Add the isolated-character LineWrapper service and reusable width cache.
   Source wrap_line accepts text and inline-element fragments, enforces grapheme
   boundaries and supports continuation indentation. The existing shaped-cluster
   WrapPlan and retained WrappedLine are different operations. Existing scalar
   truncation budgets and actual shaped-fit checks can be reused, with an explicit
   handle release replacing source Drop-based cache return.
4. Add prewarm entry and backend hook with checked ownership. Source prewarm_fonts
   resolves descriptors, deduplicates FontIds and calls a platform hook; the
   PlatformTextSystem trait permits an empty default implementation. Warming a
   main-thread C3 TextSystem does not authorize moving that service onto a worker,
   and no performance improvement can be claimed without measurement.

Missing-grapheme reporting also remains an implementation gap. The selected
source reporting methods are crate-private, so their absence must not be hidden
by an exported-method count. Broad IME, accessibility, other-platform and
performance qualification remain separate work.

Source basis: pinned text_system.rs methods at lines252–515 and643–925,
text_system/line_wrapper.rs wrap/truncation methods, and the PlatformTextSystem
trait prewarm hook at platform.rs:1557. Existing execution evidence is in
validation-t123 through validation-t136, metric-api-review.md and the T152
evidence. This note adds no execution claim or completion-hour estimate.
