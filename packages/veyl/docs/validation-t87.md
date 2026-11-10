# T87: layout-field conversion and device-pixel pipeline

Historical checkpoint: [T88](validation-t88.md) supersedes the former element-frame path and portable fake layout provider.

Executed headlessly on Windows x64, 2026-11-10. The typed engine now maps the
layout fields consumed by pinned GPUI's Taffy adapter, within declared capacity
bounds, and applies its authored/measurement/absolute-edge device-pixel rules.
The existing element-frame layout is still active; text/image/list routing,
live DPI/render review and the full port remain incomplete.

## Reference and implementation

The pinned Zed commit remains `f0d896f2c18a543335eb155f729d36b624695591`.
New audit sources are `style.rs` blob `323c79e004fef41ffce959ac67eee2600ab50d39`,
`util.rs` `13ee752dadf00ac0f4f2e450bb908ba544550943` and `geometry.rs`
`234299825c92fd53e05d284559d166cce0d33dac`, alongside the previously recorded
`taffy.rs`. The ledger now contains 11 source blobs and 30 grouped selected
contracts, not a completed-feature or exported-API denominator.

Copied C3 styles add percentage/rem/min/max/basis/aspect sizing, signed margin/
inset edges, per-edge padding/strokes, wrapping/alignment, overflow/gutters and
bounded grid templates/placement. `Element.layout_style` maps existing layout
fields without capturing resources. Existing inward borders remain paint-only;
pure clip preserves automatic minimum sizing. The public Style still has no
complete paint/refinement/inheritance facade.

Common C3 code resolves device metrics while keeping authored engine state
logical. Callbacks receive logical known/available constraints, measured sizes
ceil in device space and raw absolute origins accumulate before edge snapping.
Published relative bounds correspond to the final absolute positions. Default
options are scale 1, rem size 16 and snapping enabled; explicit raw comparison
mode disables these rounding phases. See [layout contract](layout-style.md).

The production rich packet has its own private ABI/version/size/offset metadata.
The retained evaluation ABI remains unchanged. Both use one Rust tree solver.
Taffy 0.15.0 and supporting package pins/features/hashes are unchanged; builds
remain locked/offline. GPUI's Apache-2.0 notice is retained with source identity
and the native package records MIT AND Apache-2.0 adaptation terms. This does
not add a runtime dependency on the Rust GPUI crate.

## Executed evidence

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. The deterministic
test provider checks C3 contracts, not native layout correctness. New tests cover
Element field translation, rem/percentage/signed metrics, tie rounding including
negative zero, minimum strokes, measured ceiling, runtime enum/range/canonical
validation, default snapping/raw mode and invalid-option/scaled-overflow rollback.
Existing ownership, lifetime, frame/list, text/image/input and async checks run.

Actual Taffy checks in `tests/platform/windows/layout_style.c3` verify independent
expected rectangles for:

- Percentage sizes, explicit min/max including minimum winning a conflicting
  maximum, rem flex basis/growth and aspect ratio.
- Signed margins/relative insets, auto main-axis margins, percentage absolute
  anchors and fill between opposing edges.
- Wrapped line distribution, per-item alignment and reversed wrap placement.
- Per-edge padding and minimum strokes at 1.5x; percentage/rem padding and gap.
- Independent horizontal/vertical scrollbar gutters.
- Explicit and negative grid lines, spans, rows and the three pinned grid
  minimum/content policies.
- Equal flex shares closing 101 pixels as 50+51 at 1x, 100.8 logical root width
  at 1.25x, raw 50.5 comparison shares and logical callback constraints at 1.5x.
- A nested raw origin 75.75 snapping to 76 despite its parent independently
  snapping 50.5 to 50; this rejects accumulating rounded parent positions.
- Rich native packet enum/dimension/border/optional/grid rejection before user
  callbacks or output writes, and invalid measured-result rollback.

The DPI known-width fixture initially assumed a standalone styled leaf must
receive a known-width pass. Taffy can provide that constraint through available
space instead. A measured child under a flex parent now exercises the known
path, while unknown/min/max-content passes remain valid.

An additional oversized-padding regression first failed: a 10×10 authored box
with padding 8 receives negative content space from Taffy, and V117 rejected it.
The shared/native admission rules now preserve finite signed available space;
known/result sizes stay nonnegative. The callback observes the signed constraint
and the final border-box minimum is 16. NaN/infinity and malformed variants still
reject. The old negative-space rejection fixture was corrected accordingly.

`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked suites including both V119 suites and 34 intended compile-time
rejections. Final application/check binaries are rebuilt with checks enabled.
`tools/check-taffy.ps1` and `-Unchecked` pass against the shared refactored solver,
and the proof executable is rebuilt with checks enabled. Package/architecture
checks and source/evidence links pass.

No windows, input injection, clipboard interoperability or GPU presentation ran.
The known installed Windows keyboard snapshot remains a read-only check in the
existing suite. Actual monitor/DPI changes, font raster/GPU alignment, broad CSS/
numeric/performance/accessibility/IME/platform qualification and macOS/Linux
implementation remain unclaimed. Explicit C3 ownership is not implicit retain,
compiler-enforced moves, Arc semantics, memory safety or OS sandboxing.
