# T74: uniform-list horizontal sizing and scrolling

Executed headlessly on Windows x64, 2026-11-10. Uniform lists now support default
fit-list width and optional unconstrained natural/explicit content width. Rows
share the resolved width, with horizontal scrolling over the existing independent
axis pipeline. This extends T72/T73 and does not complete list parity.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
Application/check binaries are rebuilt with compiler checks enabled at the end.

tests/unit/uniform_width.c3 executes:

- A million-row measured list with a percentage-width row and four fixed-width
  children plus gaps. The single sample reports natural width 86 and one-line
  height 10; a 46-pixel padded viewport exposes horizontal range 40. Actual rows
  and analytical geometry share the full width.
- A definite zero-percent text child remains zero during the natural pass and
  creates no phantom horizontal overflow.
- Keyed reveal of an offscreen end slot, diagonal queued offsets, left/right
  logical anchors, and horizontal trailing-edge restoration when natural width
  changes from 86 to 130. Vertical offset is preserved. Aborted width/mode changes
  preserve old metadata/offset and pending request; fit-list commit disables x
  and remeasures wrapped height at the viewport width.
- Explicit content minimum over measured natural width, plus a caller-height
  list with width 200. Absolute right alignment, image/text-independent paint,
  hit geometry and full-model item alignment use that width. Empty models ignore
  explicit minimum overflow.
- Horizontal wheel Event dispatch into virtual row geometry, stale query rejection
  until rebuild, and the existing nearest-oversized physical-start reveal rule.
- Nested tracked normal/virtual keyed reveal, inner-to-outer horizontal projection,
  cumulative two-axis queries/clips/hits, independent diagonal residual routing,
  and disabled virtual horizontal input passing to an ancestor.
- Runtime rejection of forged modes, negative/nonfinite minimum, a contradictory
  fit-list minimum and extreme finite horizontal precision. Committed geometry
  and a pending diagonal request survive failure and apply on valid retry.
- An 80x10 RGBA image plus padding supplies natural sample width 84/height 14.
  Content-sized list width resolves from the sample; a wider fixed viewport is
  respected. Only actual frame image atlas/paint/hit output is published.
- Native Windows suite only: actual DirectWrite intrinsic text width creates
  horizontal overflow and supplies actual frame text pixels. The portable adapter
  deliberately skips the native-shaper case.

Existing measurement, lifetime, frame, layout, input and image/text suites also
run. No interactive windows, real input injection, clipboard access or GPU
presentation occurs. Live scrolling, real IME/accessibility, broad performance/
correctness and native other-platform qualification remain unrun.

## Scope

UniformListOptions selects FIT_LIST or UNCONSTRAINED and an optional finite
content-width minimum. The default is unchanged. Unconstrained sample layout
first resolves natural intrinsic width, treating nonzero percentage widths as intrinsic
contributions only for this isolated pass. Zero percent retains definite sizing.
Definite layout then resolves ordinary
percentages and row height at max(viewport, natural, minimum). Full content width
participates in row/container layout, horizontal range and copied model geometry.

Existing queued offsets/item/key reveal/anchors and componentwise scroll routing
operate on both candidate axes. Options, natural measurement, resolved width and
offset publish with the scene at commit. Actual row content still shares the
64-node/4096-byte/16-level frame budgets. Public offsets remain floats with runtime
numeric/precision guards. This is a selected portable intrinsic model, not full
CSS/Taffy MaxContent or upstream Infer/Auto sizing parity. Decorations, richer
strategies, variable heights and complete upstream facades remain.
