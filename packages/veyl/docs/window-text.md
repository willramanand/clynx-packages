# Retained window text and isolated wrapping

`WindowTextSystem` is a checked, address-stable service over a caller-owned
`TextSystem` and its line cache. It needs no native window. It provides resolved
single-line layout, styled shaping, cached scalar/em widths and retained multiline
shaping. Fractional sizes remain exact cache inputs.

`shape_line` returns a checked `StyledTextLine`. Its layout owns an independent
line lease; decoration snapshots contain copied colors and lengths. Foreground,
underline and strike changes split native shaping; background-only changes do not.
Decoration coalescing ignores font identity. `Atlas.prepare_styled_line` borrows
the original layout and snapshot and stages all paint before atlas publication.
Forced-width lines retain explicit unsupported status on this native Draw route;
the existing positioned-glyph route is separate.

`shape_text` preserves LF consumption, consecutive and trailing empty lines, and
returns a disposable collection of independent `StyledWrappedLine` owners. Its
background boundaries split shaping, as in the pinned source. An optional clamp
counts soft-wrap boundaries across physical lines; zero or an exhausted budget
still keeps an overflowing final row and does not omit subsequent physical lines.
Failed admission restores the previous raw/wrapped cache maps and use lists.
Retained wrapped paint borrows original native layouts and wrap plans; these
styled wrapped paint packets are currently uncached.

Assignment aliases checked leases. Use explicit `clone`, `take`, `release` and
checked weak upgrades where supplied; these conventions do not implement automatic
destruction, compiler-enforced moves or memory safety. Keep the `TextSystem`
header alive until every child is released. Closing a service or clearing its
font cache does not invalidate independently retained layouts. Parent close
refuses live children before cleanup.

`TextSystem.line_wrapper` returns an exclusive mutable `LineWrapperHandle` for
isolated-character wrapping and truncation. Text and inline-element fragments,
grapheme starts, indentation adjustments and truncation run splices follow the
pinned wrapper semantics. Copied results own their text storage. The wrapper pool
has 16 active slots and eight idle caches, keyed by exact font identity and size.
There is no clone or weak API for this mutable handle. Release expires aliases;
font clear expires measurement authority while still permitting release. Copied
font selectors retain their existing source-lifetime requirements.

`TextSystem.prewarm_fonts` resolves and deduplicates font descriptors, then borrows
checked faces synchronously to a private backend hook. The pinned Windows backend
inherits an empty hook, so this operation performs resolution without claiming a
measured warming benefit. Later resolution failure keeps earlier cache effects
and skips the hook.

Source attribution is retained in each adapted module. The
[operation review](text-service-parity-review.md) distinguishes selected behavior
from remaining App reporting delivery, complete paint services and broader platform,
performance, IME and accessibility qualification.
