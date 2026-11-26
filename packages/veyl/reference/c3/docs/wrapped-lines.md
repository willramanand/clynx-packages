# Independently owned wrapped lines

`TextLine.wrap(options={})` returns an explicit `WrappedLine` owner. It retains
an independent original TextLine lease and a copied wrap plan. Changing widths
never reopens native shaping. Use `line_wrap(width,max_lines=0)` for enabled
wrapping; default options mean no wrap. Width is finite 0..1,000,000 and the
optional clamp is 0..64. Disabled options reject nonzero width/clamp fields.

```c3
text::TextLine original=system.layout_line("Hello",20,font_id)!;
defer original.release()!!;
text::WrappedLine wrapped=original.wrap(text::line_wrap(80)!)!;
defer wrapped.release()!!;
text::WrapPlan rows=wrapped.plan()!;
```

The wrapper uses original copied shaped clusters and the existing pinned ICU/
source greedy wrapper. Ligatures stay whole. The final clamped row retains
remaining horizontal overflow; a clamp does not truncate source text. A plan has
at most 64 rows. No-wrap and empty text preserve one row. Width zero is valid.

`width` follows source WrappedLineLayout: the minimum of original line width and
requested wrap width, or original width when wrapping is disabled. It can be
smaller than an overflowing row's actual width. `size(line_height=0)` returns that
intrinsic width and row count times the original configured line height. A
positive finite override up to 1024 supports fractional line-height sizing; zero
uses the original height. This is copied metadata, not an atlas allocation.

`plan` and `options` return copied values. `copy_text`, `length`, `font_size`,
`ascent` and `descent` read original line metadata. `unwrapped` returns an explicit
independent TextLine clone that must be released; its native geometry remains
original and unwrapped. Row-specific caret/hit/selection and painting are separate.

WrappedLine has explicit clone/take/release/dispose/downgrade and checked weak
upgrade operations. Assignment aliases one lease; it does not retain. Each
wrapper resource owns one original-line lease; wrapper clones share that resource.
There are 64 wrapper resources and 256 wrapper leases per service, independent of
the parent's existing line-resource/lease limits. Plan or child/wrapper capacity
failure releases staged ownership without publishing a wrapper. Final wrapper
release releases its child; it closes native shaping only when no other original
line owner remains.

The parent TextSystem storage must outlive escaped owners/weak values. Font-ID
clear does not retire a wrapper or its original source pins. Service close
preflights wrapper owners before line/font state and returns OWNERS_REMAIN while
wrappers exist. Optimized thread/anchor/provenance/liveness checks apply. Weak
access checks the parent header before freed registry storage. These conventions
do not establish memory safety, Arc/shared-thread ownership, automatic retention
or compiler-enforced moves.

The copied plan representation and bounded explicit ownership are C3 policies.
Full row geometry, styled/color retained painting and Window/TextStyle/physical
glyph/reporting services remain. See [T127 evidence](validation-history.md#validation-t127).

The [frame cache](line-cache.md#wrapped-entries-and-cross-layer-transactions) now
reuses WrappedLine owners with canonical width/clamp keys and dual frame indices.
Publication stages both original and wrapper owners. [Monochrome atlas painting](retained-text-paint.md)
now borrows the original layout/snapshot/plan without reshaping.
[Wrapped caret/hit/selection geometry](wrapped-geometry.md) now projects original
native queries through those stored rows, with explicit boundary affinity.
Physical glyph/runs, styled/color retained painting and wider services remain.
