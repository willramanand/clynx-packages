# T75: uniform-list Auto and Infer sizing

Executed headlessly on Windows x64, 2026-11-10. Uniform lists now distinguish
upstream-default Auto styling from explicit Infer preferred sizing. A bounded
controller reconciles representative width/height using one sample graph.
The full port, list facade and Taffy parity remain incomplete.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
The final application/check binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_sizing.c3 executes:

- An unstyled Auto content height remains zero, while a million-row Infer list
  caps to a 60-pixel viewport and constructs three 20-pixel rows. A two-row Infer
  list stays 40 pixels tall, and an empty model contributes no content height.
- Empty padding/minimum allocation, min/max bounds, explicit pixel/percentage
  heights, border padding, physical margins, flex growth and parent row stretch.
  Nonstretch alignment preserves a small inferred preference.
- Single absolute top/bottom anchors reduce inferred available space. Paired
  anchors retain common stretch behavior. A painted-but-aborted mode change
  preserves viewport, retained identity and a pending distant jump. Valid commit
  resolves it against the final viewport; a forged mode rejects atomically.
- A measured fit-list Infer element with initially unresolved width derives
  natural width 22 and row height 11, then constructs six rows in its 60-pixel
  viewport. The sample builder runs once and natural-width metadata publishes.
- A wrapped parent changes the list's assigned width from its initial allocation,
  and a percentage-width row changes wrapping/height. Reconciliation settles at
  width 86/height 49 using one sample callback and one actual row. Final hit
  geometry agrees with the responsive result.
- Intrinsic wrapped-row cross height stays uncapped until placement. A content
  ancestor carries full model height 80, while a 50-pixel maximum yields local
  viewport 50 and scroll range 30. Local viewport sizing remains distinct from
  ancestor clipping.
- Auto growth, Infer shrink and explicit Infer growth share header/footer space
  through the existing opt-in flex weights, producing a 70-pixel viewport.

Existing measurement/width suites now select Infer explicitly for their content-
sized fixtures. Their callback cleanup, image/text/natural-width, pending request,
capacity and rollback checks continue to execute in both optimized modes. Native
Windows runs retain actual DirectWrite/WIC CPU evidence; the portable adapter
deliberately has no shaper. No interactive windows, real input injection,
clipboard use or GPU presentation occurs. Real IME/accessibility, live scrolling,
broad performance/correctness and native other-platform qualification remain unrun.

## Scope

UniformListOptions.sizing selects Auto or Infer. Auto contributes no model-derived
intrinsic box; styles and parent allocation determine it. Infer contributes full
model height and representative natural width, with a content height capped to
assigned available border space during placement. Margins/insets and ordinary
explicit lengths, min/max, flex, stretch and anchor precedence remain in effect.
Intrinsic cross measurement is unbounded rather than incorrectly capped to zero.

Representative construction still runs once. The temporary graph and source are
laid out up to a bounded limit until row width stabilizes with the measured
height. No automatic user-callback retry is introduced. Natural width is copied
with measurement metadata at commit. Aborted/failed frames preserve the previous
snapshot, bindings and requests through the existing frame contract.

Actual content still shares the 64-node/4096-byte/16-level frame budgets. This
engine uses opt-in grow/shrink weighting and selected available-space rules;
full Taffy flexbox/sizing, decorations, richer strategies, variable-height lists
and complete upstream facades remain.
