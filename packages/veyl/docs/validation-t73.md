# T73: representative uniform-row measurement

Executed headlessly on Windows x64, 2026-11-10. Uniform lists can now derive their
row height from a selected representative element layout, then build visible rows
using that height. This extends the explicit-height T72 slice; it does not complete
UniformList or variable-height List parity.

## Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish macOS/Linux native support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
The final application/check binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_measurement.c3 executes:

- One selected sample before a million-row visible build. The representative
  index clamps to the final row; empty models skip both passes and report zero
  measurement. Full count/range and a distant pending index use the measured height.
- Width-dependent wrapping at two padded content widths, with measured heights
  of 23 and 49 pixels. A pending logical anchor resolves after the new height.
- Separate sample node/text budgets, including a source frame with 62 nodes and
  a completely full 4096-byte text arena. The sample does not consume either
  source budget. Temporary App resources return to the prior count.
- Natural image height plus padding, separate image atlases, and a nested scroll
  handle already bound to the actual tree on a subsequent frame. Samples acquire
  no lease pins, change no binding/reservation and consume no pending request.
  Actual row admission/commit alone acquires and transfers the nested frame pin.
- Sample/build layout phase restrictions, sample prepaint rejection even after
  layout, and App/lease validation for nonbinding tracker descriptions. Foreign
  and stale handles reject with temporary resource cleanup.
- Sample failure, caught failure, zero-height sample rejection, visible callback
  failure and painted abort preserve prior measurement/offset/binding and pending
  index. Successful retry changes height from 20 to 15 and resolves that index
  against the new height at commit.
- Separate measurement/materialization with constrained intrinsic list height.
  Coupled intrinsic/flex siblings reject late measurement that changes an already
  materialized viewport; measuring first produces the correct 60/40 viewports.
- In the native Windows suite only, actual DirectWrite shaping determines the
  representative text height. Only the actual frame's atlas supplies text quads;
  the portable adapter deliberately skips this native-shaper case.

Existing ownership, frame, scrolling, image, text and input suites also run. No
interactive window/input injection, clipboard use or GPU presentation occurs.
Real IME, accessibility, live scrolling, broad correctness/performance and native
other-platform qualification remain unrun.

## Scope

Frame.measured_uniform_list admits a tracked container with an unresolved sample.
After initial viewport layout, @measured_uniform_rows runs the same builder once
for the selected sample in a temporary Tree and then for actual rows in the source
Frame. The sample wrapper gets the assigned content width and natural height.
Sample frames own separate staging resources, cannot prepaint, and inspect tracker
identity without taking binding ownership. Scope exit aborts/closes them.

A finite positive measured height passes existing extent/float-precision guards.
Source relayout incorporates it before range selection and queued scroll requests.
Measurement metadata publishes with the existing scroll snapshot on commit.
Separate @measure_uniform and @uniform_rows operations allow measuring coupled
lists before materialization. Fresh dimensions must remain compatible with the
planned ranges; unsupported dependencies fail atomically.

Builders can have explicit application side effects; there is no purity or general
rollback guarantee for those effects. Actual rows remain uniformly sized from one
sample, with the existing 64-node/4096-byte/16-level prototype budgets. Temporary
allocation/shaping cost has not been performance-qualified. Full Infer/Auto and
width modes, decorations, richer strategies, variable-height lists and complete
upstream facades remain.
