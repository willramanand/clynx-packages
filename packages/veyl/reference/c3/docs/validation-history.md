# Historical verification evidence

Prior milestone records are retained here to keep the active documentation small.
These are historical results on their recorded inputs, not current qualification.
Use [Windows closure](windows-feature-closure.md) for current work and remaining gates.


## validation-t4

### T4: direct C3 renderer — 2026-11-09

GPU descriptor construction, initialization, shaders/pipeline, resource upload,
surface acquisition, frame encoding/submission/presentation and cleanup now run
in C3. `native/bootstrap.c` was removed. `native/window.c` provides only Win32
window/input/handles/timing; generated C code provides independent verification
facts and has no GPU operations.

The public renderer owner and quad-slice API remain unchanged. Windows x64,
C3 0.8.5_1 and wgpu-native v29.0.1.1 remain the executed configuration.

`./tools/check.ps1` passes:

- Deterministic regeneration check against SHA256-pinned headers and the backend
  capability snapshot: 40 functions, 99 types, 30 INIT constructors.
- Negative regression: the generator rejects the declared/exported but
  unimplemented `wgpuInstanceWaitAny` stub.
- Native window/verification code compiled with `/W4 /WX`.
- 768 independent C/C3 size, alignment, field offset and enum comparisons.
- 194 independent C/C3 descriptor-default field comparisons.
- Existing ownership/scene checks and disposable-resource-copy rejection.
- Compile-time rejection of a device handle passed to buffer release.
- Real C3 renderer initialization and three presented GPU frames; zero GPU
  errors, exit 0.
- Ownership and ABI/default checks also pass with compiler safety disabled.
  The final binary is rebuilt with safety enabled.

Native computer-use review observed readable labels, increment 0→1, reset 1→0,
maximized rendering, restoration to original size and normal close through the
title-bar close button. No gpui-c3 process remained afterward.

The initial migration trial aborted when calling WaitAny. Header presence did
not establish backend implementation. Source inspection confirmed the aborting
stub and synchronous adapter/device callbacks returning NULL_FUTURE. The current
path verifies callback delivery before returning from initialization. Source
URLs/hashes and the excluded exports are in `tools/wgpu-capabilities.json`.

This is a renderer-sized raw binding migration. It does not establish complete
WebGPU bindings, GPUI/Kit compatibility, cross-platform support, Unicode/IME,
accessibility, benchmarks or a Rust-equivalent safety guarantee. The raw layer
does not encode C constness, slice lengths or ownership annotations. The public
wrapper supplies scoped lifetime conventions, typed faults and checked leases.

Driver calls, including native device polling/destruction, can still block. The
existing ten-second smoke-loop deadline is not a driver watchdog. Recoverable
surface loss/outdated acquisition gets at most three immediate retries; timeout
or occlusion skips the frame until another event. Broader recovery/scheduling
belongs with subsequent platform/invalidation work.


## validation-t7

### T7: checked entities and weak observation — 2026-11-09

Executed on Windows x64 with C3 0.8.5_1 and wgpu-native v29.0.1.1.

The counter now uses `gpui::App`, a typed store and scoped context updates. A
second typed entity displays notifications delivered by a weak observer. Rendering
still consumes the existing C3 quad scene; no renderer ABI or native dependency
was added. This completes the entity/context slice of T5, not all of T5.

`./tools/check.ps1` passes:

- Existing generated-binding drift/stub checks, 768 ABI facts and 194 defaults.
- Entity assignment versus explicit clone, scope pinning, weak expiry/reuse,
  copied-context expiry/reuse, zero handles and foreign app rejection.
- Shared reads, exclusive writes, readonly mutation rejection and guard cleanup
  after a regular fault; previously committed state/notifications remain.
- Wrong-thread guard branch (stored identity deliberately mismatched). This is
  not an OS worker-thread or thread-safety qualification.
- Copied app/store address checks, close-with-owners rejection.
- Coalesced deferred notifications, callback-generated next-flush work and
  subscriptions registered during delivery excluded from that batch.
- Recursive/in-scope flush rejection, self-cancellation, old subscription tokens
  after slot reuse, weak endpoint retirement and continued delivery after a fault.
- Notification saturation rejects the write before state/revision commit;
  subscription capacity is explicit, with cleanup after failed registration.
- Compile-time rejection of disposable entity state, disposable lease reads and
  cross-family GPU handle misuse.
- Existing ownership/scene checks; all runtime entity checks also pass with
  compiler safety disabled. Final binary rebuilt with safety enabled.
- Real renderer initialization and three presented frames, zero GPU errors.

Native computer-use review observed counter `0 → 1 → 2 → 0`, observer deliveries
`0 → 1 → 2 → 3`, and matching last-click values `0 → 1 → 2 → 0`. Escape exited;
the process logged 81 rendered frames and zero GPU errors. A subsequent window
inventory confirmed no demo window remained. Pointer movement itself invalidates
the prototype scene; the frame count is not a performance measurement.

The first automation click was rejected by the helper's screenshot-ID cache;
after a fresh observation, its supported window-relative coordinate API worked.
This was an automation-helper issue, not a demo failure.

App/store memory must outlive every token and remain stable on the UI thread.
Runtime checks cannot validate freed container pointers or protect arbitrary raw
pointer fields. Value-state construction rejects disposable types, rather than
pretending shallow copies own resources safely. Callbacks use typed function
pointers and weak endpoints. The prototype has fixed capacities and global
invalidation; it does not provide Rust lifetimes, automatic destructors, async
contexts, a GPUI window dependency graph, full element lifecycle, text shaping,
focus/IME, Kit controls or macOS/Linux adapters.


## validation-t8

### T8: keyed elements and checked phases — 2026-11-09

Executed on Windows x64, C3 0.8.5_1 and wgpu-native v29.0.1.1. This completes
the built-in element lifecycle/identity slice of T5. Broader layout and platform
work remain. No new runtime dependency or renderer ABI was added.

`./tools/check.ps1` passes:

- Existing generator/stub check, 768 ABI facts, 194 descriptor defaults and
  ownership/entity/scene checks; existing negative compile fixtures still reject
  disposable state reads/construction and cross-family GPU handles.
- Runtime phase order, one execution per phase, commit consuming the frame,
  nested-frame/active-close rejection, copied tree and stale frame/node checks.
- Shared caller formatting buffer copied as three exact independent labels;
  comparison against known scene output checks bytes, positions and quad count.
- Keyed sibling reorder, reparenting, omission/reappearance, retired identity and
  aborted unpublished-generation rejection.
- Press following its identity across reorder; matching action at the old position
  cannot steal a click. Cancellation, removal and action replacement reject
  activation; per-element counts remain associated with the key path.
- Fault/normal scope exit discard uncommitted work. Paint overflow cannot commit
  partial output. Later successful frames recover. Commit then tree close inside
  the macro body leaves deferred cleanup safe.
- Depth-first paint/hit order despite out-of-order subtree construction, bounded
  nodes/depth/text, duplicate keys, negative/nonfinite dimensions and nonfinite
  pointer rejection.
- Actual Win32 message-pump regression: queued down+up in one poll retains both
  edges, the next poll clears edges, and capture cancellation clears down without
  synthesizing release/activation. Compiled separately with `/W4 /WX` through
  `build.ps1 -CheckWindow`; the fixture is not linked into the app.
- All C3 runtime checks also pass with compiler safety disabled. The final binary
  is rebuilt with safety enabled. Three real GPU frames present, zero GPU errors.

Native computer-use review observed:

1. Repeated Increment clicks changed counter/local count to 2.
2. Swap moved Reset above Increment; Increment kept local count 2, Reset kept 0.
3. Clicking Increment at its new position changed counter/local count to 3.
4. Clicking moved Reset changed counter to 0 and Reset's local count to 1.
5. Dragging from Increment to outside its target did not activate or notify.
6. Swapping back preserved counts 3 and 1; observer deliveries reached 6.
7. Maximize expanded computed widths; restore preserved readable layout/state.
8. Escape exited. Log: 90 frames, zero GPU errors. Subsequent window inventory
   showed no demo window. Frame count is not a performance measurement.

The first smoke run found a C3 start:length slice used as start:end; neighbouring
label bytes were painted and exhausted the quad buffer. The three-label check
reproduced the fault before correction. A separate native regression reproduced
an older capture-order bug: ReleaseCapture synchronously cleared an unpolled press.
Finishing the normal release state before ReleaseCapture preserves the click.

This slice provides fixed-height columns, labels, simple rectangular hits and
primary pointer actions. It has bounded storage and app-wide invalidation, with
no clipping, scroll, flex/intrinsic layout, custom element trait, shaped text,
keyboard focus/IME, accessibility, ordered input queue, platform parity or
Rust-equivalent safety guarantee. Trees/apps must remain address-stable and outlive
their tokens. Quad slices expire on the next commit/close; epoch checks cannot
protect an escaped raw slice or freed container pointer.
Native poll snapshots still keep only final pointer coordinates and collapse
multiple click sequences; ordering/positions across a poll are not qualified.


## validation-t9

### T9: clipping and nested vertical scroll — 2026-11-09

Executed on Windows x64, C3 0.8.5_1 and wgpu-native v29.0.1.1. This completes
the T5 overflow slice. The GPU ABI, shader and quad-slice renderer interface remain
unchanged. The private native input snapshot grows from 32 to 44 bytes for wheel
delta/coordinates; C/C3 size/offset facts are checked before renderer startup.

`./tools/check.ps1` passes:

- Existing binding drift/stub, 768 ABI facts, 194 defaults, ownership/entity/element
  regressions and negative compile checks.
- Scoped nested clip intersection/restoration, including regular and fault exits;
  cropped geometry and flat-scene hit bounds match. Thousands of invisible quads
  do not consume capacity. Empty geometry still rejects invalid dimensions.
- Root/ancestor clipping of partial backgrounds and bitmap pixels; hidden children
  have no hits. Every emitted quad remains inside the applicable viewport/clip.
- Measured range, keyed offset retention, top/bottom signed residual, translated
  partial-row hit geometry, aborted shrink preserving state/output, committed
  shrink clamping and identity retirement resetting state.
- Nested inner-first routing, boundary residual to parents, routing outside inner
  viewports and fully clipped scroll regions being skipped.
- Consumed scroll cancels a held press. Stale geometry cannot activate a pointer
  or be queried/routed until the next successful frame. Active-frame scroll and
  nonfinite input reject explicitly.
- A large-offset regression reproduces float quantization reversing residual
  into an ancestor. Bounding charged input prevents the opposite-direction move.
- Actual Win32 message-pump checks preserve click/capture behavior and verify
  fractional/signed wheel accumulation, screen-to-client position and poll reset.
- All C3 checks pass with compiler safety disabled; the final binary is rebuilt
  with safety enabled. Three real GPU frames present with zero GPU errors.

The earlier paint-capacity fixture now uses a sufficiently wide viewport to keep
its geometry visible: correctly culled content should not overflow quad capacity.

Native computer-use review observed:

1. Initial list rows were clipped by the outer content viewport.
2. Wheel over the inner list moved rows while the outer heading stayed fixed.
3. Clicking visible row 3 updated selection and delivered one entity notification;
   rebuilding preserved the inner offset.
4. Wheel outside the list moved the outer panel.
5. A large inner wheel movement reached row 12, then bubbled residual into the
   outer panel. Logged accepted input 288 pixels, remaining 192.
6. Row 12 selected correctly and survived reverse scrolling. Reverse routing
   accepted -384 pixels and returned -96 at the top boundary.
7. Clicking the clipped area below the list did not change selection or notify.
8. Escape exited. Log: 80 frames, zero GPU errors. Subsequent window inventory
   showed no demo window. Frame count is not a performance measurement.

The native review preceded the final numeric rounding correction; its ordinary
scrolling behavior is unchanged and the final safe/unchecked suite includes that
correction. No broad platform, performance or accessibility qualification is claimed.

Current limitations: fixed-height columns, direct-child extents, float positions,
rectangular clips for solid/bitmap quads, app-wide invalidation and a fixed
48-pixel/detent demo sensitivity. No scrollbars, horizontal scrolling, inertia,
virtualization, transformed/rounded GPU masks, textured UV clipping, shaped text,
focus/IME or platform parity. Wheel/primary input still uses coalesced snapshots;
multiple targets/edge positions within a poll are not ordered. Container lifetime
and borrowed-quad preconditions remain as documented in the API design.


## validation-t10

### T10: ordered input and keyed focus — 2026-11-09

Executed on Windows x64 with C3 0.8.5_1 and wgpu-native v29.0.1.1. This completes
the recorded T5 input/focus slice, not the entire T5 port. The GPU binding, shader
and quad submission boundary remain unchanged. Public input is now typed C3
values; the private native queue has 128 records, each 36 bytes, in a 4644-byte
snapshot. Thirty-six C/C3 layout and constant facts verify the boundary.

`./tools/check.ps1` passes:

- All existing ownership/entity/element/scroll checks, generated drift/stub
  regression, 768 GPU ABI facts, 194 defaults and negative compile fixtures.
- Real Win32 message-pump checks for multiple clicks and moves in one poll, each
  press/release position, no synthetic cancel during normal release, capture
  cancellation, individual fractional/signed wheel positions, key repeat flags,
  focus/resize order, queue draining and latched overflow.
- Native normalization rejects invalid later packets, key/modifier ranges, count
  overflow and nonfinite batch headers. Overflow rejects publication of a partial
  typed batch. Public batch slice length remains checked.
- Forward/reverse/wrapped visible Tab order, ignored Tab repeat, keyed focus and
  held activation across reorder, Enter/Space release activation exactly once,
  orphan keyup rejection, Control shortcut rejection, focus-change/blur/refocus
  cancellation, action replacement, disabled/nonfocusable/removed/clipped targets
  and stale identity reuse.
- Aborted frames preserve committed focus. Focus outlines remain in the target's
  clip. A one-target Tab wrap cancels a hold. Disable/re-enable cannot resurrect
  a pointer press from before the disabled frame.
- Ordered dispatch uses each edge's position and sees rebuilt geometry before a
  later event. Capture cancellation and resize cannot fabricate an activation.
- All C3 checks pass with compiler safety disabled. Final binary rebuilt with
  safety enabled; native C uses `/W4 /WX`. Three real GPU frames, zero GPU errors.

Native computer-use review observed:

1. Tab outlined Increment; Enter incremented to 1 and delivered one notification.
2. Tab outlined Reset; Space reset to 0 and advanced its local count.
3. Shift+Tab returned to Increment; a repeated pointer click produced two actions.
4. Pointer activation of Swap changed order and focused Swap. Shift+Tab then
   selected Increment in its new position; Space incremented again.
5. Pointer selection focused row 1. Wheel scrolling fully clipped it and removed
   its focus outline. Tab restarted at the first visible control in the new order.
6. Enter activated that Reset. Observer deliveries reached 8; button local counts
   were Increment 4 and Reset 2.
7. Escape closed normally. Log: 154 frames, zero GPU errors. Subsequent window
   inventory showed no demo window. Frame count is not a performance measurement.

Native review preceded the final disable/re-enable eligibility correction; the
final safe/unchecked checks exercise that guard. The one-target Tab bug and missing
finite-header guard are recorded in SPEC.md alongside the pointer eligibility fix.

The queue's capacity is an explicit limit, not a demonstrated throughput budget.
Overflow stops dispatch and requires window recreation; there is no loss-tolerant
recovery API. Each dirty event can trigger a CPU rebuild; no performance claim is
made. Four keys, primary pointer and vertical wheel input are supported. Full key
mapping, text/IME, key-binding contexts/propagation, custom tab indices, automatic
scroll-to-focus, modal focus, accessibility and cross-platform adapters remain.
Tree/container lifetime and borrowed-slice requirements still apply; there are no
compiler-enforced borrows, automatic destructors or cross-thread ownership claims.


## validation-t11

### T11 layout validation

Executed on Windows x64, 2026-11-09, pinned C3 v0.8.5_1 and wgpu-native v29.0.1.1.

- `tools/check.ps1`: passed with the installed Python 3.13.4 directory prepended
  to this process's PATH; the default Windows Store Python shortcut cannot launch
  in this environment. No global setting changed.
- Generated-source drift check and backend generator regression passed.
- Native ordered-input regression passed.
- Safe and `--safe=no` ownership/entity/element/scroll/input/focus/layout checks
  passed, including compile-time resource-copy and cross-family GPU rejection.
- Layout checks cover nested content measurement, both axes, percentage sizing,
  intrinsic percentage contribution, constrained weighted growth with residual
  redistribution, alignment/justification, fixed overflow, row vertical scroll,
  shared clipping, invalid/reversed/zero constraints and failed-layout rollback.
- Real native GPU smoke: three presented frames, zero GPU errors.
- Native visual review: add/reset row rendered; clicking add changed state and
  observer output; swapping controls preserved the add control's local count and
  moved both controls to their new row positions. Escape closed the demo.

No claim of full flexbox/Taffy parity, broad platform coverage, performance,
text shaping, IME or accessibility qualification. Those remain deferred.


## validation-t12

### T12 text validation

Executed on Windows x64, 2026-11-09 with pinned C3/wgpu-native and Windows SDK
10.0.26100.0. Visual review remains pending user computer availability.

- DirectWrite SDK method slots generated from the hash-pinned header.
- Normal optimized build and `--check` passed after the DirectWrite switch.
- Text checks: 18 independent SDK facts; COM callback query identity; strict UTF8
  rejection; Latin, Greek, Arabic, Hebrew, CJK and supplementary scalar input;
  actual grayscale coverage; exact text/size cache keys; repeated COM resource
  balance on successful and oversized-run exits; measured element height;
  whole-line atlas quad; geometric/UV cropping; aborted-frame atlas preservation;
  rejection of missing pixels and invalid GPU UVs.
- Real DirectWrite demo GPU smoke: three presented frames, zero reported GPU errors.
- Existing ownership/entity/element/scroll/input/focus/layout/ABI checks passed.
- Expanded GPU subset: 911 ABI facts and 264 independently checked defaults.
- DirectWrite `build.ps1 -Unchecked` and `--check` passed, including all text
  cleanup/atlas regressions; the final executable was rebuilt with checks enabled.

No visual correctness, full script/font coverage, color-emoji, ClearType/gamma,
editing, IME, accessibility, performance or cross-platform qualification claimed.


## validation-t13

### T13 architecture validation

Executed on Windows x64, 2026-11-09. No mouse/keyboard automation or interactive
application review was performed after the user reserved computer use.

- `tools/check.ps1 -Headless` passed: generated-source drift, five tooling/
  architecture tests, separate application/check builds, focused runtime checks,
  intended compile-fail diagnostics, unchecked repeat, final checked rebuild.
- Architecture tests reject OS/raw ABI imports in common core/UI/input/text and
  primitive code, verify source groups exclude other backends and entrypoints,
  and execute macOS/Linux/unknown-target rejection before native compilation.
- `tools/check-portable.ps1` and `-Unchecked` passed: ownership, entities, phases,
  copied text, keyed identity, clipping, scrolling, keyboard focus, layout and
  Unicode scalar regressions with a test-only backend. No Windows window adapter,
  DirectWrite or wgpu library was linked into this executable.
- Windows normalization and DirectWrite regressions passed through the new
  platform-selected test group. The application builds without its test entrypoint
  or independent SDK/ABI verification objects.
- Source-derived wgpu and DirectWrite output remained reproducible after relocation.

Native window/input execution and GPU smoke were intentionally skipped during
this reorganization. The last DirectWrite GPU smoke before the file move rendered
three frames with zero GPU errors (T12). Post-reorganization visual/native smoke
review remains pending computer availability. No macOS/Linux execution or broad
platform/IME/accessibility/performance qualification claimed.


## validation-t14

### T14 editing-model validation

Windows host, 2026-11-09. No UI interaction is needed for these model checks.

Portable checks exercise copied UTF8 storage, byte-boundary selection rejection,
directional selection extension, complete scalar deletion, alias-safe insertion,
independent value copies, transactional malformed/capacity/revision errors,
no-op revision behavior, bounded undo/redo, selection restoration, monotonic undo
revisions, redo-branch replacement, divergence rejection and forged-count guards.

Single-line admission is shared by labels and editing buffers. Regressions reject
ASCII controls, Unicode NEL and LS/PS, malformed/overlong encodings, surrogates and
out-of-range scalars. The portable core/UI build has no native backend linkage.

`tools/check.ps1 -Headless` passed with safe/unchecked runtime checks, all three
compile-fail fixtures, five tooling/architecture checks and generated-source/ABI
verification. Portable checks passed with compiler checks enabled and disabled.
The final application/check executables were rebuilt with compiler checks enabled.
Native
text entry, widget caret/selection rendering, clipboard, grapheme/bidi editing,
IME, visual review and broad qualification remain unimplemented or unverified.


## validation-t15

### T15 text-input validation

Headless work on Windows x64, 2026-11-09. No mouse/keyboard automation used.

The native value-only decoder check passed for ordinary units, surrogate pairs,
malformed replacement, explicit reset boundaries and UTF32 scalar validation.
The live-window message-pump regression was extended for `WM_CHAR`, supplementary
scalars, `WM_UNICHAR` and focus-reset behavior, and compiled with warnings as errors.
It has not been executed since the user reserved the computer.

Portable checks cover scalar UTF8 encoding, invalid/undersized output rejection,
explicit inactive dispatch, insertion through history, complete scalar deletion,
mapped Ctrl+A/Z/Shift+Z, selection extension, malformed event rejection and
text/navigation not activating ordinary buttons. Native normalization checks
include text/edit-key order and surrogate rejection. Forty-seven C/C3 facts check
the expanded packet/batch/constants.

`tools/check.ps1 -Headless` passed safe/unchecked regressions, all compile-fail
fixtures, generated-source/ABI checks and tooling/architecture checks. The portable
checks passed in both compiler safety modes. Final executables were rebuilt with
compiler checks enabled. No live-window check or GPU smoke ran during this increment.
Native live input, text-field widget/caret/selection rendering, clipboard, IME,
grapheme/bidi behavior and visual qualification remain pending or unimplemented.


## validation-t16

### T16 text-geometry validation

Headless Windows x64, 2026-11-09.

Focused checks passed for actual DirectWrite caret positions, caret-to-hit byte
round trip, supplementary scalar positions, rejection inside UTF8 encoding,
bounded mixed-bidi selection geometry, collapsed/reversed selection, empty-line
caret height and zero tracked COM references after all query scopes. Twenty-two
independent SDK facts check the expanded private ABI. Generated method slots
include DirectWrite's three hit-testing methods.

Portable Unicode regressions check both offset-conversion directions, end/empty
positions and rejection inside UTF8 and UTF16 surrogate pairs. These pure functions
do not depend on a native text library.

`tools/check.ps1 -Headless` and portable checks in both compiler safety modes
passed. This includes generated sources, five tooling/architecture regressions,
native decoder/ABI normalization and intended compile-fail diagnostics. The final
application/check executables were rebuilt with checks enabled.
No UI automation, native message-pump execution or GPU smoke is included.
Widget integration, caret/selection visual review, grapheme/bidi navigation and
IME remain follow-up work.


## validation-t17

### T17 editable-element validation

Headless Windows x64, 2026-11-09. Interactive typing, visual review and post-move
GPU smoke remain pending user computer availability.

The application builds with a typed editor entity, explicit heap store/controller,
ordered-event dispatch and staged controller/entity publication. Component checks
cover focused text action, Space not activating a button, model insertion,
stale-text rejection until rebuild, click caret, captured drag selection, clipped
highlight, aborted committed-hit-source preservation, blur/disable cancellation,
empty-line visible caret and invalid description selection rejection.

Long-line checks use the full 2048-byte editor capacity, retain caret reveal, and
map hits near the end of the scrolled text. A 5000-pixel field uses several bounded
atlas tiles without duplicating cached text bytes. CPU quad checks reject adjacent
tile overlap and validate the entire scene's UV/pixel requirements. An aborted
shrink preserves committed horizontal hit offsets.

`tools/check.ps1 -Headless` passed safe/unchecked Windows checks, generated-source
and ABI checks, native decoder checks, all compile-fail fixtures and five tooling/
architecture regressions. Portable core/UI checks passed in both compiler safety
modes. Final executables were rebuilt with compiler checks enabled.

These checks verify CPU geometry and native DirectWrite calls; they are not visual
or GPU sampling evidence. Clipboard was added in T18; caret blinking, grapheme/bidi movement, multiline/IME,
accessibility and broad performance/platform qualification remain open.


## validation-t18

### T18 clipboard validation

Headless Windows x64, 2026-11-09. The user's real clipboard was neither read nor
changed. No UI automation was used.

Portable model tests inject a fake service: exact multibyte selection copying,
cut and undo, failed-copy preserving text/history, failed-read preservation,
strict single-line paste, service thread validation and empty-selection no-op.
The editable-field test verifies active Ctrl+C routing and inactive shortcuts
never invoking the service.

Windows adapter tests replace every clipboard/global-memory operation with a
fake OS table; only the system's value-only Unicode conversion functions are
used. They verify one successful ownership transfer, borrowed read not freeing
system memory, balanced clipboard/lock scopes for missing-window/open/allocation/
lock/empty/set/conversion failures, unchanged output on read/conversion failure,
and rejection of malformed/unterminated UTF16. Eight independent SDK facts check
constants and native widths.

`tools/check.ps1 -Headless` passed with compiler checks enabled and disabled,
including fake-service/fake-OS clipboard checks, eight SDK clipboard facts,
50 input ABI/constant facts, generated-source checks, five tooling/architecture
checks and all compile-fail fixtures. Portable checks passed in both safety modes;
final application/check executables were rebuilt with compiler checks enabled.
Real clipboard copy/cut/paste, interoperability, live keyboard review, IME and
broader platform/performance qualification remain pending or unimplemented.


## validation-t19

### T19 grapheme-editing validation

Headless Windows host, 2026-11-09. Unicode 17.0.0, UAX #29 revision 47 pinned.

The original C3 extended-grapheme implementation passed all 766 official
GraphemeBreakTest cases. Tables are generated from 1386 grapheme, 473 Indic and
156 extended-pictographic property intervals. Source hashes and license are
retained; generation/checking needs no network after explicit setup.

Editing checks cover combining-accent selection rejection, whole-cluster movement
and deletion, emoji families, flag parity, Indic conjuncts, snapping native scalar
hits, insertion merging with a trailing mark or between emoji, and undo restoring
the pre-merge boundary. Field checks exercise navigation across an accent cluster
and a joined family. Existing aliasing, transactional failure, history, clipboard
mock and lifetime checks remain active.

`tools/check.ps1 -Headless` passed safe and unchecked Windows builds, focused
runtime/ABI/default/compile-fail checks, offline generator verification and five
architecture tests. The final Windows application/check executables were rebuilt
with safety checks enabled. `tools/check-portable.ps1` passed both normal and
`-Unchecked` configurations without Windows/DirectWrite/wgpu native linkage.
No UI/clipboard interaction, live IME, GPU smoke, visual bidi navigation, word
tailoring, font coverage or broader platform/performance qualification claimed.


## validation-t20

### T20 portable composition-model validation

Windows host, 2026-11-09. This increment implements only the portable value model
for in-progress text composition. It does not enable a native input method.

The focused checks exercise Japanese preedit updates over a reversed selection,
independent presentation data, cancellation without text/history changes, a final
result different from preedit, one-step undo/redo, copied sessions, borrowed input
aliasing, scalar cursors inside graphemes, malformed/multiline text rejection,
full-capacity replacement, exhausted revisions and stale text/selection/revision
or history. Finalization also exercises grapheme merging and an explicit empty
result, which is distinct from cancellation. An embedded captured buffer cannot
be passed as the live model.

`tools/check-portable.ps1` passed normal and `-Unchecked` configurations without
Windows/DirectWrite/wgpu native linkage. `tools/check.ps1 -Headless` passed normal
and unchecked Windows runtime/ABI/default/compile-fail checks, native scalar
decoder checks, offline generator verification and five architecture tests. Final
Windows application/check executables were rebuilt with safety checks enabled.

No native IME messages, preedit widget presentation, candidate positioning, real
IME use, live windows, clipboard interaction or broader platform qualification
was exercised or is claimed complete by this increment.


## validation-t21

### T21 owned composition transport

Windows host, 2026-11-09. Composition lifecycle events own up to 2048 UTF8 bytes
per update/result. Scalar-boundary byte cursors are checked before publication.
Input queues are now explicitly allocated; copied events retain their own bytes.

The private Win32 adapter handles IMM composition lifecycle and copies a result
before any following preedit from the same message. It queries and releases the
input context within one scope, checks exact byte counts, rejects malformed
surrogates/cursors and bounds conversion output. Result messages are consumed to
avoid default duplicate WM_CHAR delivery. The composition window is drawn by the
application; field presentation integration follows this transport increment.

Fake-IMM checks exercise result/update order, UTF16-to-UTF8 conversion, every query
failure/size mismatch, cursor inside a surrogate pair, conversion capacity and
one release after successful acquisition even on failure. No real input context
is acquired by those checks. C/C3 normalization tests check owned copying and
whole-batch preservation after an invalid later packet. The native ABI now has
58 independently compared layout/constant facts, a 2100-byte raw event and a
268836-byte raw batch.

`tools/check.ps1 -Headless` passed safe and unchecked focused Windows runtime,
ABI/default/compile-fail checks, offline generators and architecture checks; final
executables rebuilt safe. Portable safe checks passed. Live window/message-pump,
real IME, visual preedit/candidate behavior and broad IME qualification remain
pending. The live-window regression was compiled only.

References:
[IMM byte counts](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immgetcompositionstringw),
[composition messages](https://learn.microsoft.com/en-us/windows/win32/intl/wm-ime-composition),
[composition-window suppression](https://learn.microsoft.com/en-us/windows/win32/intl/wm-ime-setcontext).


## validation-t22

### T22 composing field/controller

Windows host, 2026-11-09. The controller binds explicit composition start to the
eligible keyed field. Provisional updates use copied presentation text, a scalar
caret/selection and a clipped underline; the committed model/history remain
unchanged. Final text is one history edit. A following preedit may begin another
edit within the same native lifecycle. The demo stages the controller/session and
buffer together before entity admission.

Focused DirectWrite/tree checks cover provisional painting/clip, scalar caret
inside a grapheme, aborted-frame preservation and stale display rejection, final
undo restoring a directional selection, result followed by new preedit, edit-key
ownership, malformed updates, hit mapping on cancellation, blur, resize, Escape,
one-target Tab wrap and rejection of late results. The focused checks
also verify that a retired field generation cannot transfer composition authority
to its replacement. An entity-admission-capacity regression stages final text and
history, rejects publication, and confirms the original session/model/history
remain unchanged. Native message-loop checks
add start/end isolation, suppression of provisional WM_CHAR and stale result
messages, and Escape cancellation without a close command. Those lifecycle
checks do not acquire a real IMM context; query/cleanup uses the T21 fake table.

`tools/check.ps1` passed focused safe/unchecked checks, native queue checks and a
three-presented-frame GPU smoke with zero reported GPU errors. Portable safe and
unchecked checks also passed. The updated native lifecycle regression was rebuilt
and rerun successfully after its final additions. Final application/check builds
have safety enabled.

With computer control available, live app review observed DirectWrite text,
click caret placement, select-all/drag highlighting, physical-key typing, undo,
End movement and deletion of the existing emoji. The command-launched review app
exited normally after 161 frames with zero reported GPU errors. Both review
windows were closed. The literal Unicode typing helper produced no visible edit,
so that path is not counted as passed; Unicode decoding/model coverage is from
the executed packet and conformance checks. A scroll-helper attempt also produced
no visible motion and adds no new scrolling evidence.

Real IME preedit/candidate interaction, native candidate positioning, clause
attributes, reconversion, broad language/font coverage, TSF, accessibility and
broader platform/performance qualification remain open. Real clipboard data was
not read or changed by application tests.


## validation-t23

### T23 native IME focus/candidate integration

Windows host, 2026-11-09. A typed text-input settings value carries the focused
field's exact keyed identity, a clipped client caret rectangle and composition
state. The renderer validates its owner/thread and forwards values through the
private selected window adapter. Native handles and IMM structures stay private.
Settings use committed text/selection/scroll geometry; aborted frames cannot
replace the candidate anchor. An unfocused window or absent visible caret returns
the disabled zero-target value.

Windows cancels composition before reassociating a changed/disabled target and
blocks reentrant composition starts during cancellation. It restores the window's
default context for enabled text input, disables association elsewhere and places
the first candidate list using a rounded CFS_EXCLUDE caret region. Association
failures can retry on a subsequent settings call. Missing context or candidate
support returns unavailable while ordinary keyboard editing continues.

Fake-IMM checks cover cancellation, enable/disable flags, candidate exclusion
rounding, acquisition/release balance on success and every failure, unavailable
context, failed association and nonfinite/out-of-range rejection before native
conversion. Shared typed-value checks cover malformed/disabled target settings.
Field checks cover exact identity, provisional clipping, blur disable and aborted
anchor preservation. Native/C3 input/settings ABI comparisons now cover 64 facts.

`tools/check.ps1` passed safe/unchecked focused checks, native message-loop tests,
offline generation/architecture checks and three GPU-presented frames with zero
reported GPU errors. Portable safe and unchecked checks passed without native
linkage. Final executables were rebuilt with safety enabled. A live app review
then exercised field focus, physical-key insertion, Tab/Shift+Tab transitions and
undo while the settings/association adapter ran; the review window closed normally.
That review does not establish actual candidate availability or language behavior.

Real language-specific composition/candidate interaction, multiple
candidate lists, clause attributes, TSF/reconversion, high-DPI behavior,
accessibility and broad IME/platform/performance qualification remain open.

References: [candidate positioning](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immsetcandidatewindow),
[exclusion coordinates](https://learn.microsoft.com/en-us/windows/win32/api/imm/ns-imm-candidateform),
[default association](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immassociatecontextex),
[composition cancellation](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immnotifyime).


## validation-t24

### T24 linear color and explicit sRGB output

Windows host, 2026-11-09. Live review exposed a washed-out palette: encoded sRGB
bytes were passed as linear shader intensities and encoded again by the sRGB
surface. Shared `render::color::Linear` values now hold linear RGB and unencoded
alpha. `ui::rgb` decodes packed sRGB once. The renderer selects a supported BGRA/RGBA
sRGB surface explicitly, preserving driver preference among compatible formats,
and rejects an incompatible list. The grayscale text atlas stays R8 linear coverage.
The clear background also uses the shared conversion.

Checks cover black/white, a known middle-gray intensity, both sides of the sRGB
breakpoint and independent channels; all 256 gray bytes round-trip monotonically
through the output transfer. Native format-selection tests cover a non-sRGB first
preference, either supported sRGB format and rejection without one. A legacy
focus-outline check used encoded-channel thresholds; it now compares its semantic
focus color, while independent transfer anchors/ramp check the conversion itself.

`tools/check.ps1` passed safe/unchecked focused checks, native input regression,
generators/architecture checks and three presented GPU frames with zero reported
GPU errors. Portable safe/unchecked checks passed without native linkage. The
expanded architecture source scan was rerun separately: five tests passed. Final
executables were rebuilt safe.

Live review observed the corrected dark palette, normal text and hover contrast,
the Latin/accented, Greek, Hebrew, Arabic, CJK and emoji label, outer scrolling and
nested list scrolling with clipping. The review window was closed afterward.
This is visual review plus focused checks, not pixel readback, colorimeter,
wide-gamut/HDR, broad font/language, high-DPI or platform qualification. Real IME
and clipboard review remain separate.

Reference: [wgpu texture-format transfer semantics](https://docs.rs/wgpu/latest/wgpu/enum.TextureFormat.html).


## validation-t25

### T25 broader named keyboard transport

Windows host, 2026-11-09. Portable named keys now include A-Z, digits, F1-F24,
arrows/page/insert navigation and lock/print/pause keys: 80 nonzero named values.
`src/input/keys.c3` centralizes enum/modifier admission. Super is a copied modifier
bit; Super-modified key events cannot invoke existing editor commands, clipboard
shortcuts or button activation. Unicode scalar/composition delivery remains
separate from named keys, including AltGr text delivered by the OS.

The private Windows adapter maps SDK virtual keys, handles system-key down/up and
their Alt context bit, preserves repeat and passes standard system close/menu
keys to the default procedure. Broader raw keys are checked before enum conversion.
C/C3 input verification now compares 129 independent layout/constant facts.

Focused checks cover every admitted key, all 16 modifier combinations, unknown
modifier/raw-key rejection, named-key/text isolation and Super command isolation.
Pure native checks cover letter/digit/function/navigation mapping, unsupported
native keys and Unicode decoding. Native window tests cover ordered B/digit/F24
packets, Alt+Q down/up and a real default-procedure Alt+F4 close in a separate
test window. Existing ownership, focus, composition, clipping and overflow checks
remain active. Two mechanical integration failures were recorded: an invalid C3
enum constant in a negative test and C arrow/event constant-name collisions.

`tools/check.ps1` passed safe/unchecked focused checks, native message checks,
generators/architecture checks and three presented GPU frames with zero reported
GPU errors. Portable safe/unchecked checks passed without native linkage. The
final native Alt+F4 regression was rebuilt/rerun separately; final application/check
executables are safe builds.

No Windows/Super system shortcut was injected during UI automation. International
layout-specific punctuation, distinct numpad/scancodes, remaining IME/media keys,
full bindings/contexts/action propagation and broad physical-keyboard/OS coverage
remain follow-up work.

References: [virtual keys](https://learn.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes),
[system-key context/repeat bits](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-syskeydown).


## validation-t26

### T26 committed action routing

Windows host, 2026-11-09. Elements now declare bounded value action listeners for
capture/bubble phases. Listener records publish with keyed identities, hit data
and painted output at frame commit. `action_route` captures the focused or explicit
origin, then `next_action` delivers root-to-origin capture followed by
origin-to-root bubble. Capture continues by default; bubble requires explicit
`propagate`. `stop` cannot be reversed by `propagate`.

Routes carry the tree, committed epoch and live origin/handler generations.
Committed rebuilds reject old routes even if keys survive; aborted frames leave
routes/listeners valid. A focus change alone does not redirect an in-flight route;
a newly created route uses the new origin. Every step checks the tree/thread,
phase/epoch, bounds, ancestry and registered action before returning copied values.
The application handles delivery through its own typed state/context operations;
the router retains no raw callback state. Route copies have independent cursors
and do not enforce exactly-once invocation. Earlier application writes remain if
a later step fails. Disabled listener nodes are skipped; this does not introduce
an inherited subtree-disable policy.

Focused checks cover six-phase ancestor order, default and explicit propagation,
root/programmatic dispatch, unhandled/zero actions, focus snapshot behavior,
reordering, aborted/failed listener publication, committed stale routes, disabled
nodes, forged sibling/count/cursor values, active-frame rejection, duplicate and
over-capacity listeners, foreign/closed trees, retired generations and the full
16-level/32-delivery path.

`tools/check.ps1` passed safe/unchecked focused checks, generators/architecture,
native input and three presented GPU frames with zero reported GPU errors.
Portable safe/unchecked checks passed without native linkage. Final executables
were rebuilt safe. Live demo review observed click increment, Enter increment,
keyed button swapping and increment at the moved button, with retained activation
counts and observer updates. The review window was closed afterward.

This adapts capture/bubble/default-stop semantics from pinned GPUI `window.rs`
without copying Rust source. Global callback erasure, typed action payloads,
contextual key bindings/chords and full upstream dispatch compatibility remain
follow-up work. See [port references](port-map.md#t26-action-reference).


## validation-t27

### T27 contextual command bindings

Windows host, 2026-11-09. A copied bounded key map stores exact named strokes,
context IDs, shared `gpui::action::Id` command values and repeat policy. Public
registration replaces an existing stroke/context atomically and advances a checked
revision; removal/clear follow the same rule. `ui::Action` aliases that portable
identity. Maps retain no callbacks, text slices or native state.

Element context tags publish with committed action nodes. Matching chooses the
nearest active ancestor tag before global fallback. A consumed binding cancels
held pointer/key activation; the application clears its text controller's drag
state too. Key-match handoff revalidates the tree, committed epoch, focused origin,
map revision/current command and context before producing an action route. Blur,
composition and stale layout prevent command delivery. The caller supplies current
composition eligibility to both admission and handoff.

The tree dispatcher conservatively leaves printable strokes and AltGr-like
combinations to text entry until native key/text correlation is implemented. It
admits nontext command keys and Control+Latin-letter commands. Maps can store
broader named strokes for future/custom consumers, but this increment does not
claim safe arbitrary printable-key interception, chords or a context-expression
DSL. Programmatic bound commands do not synthesize button activation counts.

Focused checks cover value-copy independence, scope precedence/fallback, exact
modifiers, replacement/no-op versions, repeat policy, removal/clear, full-capacity
replacement and failure rollback, exhausted revisions, forged map values,
committed/aborted context publication, stale frame/focus/map handoff, composition/
blur/layout gates, conservative text handling and cancellation of held activation.
A negative test incorrectly invoked a reference receiver with null; C3 checked
builds enforce that precondition before the body. The nullable tree adapter now
provides the tested explicit rejection before invoking value methods (B62).

`tools/check.ps1` passed safe/unchecked focused checks, native input, generators/
architecture and three presented GPU frames with zero reported GPU errors.
Portable safe/unchecked checks passed without native linkage. Final executables
were rebuilt safe. Live review observed Ctrl+I application command, root F5 reset,
editor F5 override, ancestor shortcut fallback while editing, ordinary typing and
undo. The review window was closed afterward.

This is an original bounded C3 design using the earlier pinned GPUI dispatch-path
reference as architectural context. It does not reproduce GPUI's complete keymap
predicate/chord/replay or action-payload APIs. Full key/text correlation, chords,
layout-specific keys and broader keyboard/IME qualification remain open.


## validation-t28

### T28 opt-in flex shrinking

Windows host, 2026-11-09. Row/column children may explicitly opt in with
`shrink(weight)`. Deficit distribution scales finite nonnegative weights by the
already-resolved main-axis bases. Minimum/zero floors freeze constrained items and
redistribute the remaining deficit. Gaps and nonshrinking items retain their size;
unresolved deficit remains overflow. Default shrink weight is zero, preserving
existing fixed-size behavior. Positive growth was moved without changing its
policy into a shared main-axis helper.

Focused geometry checks cover equal/scaled/unequal weights, minimum freezing,
fixed-size preservation, zero floors, gap overflow, percentage and measured-content
bases, row/column axes, large finite weights, post-shrink scroll range and failed
descriptor/paint/scroll publication. Negative/nonfinite weights reject before
distribution. Existing layout/grow/clip/identity/ownership checks remain active.

`tools/check.ps1` passed safe/unchecked focused checks, native input, generators/
architecture checks and three presented GPU frames with zero reported GPU errors.
Portable safe/unchecked checks passed without native linkage. Final executables
were rebuilt safe. Demo controls now use bounded pixel bases with grow/shrink and
clipped labels. A live window was narrowed through its standard Size control;
both buttons remained arranged within the smaller row and clicking Add updated
the counter/observer. The review window closed afterward.

This is an explicit resolved-basis distribution contract, not complete CSS/Taffy
flexbox behavior. Wrapping, automatic intrinsic minimums, text wrapping, margins,
positioning/grid and broad layout/platform/performance qualification remain open.


## validation-t30

### T30: bounded row/column wrapping

Executed on Windows x64, 2026-11-09.

- `tools/check-portable.ps1` and `-Unchecked`: shared core/UI checks pass,
  including new row/column wrap regressions without native backend linkage.
- `tools/check.ps1`: offline generators, five Python tool tests, native ordered
  input regression, focused safe/unchecked suites, compile-time rejection
  fixtures and three presented GPU frames with zero reported GPU errors pass.
  Final application/check binaries are rebuilt with safety enabled.
- Live demo: wide buttons initially share a row; narrowing the native window
  puts each button on a line and moves following content down. Add changes the
  counter, swapping preserves its local count, and Add works in its new line.
  Maximizing restores the horizontal row with count/focus retained. Native
  Alt+F4 closes the reviewed instance; absence from the window list confirmed.

The implementation resolves bases and creates stable sibling-order lines before
per-line grow/shrink/justify. Oversized items own a line. Alignment applies within
each natural cross extent; line gaps are explicit and fixed. Root viewport size
remains authoritative. A wrapping container with content cross size measures
from its assigned main dimension, including remeasurement after main-axis flex.
Intrinsic cross percentages contribute zero; final child percentages use the
assigned box and may overflow. Single-line containers preserve prior behavior.

Checks cover exact fit, oversized/shrinking children, independent last-line grow
and justification, cross stretch/alignment, row auto-height and column auto-width,
padding/gaps, percentages, nested wrapper reflow, maximum sibling lines in a zero
viewport, nonrepresentable geometry, scroll/hit/paint clipping, retained identity
and failed-frame rollback. Runtime validation is retained in optimized builds.

Limits: no reverse wrapping, align-content, per-item alignment, grid, margins,
positioning or full Taffy/CSS sizing. Responsive intrinsic size does not yet
propagate through arbitrary intervening nonwrapping content containers in T30;
T31 adds bounded responsive reconciliation for that case. This is
an original bounded C3 engine increment, not upstream layout parity. Broad
platform/performance/IME/accessibility qualification remains deferred.


## validation-t31

### T31: responsive intrinsic size propagation

Executed on Windows x64, 2026-11-09.

`tools/check-portable.ps1` in checked and unchecked configurations passes the
shared checks. New regressions cover wrapped heights through nonwrapping content
columns, wrapped widths through nonwrapping rows, narrow/wide/narrow rebuilds,
twelve intervening ancestors, final committed paint/hit positions and root scroll
range. A grow/percentage case checks that allocated space does not become an
intrinsic content contribution.

`tools/check.ps1` passes generators, tooling, native ordered input, focused
safe/unchecked suites, ownership compile-fail checks and three presented GPU
frames with zero reported GPU errors. Final native binaries use checked mode.

The layout pass reconciles natural sizes after assigned-main wrapper measurement,
then recomputes geometry until intrinsic values stabilize. It reuses prepared
text runs, preserves the zero intrinsic percentage policy, and keeps all interim
geometry in staging. At most the fixed node limit of attempts runs; an unresolved
dependency returns `LAYOUT_UNSTABLE` without publishing. The nonconvergence branch
is an explicit guard, not a claim of complete CSS cyclic-sizing support or broad
performance qualification. Existing failed-layout/abort regressions also pass.

This closes T30's intervening-content-ancestor limitation for the checked cases.
Reverse flow, per-item alignment, positioning, margins/grid and wider layout
parity remain open. No new OS/IME/accessibility qualification is claimed.


## validation-t32

### T32: rounded fills and inward borders

Executed on Windows x64, 2026-11-09.

`tools/check-portable.ps1` and `-Unchecked` pass focused shape admission/geometry
checks and the shared suite. `tools/check.ps1` passes offline generation, Python
tool checks, native ordered input, safe/unchecked suites, compile-fail checks and
three presented GPU frames with zero reported GPU errors. Final binaries use
checked mode. Five float4 instance attributes are protected by C3 compile-time
size/offset checks and the executed shader pipeline.

New scene/element checks cover cropped original shape coordinates, clamped
radius/stroke, unchanged linear alpha and subpixel stroke values, invalid forged
descriptors, empty geometry/capacity, clipped rounded focus and failed-frame
rollback. GPU shader coverage subtracts the inset shape from the outer shape
for borders; it multiplies the resulting coverage into the existing linear alpha.

Live review: rounded field/buttons, thin borders and curved focus outlines are
visible. Mouse Add, Tab then Enter Reset, outer/inner scrolling and selecting
row 2 work. Partially clipped list rows retain the original curve. Alt+F4 closes
the reviewed instance and absence from the window list is confirmed.

Scope: one uniform radius and one inward border color/width per box. Radius and
stroke clamp to half the smaller original dimension. Paint cropping retains the
original shape. Pointer hits and child content clips remain rectangular.
Per-corner radii, rounded child masks, asymmetric borders, shadows, gradients and
images/paths remain open. No pixel-readback/golden AA test or broad rendering,
performance/platform/IME/accessibility qualification is claimed.


## validation-t33

### T33: relative and absolute positioning

Executed on Windows x64, 2026-11-09.

Portable checked and unchecked suites pass. Positioning regressions cover
interleaved absolute children excluded from flex weights/gaps/line splitting and
intrinsic sizes; end/percentage/signed insets; constrained opposing-edge fill;
leading-edge precedence; relative descendant translation with retained sibling
flow; all-absolute lists; anchored wrapper measurement; final scroll/hit/paint;
invalid descriptors and failed-frame rollback.

`tools/check.ps1` passes offline generators, Python tool tests, native ordered
input, focused safe/unchecked suites, ownership compile-fail fixtures and three
presented GPU frames with zero reported GPU errors. Final binaries are checked.

Live review: the LIVE badge anchors to the padded counter panel's right edge,
keeps the same inset after narrowing the native window, and does not move the
Clicks label/value. Existing controls wrap below it, and mouse Add still updates
the count. Alt+F4 closes the reviewed instance; window-list absence confirmed.

Public styling uses `.absolute()` / `.relative()` and typed `.left/top/right/
bottom(px(...)/percent(...))`. Setting an edge on a flow descriptor opts into
relative placement. Insets allow finite signed values, reject content/constrained
lengths and resolve percentages against the direct parent's content dimension.
Opposing edges fill a content dimension subject to min/max; explicit dimensions
keep their size. Leading edges win when both are present. Root viewport remains
authoritative. Absolute children retain declaration paint order, ordinary keyed
identity, clipping/focus/action ancestry and vertical scroll extent contribution.

This is not full CSS containing-block/stacking-context positioning. No z-index,
fixed/sticky positioning, margins/grid, transforms or broad platform/performance/
IME/accessibility qualification is claimed.


## validation-t34

### T34: decoded RGBA image resources and rendering

Executed on Windows x64, 2026-11-09.

Portable checked/unchecked focused checks pass. `tools/check.ps1` passes offline
generators, five tooling/architecture tests, native ordered input, focused safe
and unchecked suites, compile-fail ownership checks and three presented GPU
frames with zero reported GPU errors. Final application/check binaries use
checked mode. The existing generated wgpu ABI subset is sufficient; no raw ABI
is exposed to application/UI code.

Checks exercise copied caller bytes, explicit independent clone/take/release,
alias retirement, weak upgrades/reuse, wrong-thread and moved/foreign registry
guards, close with owners, bounded dimensions/byte counts, full resource registry,
frame pixel copies after source release, immutable identity deduplication,
expired/forged/moved runs, full cache/shelf rollback, clipped/tiny finite UVs,
missing/invalid GPU source admission, contain/cover/stretch and intrinsic sizing,
stale source rejection and aborted image-frame publication.

Live demo review: a generated circular checker image displays opaque, transparent
and partially transparent regions beside the counter badge. Add changes the
counter while retaining the image. Scrolling partially clips the image at the
panel edge while preserving the source portion. Alt+F4 closes the reviewed
instance; absence from the window list is confirmed. This is basic visual
evidence, not pixel-readback/color-profile/alpha-conformance qualification.

`image::Registry` owns immutable copied straight-alpha sRGB RGBA8 values through
checked typed leases. Main-thread ownership and explicit cleanup apply. Registry
storage must outlive owners and weak handles; assignment does not retain and no
compiler-enforced move or memory-safety claim is made. `Frame.add` copies image
pixels into its staging atlas, so later source release does not invalidate the
admitted frame. Successful commit publishes quads and copied pixels together.
Borrowed image output lasts until the next successful commit or tree close.

The color atlas is bounded to 512x512 RGBA8 with 64 cached image identities per
frame. The private GPU texture uses RGBA8 sRGB so RGB is decoded once; alpha stays
linear. Sampling is nearest texel. Image elements support centered contain,
stretch and centered cover within the rectangular content box. Pointer hits and
child masks remain rectangular. The demo image is original generated data.

File decoding, embedded asset providers, cross-frame GPU caching, animated
formats, SVG, bilinear filtering/mipmaps and rounded image masks remain open.
Broad performance/platform/IME/accessibility qualification remains deferred.


## validation-t35

### T35: bounded QOI byte decoding

Executed on Windows x64, 2026-11-09.

`tools/check-portable.ps1` and `-Unchecked` pass the shared checks including
independent QOI 1.0 packet fixtures. `tools/check.ps1` passes generators, five
tool checks, native ordered input, safe/unchecked suites, compile-fail checks and
three presented GPU frames with zero reported GPU errors. The demo now decodes
its original sample image from QOI bytes before the normal image/GPU path.
Final application/check binaries are rebuilt with safety enabled.

The adapter reuses the pinned C3 standard-library codec after checking the exact
header, bounded dimensions, channels, sRGB colorspace, opcode lengths, remaining
pixel count and end marker. It requests RGBA output and admits a typed image only
after successful decode. Tests specify expected bytes directly for RGB, RGBA,
index, difference, luma, repeat, wraparound and alpha behavior; an encoder
round-trip is not used as the correctness oracle. Every truncation of the main
fixture rejects. Huge/zero/invalid header fields, run overflow, payload into the
end marker and repeated identical index chunks also reject before admission.

An initial repeat followed later by index 53 exposed a bug in the pinned codec:
the initial opaque black was absent from the palette, so indexed black became
transparent. The wrapper replaces the first repeated pixel with equivalent RGB
black plus any residual repeat before invoking the codec. Independent fixtures
exercise repeat lengths 1, 2 and 62. The compiler installation is unchanged.
Source identity and the upstream MIT notice are recorded in
[third-party-notices.md](third-party-notices.md).

The input is an already-loaded complete QOI byte slice. Dimensions remain bounded
by the 512x512 image contract. Linear-color QOI files reject explicitly rather
than being mislabeled sRGB. PNG/JPEG/SVG, filesystem/asset providers, richer color
management, fuzzing and broad qualification remain open. This does not establish
memory safety or an OS sandbox for codecs or application data.


## validation-t36

### T36: selected Windows PNG/JPEG decoding

Executed on Windows x64, 2026-11-09.

Portable checked/unchecked suites pass shared preflight and explicit absent-native-
backend checks. `tools/check.ps1` passes offline generators/fixture identity, five
tool tests, native input, safe/unchecked suites, compile-fail ownership checks and
three presented GPU frames with zero reported GPU errors. Final binaries are checked.

Exact RGBA comparisons pass for 35 original fixtures: the legal PNG color/depth
combinations, noninterlaced/Adam7, small dimensions with empty passes, all five
row filters, palette transparency, split/empty IDAT, and two solid-white JPEGs
(one with original EXIF sRGB metadata). Sixteen-bit fixtures use exactly
representable eight-bit levels; this is not high-depth quantization qualification.

Generated WIC method slots/GUIDs match 66 independent SDK facts. Eleven injected
failure stages balance COM objects and owned initialization. Existing STA/MTA
apartments remain initialized for their caller. Truncated/oversized JPEG and
image-registry exhaustion reject without image admission or retained COM objects.
The OS codec emits a diagnostic for one deliberately malformed JPEG; its rejection
and cleanup checks pass.

Shared PNG checks reject CRC corruption, invalid/oversized dimensions, unsupported
explicit gamma, invalid sRGB intent, nonconsecutive IDAT, unknown critical features
and every truncation of the selected sample before native decoding.

The demo embeds an original PNG under `examples/counter/assets` and decodes it
through WIC into the RGBA atlas. Live image/alpha and Add-update retention review
ran. Alt+F4 closed the reviewed instance; window-list absence was confirmed.

`image::decode` accepts complete byte slices, at most 4 MiB. QOI remains shared;
PNG/JPEG use a private selected backend and produce at most 512x512 straight RGBA8.
The memory stream borrows input only within the synchronous native scope. All
objects retire before copied image admission; no raw platform ABI escapes.

PNG features needing unsupported profile/animation handling reject explicitly.
Supported explicit gamma/chromaticities are sRGB values; unprofiled input follows
the sRGB interpretation policy. WIC profiles are accepted only for Exif sRGB;
other profiles or multiple frames reject. ICC conversion, EXIF orientation,
animation, SVG, paging, file/asset providers and longer-lived caches remain open.
No other-OS codec support, full PNG/JPEG conformance, fuzzing, broad qualification,
memory safety or OS sandbox is claimed.

References: [WIC decoding](https://learn.microsoft.com/en-us/windows/win32/wic/-wic-creating-decoder),
[memory stream lifetime](https://learn.microsoft.com/en-us/windows/win32/api/wincodec/nf-wincodec-iwicstream-initializefrommemory),
[format conversion](https://learn.microsoft.com/en-us/windows/win32/api/wincodec/nf-wincodec-iwicformatconverter-initialize),
[PNG Third Edition](https://www.w3.org/TR/2025/REC-png-3-20250624/).


## validation-t37

### T37: per-item cross alignment

Executed on Windows x64, 2026-11-09.

Portable checked/unchecked suites pass inherited and explicit cross alignment
checks for rows, columns and wrapped lines. The Windows checked/unchecked suites
run the same checks. `tools/check.ps1` also passes offline generated-file identity,
five tooling tests, native input, compile-fail ownership fixtures and three
presented GPU frames with zero reported GPU errors. Final Windows binaries use
checked compilation.

Focused geometry covers natural label height/width, start/center/end positioning,
explicit stretch under a nonstretching parent, inherited stretch, fixed sizes,
content min/max constraints, oversized cross dimensions and both wrapped axes.
Wrapped stretch uses each line's measured natural extent. A label/icon control
group retains its natural width inside a stretching column, with matching final
pointer bounds. An aborted alignment change preserves committed keyed identity,
focus, paint and hit authority.

The change does not add baseline alignment, reverse flow, margins, grid, full
flexbox/CSS sizing or custom element contracts. Native smoke renders the existing
demo; no separate live visual claim is made for every new alignment arrangement.
Broad platform, performance, IME and accessibility qualification remain deferred.


## validation-t38

### T38: first Kit label Button and theme values

Executed on Windows x64, 2026-11-09.

Checked/unchecked shared suites pass light/dark/custom theme validation, five
button variants, four sizes, selected/disabled precedence and invalid builder
admission. Integration checks cover keyed pointer release, Enter activation,
committed action delivery, reordering, selection rebuilds, disabling while Space
is held, Tab exclusion and aborted theme changes. Static bitmap label geometry
checks compare start/center/end glyph translations and reject centered editors.

The portable runner substitutes the explicit bitmap label API for interaction
geometry because it has no native shaper. Windows runs those same control
interactions with the Button's actual shaped description. This does not imply
another OS backend or a portable font implementation.

`tools/check.ps1` passes five tooling/architecture tests, generated-file identity,
native input, checked/unchecked suites and compile-fail ownership fixtures. Three
GPU frames present with zero reported GPU errors. Final Windows binaries use
checked compilation. The Kit directory is included in both common source groups
and the native-ABI exclusion regression.

The demo's Add/Reset/Swap controls use the new Button API. Live review confirmed
centered labels, natural Swap width, mouse Add (count 1), Tab focus on Reset,
Enter Reset (count 0) and reordered controls retaining local activation counts.
Alt+F4 closed the reviewed instance; the subsequent window list confirmed absence.
Light/custom palettes and disabled/selected states were checked by focused tests;
they have no separate comprehensive live appearance claim.

This is an original C3 behavioral adaptation of the pinned Kit sources in
[port-map.md](port-map.md#t38-kit-button-and-theme-references), with original
palettes and explicit copied values. It is not the complete Button module or Kit.
Icons, loading, tooltips, groups, dropdowns, full variants/style refinement,
accessibility, theme registries and system appearance remain. Broad platform,
performance, IME and accessibility qualification remains deferred.


## validation-t39

### T39: copied key sequences and portable resolver

Executed on Windows x64, 2026-11-09.

Focused checked/unchecked shared tests cover copied sequence registration,
replacement/removal, exact versus prefix lookup, independent resolver copies,
nearest-scope prefix ownership and prevention of ancestor/global completion of
a local pending chord. Existing single-key bindings and tree routes keep passing.

Independent scenario checks cover ambiguous exact actions waiting until deadline,
the longest exact fallback, a complete four-key chord suppressing shorter actions,
ordered unmatched suffix replay, no-fallback replay before a fresh command and
an input arriving exactly at expiry. Expiry is one-shot per resolver value.
Repeat cannot progress pending input or extend its deadline; explicit repeatable
single-key commands and unmatched repeat metadata are preserved.

Pending map comparison checks exact used entries as well as revision, including
a same-revision changed copy. Map/context replacement and explicit cancellation
discard stale prefixes. Replacement at an expired deadline cancels before old
fallback dispatch. Invalid/forged counts, absent pending scope, invalid input/map/
contexts, backward clock and deadline overflow reject without state publication.

`tools/check.ps1 -Headless` runs generated-file identity, five tooling tests,
native decoder/ABI checks, checked/unchecked suites and compile-fail fixtures.
The increment changes shared shortcut values only; live chord input and GPU/native
window smoke are not claimed for it. Final Windows binaries are checked.

Tree focus/blur/composition lifecycle, native timed polling, key/text correlation,
safe native replay and demo adoption remain. This is not full upstream keymap
compatibility: context predicates, binding-source precedence, disabled bindings,
string parsing and broader keyboard layouts remain. Broad performance/platform,
IME and accessibility qualification is deferred.


## validation-t40

### T40: native deadline wakeup

Executed on Windows x64, 2026-11-09.

`tools/check.ps1` passes generated-file identity, five tooling tests, checked/
unchecked suites and compile-fail fixtures. A new fake-wait native check verifies
finite, zero and indefinite intervals, queued/dirty bypass, input-available flags
and explicit wait failure. It runs without windows in headless mode too.

The real Win32 input regression now exercises an idle finite timeout returning a
live empty batch, nonblocking zero interval, a queued message previously observed
without removal, a new key message posted by a delayed helper, and dirty input
bypassing indefinite wait. Its posting helper touches only its own test window
and joins/closes its thread handle. Existing ordered click/wheel/key/lifecycle/
composition/overflow checks continue to pass.

The smoke path uses a finite 20 ms poll interval and presents three GPU frames
with zero reported GPU errors. Ordinary demo calls keep indefinite demand-driven
waiting. Final Windows binaries use checked compilation. Shared checked/unchecked
tests verify resolver wait intervals shrinking to zero, an empty resolver allowing
indefinite wait, pure query behavior and backward-clock rejection.

`gpu::poll` exposes C3 boolean/uint interval values only. The native adapter uses
`MsgWaitForMultipleObjectsEx` with `MWMO_INPUTAVAILABLE`; waiting failures map to
the existing platform fault. A timeout is not a synthetic input event or window
closure. Early system-message wakeups are allowed; callers re-evaluate absolute
deadlines. This does not add general async tasks, timers or native chord dispatch.
Tree chord lifecycle/replay and key/text correlation remain next requirements.

Reference: [Microsoft MsgWaitForMultipleObjectsEx contract](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex).
No broad scheduler timing, performance, platform, IME or accessibility qualification
is claimed by these focused checks.


## validation-t41

### T41: committed tree chord transport and Windows demo

Executed on Windows x64, 2026-11-09.

Checked/unchecked shared suites verify a pending chord surviving matching
committed redraws and aborted context changes, while focus out/back, committed
context replacement, target disable, blur/refocus, composition and layout changes
retire it. Completed commands route through the existing committed action engine.
Lifecycle generations prevent old single-key and chord matches reviving after
blur/refocus; an injected final generation latches exhaustion without wrapping.

Failed-prefix tests replay actual key-down/up/repeat order. A Tab prefix replays
once despite repeats, moves focus, then the original Enter is retried and activates
the new control. Overlapping Enter/F5 down/up packets replay in their original
order and activate once. Timeout fallback precedes only the unmatched suffix.
Same-revision map replacement cancels old packets. Invalid clock/map and replay
queue overflow preserve admitted state; 128 packets replay exactly after an
overflow rejection. Modifier changes on a repeated key restore the ordinary text
path. Sequences containing possible text are excluded before consuming a prefix.

`tools/check.ps1` passes generated-file identity, five tooling/architecture tests,
native ordered-message/wait checks, checked/unchecked suites and compile-fail
fixtures. GPU smoke presents three frames with zero reported GPU errors. A final
headless pass checks the additional legacy-consumer and generation guards; final
Windows binaries are checked. Portable checked/unchecked runners exercise the
same tree/transport scenarios without native linkage.

Live Windows review confirmed Ctrl+I increments and an overlapping Ctrl+K+R input
resets through the native multi-key route. Ctrl+K alone then swaps the buttons
after the idle deadline without another application input. With the editor
focused, Ctrl+A, an ordinary x and Ctrl+Z select/replace/undo successfully;
Ctrl+I and combined Ctrl+K+R preserve its text/selection while updating/resetting
the counter. Separate key-release ordering and delayed retry are covered by the
focused transport tests, not a broad keyboard-layout or timing qualification.
Alt+F4 closed the reviewed instance and window-list absence was confirmed.

The example rebuilds between every replayed event/action and processes the
current event only after its retry request. Native polling uses the resolver's
deadline interval and checks expiry even with an empty batch. Bindings containing
plain printable or AltGr strokes remain excluded until key/text correlation is
implemented. Context predicates, binding DSL/source precedence and broader keys
also remain. Real IME/language, clipboard interoperability, accessibility,
performance and other-platform qualification remain unverified or deferred.


## validation-t42

### T42: Windows key-text preview and decision tickets

Executed on Windows x64, 2026-11-10.

Portable checked/unchecked tests cover copied UTF8 previews and typed window/
sequence ticket values, independent copies, capacity/malformed text, ticket
placement, replay-ticket rejection and character-preference gates. Native input
normalization copies preview bytes and rejects malformed later payloads without
replacing the previously published batch. New input structures/modes/ticket
offsets participate in independent C/C3 ABI facts.

Fake native API checks verify nonmutating translation flags, UTF16/UTF8 including
Greek/supplementary text, control filtering, dead-key preference, preserved
Shift/Caps state during modifier comparison, AltGr-like character differences,
maximum output bounds, malformed surrogates and atomic API/count failures.
They do not alter the user's keyboard state or install/select a layout.

The real queue regression consumes a posted A key, preserves an unrelated posted
! character and translates an explicitly passed B key. Polling with an unresolved
key faults; wrong-window, stale, duplicate and invalid decisions reject. A later
window rejects a ticket from the retired earlier window. Older ordered-input
checks acknowledge and aggregate decision chunks while retaining click/wheel/
key/lifecycle/IME/overflow assertions. Dedicated protocol checks use raw poll to
verify the pause itself. Existing system Alt+F4 behavior remains checked.

`tools/check.ps1` passes generated-file identity, five tooling tests, native
queue/wait/preview checks, checked/unchecked suites and compile-fail ownership
fixtures. Three GPU frames present with zero reported GPU errors. Final Windows
binaries are checked; the portable unchecked runner also passes the value tests.

Live review confirms focused Ctrl+A, x replacement and Ctrl+Z restoration through
unconsumed native translation. Ctrl+I increments and an overlapping Ctrl+K+R input
resets without changing the selected editor text. The reset was confirmed in a
settled follow-up capture after an initial capture preceded its rendered update.
Alt+F4 closed the reviewed instance; window-list absence was confirmed.

Public code receives copied values only. Native MSG, keyboard state and layout
handles remain private. The version probe enables nonmutating preview only under
the Windows 10 1607+ contract; this is not execution evidence for other OS versions.
Preview metadata is not inserted directly or used for printable tree bindings yet.
That consumer/replay work follows. Real dead-key/AltGr layouts, broad keyboard
timing, IME/languages, clipboard interoperability, accessibility/performance and
other-platform qualification remain unverified or deferred.

References: [pinned behavior/source map](port-map.md#t42-windows-key-preview-and-translation-decision),
[ToUnicodeEx](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-tounicodeex),
[TranslateMessage](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-translatemessage),
[RtlGetVersion](https://learn.microsoft.com/en-us/windows/win32/devnotes/rtlgetversion).


## validation-t43

### T43: Printable shortcut admission and literal replay

Executed focused headless checks on Windows x64, 2026-11-10. Implementation is
ready for live integration review; this task remains open for that evidence.

`tools/check-portable.ps1` and its `-Unchecked` mode pass with the test-only
platform backend. `tools/check.ps1 -Headless` builds the native demo and runs the
checked/unchecked native suites, five tooling/architecture tests, pinned binding
and fixture checks, and three compile-fail ownership fixtures. Final native
binaries are checked. No interactive window or GPU smoke was run for T43.

New portable tests verify per-stroke preview evidence, matched literal suppression,
missing-proof route rejection, fresh repeatable printable commands, timeout and
mismatch down/up replay, native-pass text ordering, copied multi-scalar Unicode
suffixes after an ambiguous fallback, repeat text and one-step undo. Text,
character-preferred input and composition start resolve admitted literals before
their original event is retried. Composition captures the resulting buffer, and
its undo preserves the preceding literal edit. A changed map cannot turn a
character-preferred key into a fresh command.

The transport checks fill all 128 buffered packets with 256-byte owned previews,
mutate original source bytes, and verify ordered copied replay. Null output and
queue overflow preserve caller output and admitted pending data. Results use a
caller-owned buffer, and resolution stages large values on the heap. This fixes
the stack overflow found when preview text enlarged value-return results.
Replayed events have no native decision ticket and cannot rematch shortcuts.

Default editor tests keep previews as metadata and give each owned replay literal
one history edit. Native DirectWrite field/controller checks verify Unicode replay
and undo, bypass of clipboard interpretation for owned replay, and bypass of
copy/cut/paste for character-preferred input. All clipboard checks use fake
services; the user's clipboard was untouched. Portable checks also prevent
character-preferred input from invoking select-all or arming Space activation.

The demo builds with g h bound to Swap and an unmatched g retained for timed
literal replay. Between replay and an original composition-start event, it defers
native text-input settings so an intermediate composing=false update cannot
cancel the new native composition. Live execution of this ordering, actual IME,
dead-key/AltGr layouts, GPU presentation of this increment, clipboard
interoperability, accessibility/performance and other-platform qualification
remain unverified or deferred. Synthetic composition tests are not language or
IME qualification.

The legacy exact command consumer remains conservative. Context predicates,
keybinding string parsing, source/disabled precedence, punctuation/numpad mapping
and full upstream keymap compatibility remain separate work. This increment
does not complete the text subsystem or full port.


## validation-t44

### T44: Named key contexts and predicate value engine

Executed focused headless checks on Windows x64, 2026-11-10.

Both `tools/check-portable.ps1` modes pass. `tools/check.ps1 -Headless` passes
offline binding/fixture identity checks, five tooling tests, checked/unchecked
native suites and three compile-fail ownership fixtures. Final native binaries
are checked. These checks do not open a window or run GPU presentation.

New portable regressions cover copied flag/value context admission, duplicate
first-declaration behavior, copied source/AST independence, Unicode names and
whitespace, non-ASCII numeric/newer-letter property anchors and Vim operator
values. Complete three-flag truth tables test Boolean precedence/grouping and
double negation. Equality distinguishes absent keys and flag-only entries.

Ancestor tests cover intervening contexts, strict distinct-node relationships,
left association/grouping, repeated context names, reset child scope and
full-stack negation during deepest-depth search. Empty stacks never match.
Nested negation over a maximum 16-context path completes with memoized queries;
the tests do not establish a general performance qualification.

Malformed syntax, UTF8, oversized words/source, excessive nesting/nodes, full
context admission and oversized paths reject. Tests corrupt token lengths, AST
edges and operation representation to exercise ordinary runtime checks before
slicing/recursion, including in unchecked builds. A 63-node flat expression
evaluates successfully. Multi-word context/equality checks cover the corrected
C3 start:length slicing bug found during implementation.

The Unicode generator now pins UnicodeData.txt and PropList.txt alongside the
existing Unicode17 data. It emits 844 alphanumeric intervals and ten whitespace
intervals, verified offline against the recorded SHA256 identities. Existing
grapheme data and all 766 conformance cases remain unchanged and pass. Data and
license references are recorded in [unicode-data.json](unicode-data.json).

This increment implements the copied value/parser/evaluator engine. Committed
tree and map integration remains T45; existing numeric contexts continue to work.
Predicate display/superset analysis, source precedence, keystroke parsing,
accessibility/IME/performance and other-platform qualification remain open.
No live behavior or full keymap compatibility is claimed by these checks.


## validation-t45

### T45: Named contexts in committed shortcut dispatch

Executed focused headless checks on Windows x64, 2026-11-10.

`tools/check-portable.ps1` and its unchecked mode pass. `tools/check.ps1 -Headless`
passes offline generated binding/fixture checks, five tooling/architecture tests,
native fake input/IME/clipboard checks, checked/unchecked native C3 suites and
three compile-fail ownership fixtures. Final native binaries are checked. The
demo builds with named Editor/F5 and Demo/g h conditions alongside numeric
application commands. No live window, GPU presentation or actual IME/language
review was executed for this increment.

New map tests cover copied rule/condition independence, deepest condition and
numeric scope precedence, last-registration ties, replacement order, AST-based
removal, revision-preserving no-ops, repeat policy, full capacity and exhaustion.
Malformed predicates/paths and null scope pointers preserve prior map/output.

Tree tests execute named-only ancestry, copied frame admission, committed routing,
numeric/named delivery-domain rejection, aborted/failed frame preservation and
stale route rejection after commit. Ordinary redraws and reordered equivalent
context entries retain pending input; actual mode changes retire it even when the
condition's eligibility remains true. Disabling/removing the focused named target
and changing between numeric/named consumers also retire the prefix.

Timeout tests replay a printable literal once through common editor/history
dispatch. Invalid maps preserve both pending input and caller output. A separate
regression replaces a map with an equal-revision value whose inactive rule
differs. It now cancels by comparing the full copied map, fixing the bug that a
filtered-map-only comparison missed.

Admission tests reject null/malformed contexts, post-layout mutation and retired
frames without replacing admitted values. Invalid context-query targets preserve
caller output. Null pointer guards run before C3 reference-receiver methods,
fixing the checked-build panic found during those tests. The maximum fixture
uses 16 ancestor contexts, each with all 16 entries and 64-byte values, alongside
all 128 buffered key packets; expiration returns the full ordered replay without
large value-return stack growth. This is a bounded regression, not a performance
qualification.

Large named maps, snapshots, staging and result buffers use explicit caller/heap
storage. They retain no caller pointers, native state or disposable resources.
Assignment copies these values; it does not retain a lease. Runtime admission and
route checks remain ordinary branches in unchecked builds.

Full upstream keymap compatibility remains open: unconditional-depth behavior,
layered source metadata, no-action/targeted Unbind and exact/pending precedence
are T46. Keystroke string parsing, punctuation/numpad coverage, real dead-key/
AltGr layouts, IME/clipboard interoperability, accessibility/performance and
other-platform qualification also remain open or deferred. The user's clipboard
was untouched.


## validation-t46

### T46: Layered runtime keymap precedence and unhandled input

Executed focused headless checks on Windows x64, 2026-11-10.

Both `tools/check-portable.ps1` safety modes pass. `tools/check.ps1 -Headless`
passes generated binding/fixture identity checks, five tooling tests, native fake
input/IME/clipboard checks, checked/unchecked C3 suites and three compile-fail
ownership fixtures. Final native binaries are checked. The demo compiles with
layered Editor/F5 registration and ordered candidate/default replay handling.
No live window interaction or GPU presentation was executed for T46.

New tests retain all ordered exact candidates, sort by depth/registration, and
place unconditional rules at the deepest scope. They cover all sixteen pairings
of four action/control source priorities, shallower controls, maximum source
index, inactive controls, ordinary source-independent registration order,
suppressed weaker targeted unbinds and action-specific unbinds with different
predicate shapes.

Pending tests distinguish registration precedence from exact depth: later longer
bindings remain pending beside deeper exact bindings; later exact bindings
suppress older longer bindings at either ancestor/descendant depth. Full-sequence
no-action/targeted-unbind removal and subsequent restoration are checked. An
ordered resolver/tree chord can start beside a deeper exact command and finish
at an ancestor. Timeout still returns its original exact fallback. A forged
fallback context is rejected against the captured candidate.

Candidate route tests cover an unhandled first action, explicit alternative
selection, cursor exhaustion, stale frames/map revisions, forged indices and
missing copied sequences. Disabled printable bindings pass the original native
key and leave its preview as metadata. A synthetic passed text event then inserts
exactly once; this does not execute a real keyboard layout.

Review found that matched command input had been discarded before candidate
handling was known. Copied unhandled-input buffers now preserve a single key,
complete printable chord and timed down/up fallback for ordinary replay if no
action handles them. Replayed values contain no native ticket. One regression
fills all 128 pending packets then completes a chord, verifying all 129 owned
default packets fit without stack value-return growth. The caller must discard
this buffer after a handled command, or drain it once after candidate exhaustion;
copying a result does not provide exclusive exactly-once authority.

Capacity/revision tests retain all 64 duplicate ordered registrations, reject a
65th atomically, remove/re-add the highest-priority entry, and reject malformed
control/action shapes and unknown rule kinds without replacing output. Existing
legacy map, conditional frame, ownership, literal replay and IME model regressions
continue to pass in both safety modes. Clipboard checks remain fake-only; the
user's clipboard was untouched.

This is selected runtime keymap behavior, not the complete upstream module.
Inspection/context-superset APIs remain T47. Keystroke parsing, punctuation/numpad
coverage, layout equivalents, timer pause/modifier behavior, real dead-key/AltGr
and IME language testing, accessibility/performance and other-platform
qualification remain open or deferred. Earlier live/GPU results do not qualify
this increment.


## validation-t47

### T47: Binding inspection and structural context coverage

Executed focused headless checks on Windows x64, 2026-11-10.

`tools/check-portable.ps1` passes in checked and unchecked modes.
`tools/check.ps1 -Headless` passes offline generated binding/fixture checks, five
tooling tests, native fake input/IME/clipboard checks, checked/unchecked C3 suites
and three compile-fail ownership fixtures. Final native binaries are checked.
No live interaction or GPU presentation was executed for this increment.

Coverage tests exercise equal expressions, conjunction members, disjunctions,
descendant children, equality/negation subtrees, and deliberate limits of the
pinned structural heuristic. It is not reported as a complete Boolean solver.
Null/cyclic operands reject before recursion. Maximum shared AST subtrees test
memoized matching and nonmatching coverage without exponential expansion; this is
a bounded regression, not broad performance qualification.

Inspection tests distinguish static visibility from active context and runtime
source suppression. Narrow targeted controls retain broader stored bindings;
broader controls hide narrower stored bindings; numeric tags do not acquire
unproven named-context coverage. Raw exact queries include controls in reverse
registration order. Current action labels exclude shadowed and inactive original
registrations, including an inactive same-action/key sibling. Returned predicate
bytes remain copied after source-map mutation.

Possible-next queries preserve runtime alternatives, exclude disabled full
sequences and controls, and sort by depth/reverse registration. Strict extension
and empty-prefix behavior are checked. Full-sequence completion visibility is
distinct from shorter-prefix timing reachability, matching the selected upstream
query semantics.

Full capacity tests return all 64 entries, verify static/precedence order and
highest display selection, and preserve output when no highest binding exists.
Malformed/oversized prefixes, invalid actions, null scopes/output and forged map
data reject without replacing prior caller output. Large lists use heap staging
and explicit caller-owned storage rather than value-return copies.

Committed tree tests compare root/editor focus queries, inspect alternatives
while a chord is pending without changing its wait, and execute a completion
whose routed action agrees with the reported first candidate. Active frames
cannot expose staged inspection or replace caller output. Query results are
informational copied values; dispatch still requires a current checked route.

The original registration's activity requirement is an explicit C3 label-query
contract; no line-for-line upstream API equivalence is claimed. Keystroke parsing,
punctuation/numpad coverage, native layout equivalents, timer pause/modifier
behavior, real dead-key/AltGr/IME language review, clipboard interoperability,
accessibility/performance and other-platform qualification remain open or
deferred. Clipboard checks remain fake-only; the user's clipboard was untouched.


## validation-t48

### T48: Logical keystroke grammar and broader named input

Executed focused headless checks on Windows x64, 2026-11-10.

Both `tools/check-portable.ps1` modes pass. `tools/check.ps1 -Headless` passes
offline generated binding/fixture checks, five tooling tests, native fake input/
IME/clipboard checks, checked/unchecked C3 suites and three compile-fail ownership
fixtures. Final native binaries are checked. The demo builds with textual F5,
Ctrl+K Ctrl+R and g h registrations. No window interaction or GPU presentation
was executed for this increment.

Parser checks cover copied key/simulation bytes, all supported modifier aliases,
duplicates, explicit-OS secondary behavior, ASCII uppercase and case-insensitive
names, Unicode logical keys, modifier-only priority, literal hyphen/input-arrow
syntax and multi-scalar/hyphen simulation suffixes. Canonical single/sequence
formatting, Unicode whitespace splitting and named binding admission execute.
Unsupported logical punctuation is rejected by named conversion instead of being
assigned a US virtual key. Simulation metadata requires explicit removal before
named conversion and is never used to synthesize editor input.

The 116 typed names and all 32 modifier combinations form 3,712 conversion cases.
3,668 representable combinations round-trip through canonical Windows spelling;
44 ambiguous manually constructed Shift/Alt key combinations reject before output
mutation. OS spelling is also checked for macOS/Linux as a value policy only, not
native backend support. Source/key/input/sequence bounds, malformed UTF8, invalid
grammar, forged lengths, insufficient output and unsupported map admission fail
atomically. Sequence formatting refuses whitespace-bearing simulation text that
would split into multiple tokens.

Native pure-message tests cover every added OEM slot, numpad digits/operators,
application-menu mapping and regular versus extended Numpad Enter. Added key and
Function values participate in independent C/C3 ABI verification. Unknown raw
modifier/key fixtures were updated beyond the expanded admitted range. These are
SDK/fake packet checks, not physical-keyboard/layout execution.

Portable UI checks verify Numpad Enter activation, Function-modified edit/button
guards and the OEM native-preview admission requirement. Native DirectWrite field
tests use fake clipboard services to check Function-modified copy/cut/paste
suppression while owned Function-modified replay still inserts its literal.
Composition tests preserve preedit and focus under Function+Escape/Tab. The demo's
Escape close command now requires no modifiers. No real clipboard was read or
written, and no keyboard layout was selected or changed.

The five modifier-key identities and Function bit are parsed/portable values;
standalone modifier event transport and hardware Fn capture are not claimed for
Windows. OEM slots are not character identities; Num Lock and layout differences
remain relevant. Logical/native equivalent mapping is T49. Real OEM/numpad/dead-key/
AltGr/IME review, timer/modifier parity, broad performance/accessibility and
other-platform qualification remain open or deferred. This does not complete
the keyboard subsystem or full port.


## validation-t49

### T49: copied Windows keyboard mapper and logical shortcut dispatch

Executed headlessly on Windows x64, 2026-11-10. The first checkpoint
`f3dc28f` implements copied snapshot/capture and pure mapping/matching. The
following integration adds logical registration, tree pending chords and checked
layout-change retirement. No live layout switching or GPU review is claimed.

`tools/check-portable.ps1` and its `-Unchecked` mode pass. Mapping checks execute
1,344 synthetic cases: 21 US reference punctuation/digit pairs, both spellings
and all 32 modifier combinations. They verify received-key agreement, Shift
folding, display/native metadata and preservation of unrelated modifiers. The
expanded 117 named values also execute the existing parser matrix: 3,700
successful round trips and 44 explicit unrepresentable forms.

`tools/check.ps1 -Headless` passes offline generated binding/fixture checks,
five tooling tests, native fake adapter checks, checked and unchecked C3 suites,
and all three compile-fail ownership fixtures. Final native binaries are rebuilt
with compiler safety checks enabled. Runtime validation branches also execute in
the optimized unchecked suite.

Focused cases cover copied source buffers, French-style unshifted Unicode and
shifted digits, explicit US-equivalent policy, absent character preservation,
candidate collision order, supplementary Unicode, explicit OEM/ABNT physical
bindings, and letters retaining their Shift modifier. Actual-preview character
alternatives require an unmodified target. Character-preferred and owned replay
packets bypass commands; missing preview tickets reject. These pure values do
not grant native consumption or checked action-route authority.

Private Windows capture uses one explicit HKL for all MapVirtualKeyExW and
ToUnicodeEx calls. It records an eight-character layout ID and 24 candidate
entries, each with copied plain/shifted labels and dead-key flags. Synthetic
Shift state and nonmutating translation flags avoid modifying keyboard state.
Unavailable slots remain explicit; malformed translations or layout/ID changes
during capture reject the entire result. Capture requires the existing Windows
10 version 1607 nonmutating-translation capability.

Fake-API native checks execute all candidates and verify explicit HKL, synthetic
state, flags, missing scans, ASCII folding, dead labels, surrogate-pair and
multi-scalar UTF8 conversion. Sixteen failure cases exercise unavailable or
changing layouts/IDs, malformed IDs, invalid base labels, excessive positive and
negative translation counts, malformed UTF16 and controls. Every failure
preserves caller output. No fake API reads the real keyboard.

Independent C/C3 facts cover snapshot structures, offsets and limits. Raw C3
normalization rejects malformed counts, IDs, key values before enum conversion,
flags, label lengths, UTF8, noncandidate/duplicate slots and inconsistent dead
metadata. Publication is atomic. The actual current caller-thread Windows
layout was also captured read-only as `00000409`, with 24 candidates.

No layout was installed, activated or changed; no input was injected; no clipboard
was accessed. No native window or GPU presentation was executed. Other language
layouts, physical OEM/numpad keys, AltGr, dead-key sequences, IMEs, TSF,
standalone modifiers, broad performance/accessibility and other platforms remain
unqualified or unimplemented as recorded in the inventory. Friendly layout names
and live layout-change behavior remain open. This checkpoint does not complete
the keyboard subsystem or full port.

#### Logical registration and dispatch integration

Named maps copy original logical keys and an explicit current-layout or US
reference policy. Keyboard snapshots and enabled state participate in full map
equality; successful updates version atomically, while failed capture can suspend
logical matching without deleting registrations. Successful refresh re-enables
them. Legacy typed named bindings retain explicit named semantics. Static full
pattern controls compare normalized logical keys within that logical domain;
legacy physical sequence identity remains its own explicit domain. Runtime exact
candidate ordering still includes every matching registration.

The resolver retains actual physical strokes plus each copied preview and ticket,
including fallback command evidence. Tree admission still requires per-stroke
native proof for printable input. Ordered candidates and route revalidation use
the original actual-character evidence. Unhandled down/up/repeat packets replay
through the existing editor as owned input, without another native translation or
command match. Large resolver copies now stage on the heap.

Tree deliveries receive a checked generation and private full compact-map
snapshot. Named deliveries additionally capture the full original named map. Both
route paths reject changed layout labels even when revision and action values
are deliberately held equal in tests. A new delivery retires earlier delivery
generation authority; copied tokens do not grant exclusivity or implicit lifetime
management.

Focused integration cases execute French shifted digits, explicit US aliases,
Unicode actual-character alternatives without native named slots, normalized
no-action controls, restored pending registrations, source/context candidate
ordering, two- and four-stroke completion, timeout fallback, copied evidence,
forged evidence, mismatch retry, ordered literal default replay, action labels,
raw logical inspection, normalized pending completion inspection and mapped base
label/Shift display values. Maximum 64-rule/four-stroke maps execute, with atomic
capacity failure. Suspension and same-revision snapshot changes retire pending
input; resumption retains registrations. Legacy exact consumers now also reject
owned replay.

Windows WM_INPUTLANGCHANGE produces a distinct copied KEYBOARD_LAYOUT event,
leaving dead-key TEXT_BOUNDARY separate. The typed event/ABI normalization checks
execute. Tree dispatch cancels pending/held activation, and the DirectWrite field
regression cancels provisional composition while preserving committed text and
rejecting late results. Native window notification handling itself is compiled,
not exercised through a real window in this headless run. The demo refreshes its
snapshot on layout/focus notification, suspends logical bindings if capture fails,
and includes logical g h and explicit-US ctrl-@ registrations. It builds; its live
behavior remains unreviewed.

Friendly layout names, IME profile notifications through TSF, actual layout
switching and language/keyboard coverage remain open. Windows may change an IME
profile without WM_INPUTLANGCHANGE; this implementation does not claim complete
profile tracking. Core/Kit/other-platform completion is unaffected by this scoped
keyboard milestone.


## validation-t50

### T50: standalone modifiers and shortcut deadlines

Executed headlessly on Windows x64, 2026-11-10. Checkpoint `86027dc` adds
modifier transport/recognition and timeout policy. The completion increment
adds checked owner-scoped pause/resume and final-release handling below. These
are scoped keyboard/core behaviors, not broad platform or full-port completion.

`tools/check-portable.ps1` passes with checked and unchecked optimized builds.
`tools/check.ps1 -Headless` executes generated bindings/fixtures, five tooling
tests, native fake adapters, both C3 modes and three compile-fail ownership
fixtures. Final native binaries are checked. No real window, physical keyboard
input, layout switch, GPU presentation or clipboard access is used here.

#### Modifier transport and recognition

Private Windows helpers copy aggregate Shift/Control/Alt/Super and Caps Lock
state, suppress duplicate snapshots and explicitly publish baseline sync on
focus return. Eleven standard left/right/generic modifier virtual keys enter
the modifier-change path; they do not enter ToUnicodeEx preview or ticket
ownership. Reserved system shortcuts keep native processing and first publish
sync so their otherwise unseen key cannot leave a standalone Alt tap armed.
These native window branches are compiled; real message/window execution
remains unreviewed. Caps Lock keeps its existing named-key path as well as state
notification, an explicit C3 compatibility behavior.

The fake native API executes 32 modifier/Caps combinations, aggregate Win-side
release, duplicate suppression, explicit sync, reserved-key classification,
atomic malformed-state rejection and absence of text/tickets. Public
normalization exposes a Caps Lock bool rather than the private tagged scalar
payload, with bounds checked before boolean conversion. C/C3 event constants
remain independently verified; private packet structure sizes are unchanged.

Portable checks cover every nonzero combination of five modifier bits. A clean
single modifier is recognized only when released to zero. Presses, duplicate
snapshots, multiple modifiers, other key input, Caps changes, direct nonzero
state switches and lifecycle reconciliation do not generate a tap. Pointer
press/wheel also suppress a tap in this C3 policy. The Function bit is exercised
synthetically only; Windows hardware Fn capture is not implemented or claimed.

Tree checks execute contextual logical standalone dispatch, ordinary modified
shortcuts without a second tap, focus baseline suppression, explicit tap
interception, printable-prefix completion and checked action routes. Consumed
modifiers preserve pending input and its deadline. Mismatches return copied
recognized retry input so a raw release never needs recognition twice. Callers
must use `retry_input` when `has_retry_input` accompanies `retry`; the demo does.
Failed dispatch preserves tracker state and caller output. `Tree.modifier_state`
reports the state maintained by the chord event pipeline; raw `Tree.dispatch`
does not itself perform standalone binding recognition.

#### Timeout policy

Legacy ALWAYS remains the default. Opt-in NEEDED starts a timer for an ambiguous
exact fallback, a nonempty pending text preview when the target accepts text, or a lone
standalone modifier prefix. Pure prefixes can wait indefinitely. Once required,
the timer remains required and resets on a real pending advance; repeats and
raw/intercepted modifier changes do not extend it. The demo selects NEEDED.

Copied status distinguishes absent timeout from zero remaining time. Tests
reject empty preview metadata as a text-triggered timeout and execute untimed prefixes across elapsed time, later text-triggered timers,
fallback ordering, advancement/reset, repeat preservation, modifier timeout,
policy-change retirement, unknown policies, backward clocks and deadline
overflow. The native DirectWrite field regression executes focused editable
text acceptance through the tree and returns an owned literal on expiry without
inserting preview metadata. Owner pause and automatic resume are implemented in
the completion increment below.

#### Entity release watches and owner pause

`Entity.watch_release(app)` validates the live typed entity and allocates one
bounded app registration. A watch stores copied full entity identity and final
disposal time; it does not retain the entity or store a callback into a tree.
Assignment aliases the watch registration; explicit `cancel` retires only its
matching generation. App/store lifetime preconditions remain. Closing the app
invalidates remaining inline weak registrations.

The app uses a C3 clock function, defaulting to platform ticks, and provides
checked `now()`. Tests inject a deterministic clock. All explicit tree timestamps
and the app clock must share a monotonic millisecond time base. Final entity
disposal records that clock time and invalidates the app. Independent cloned
leases and checked read/update scope pins delay disposal. The regression executes
final-clone release, final scope-pin release, object and watch-slot reuse, stale
cancellation, full registration capacity, foreign apps, thread checks, closed app
rejection and null-clock admission. No release callback or task service is started.

`timeout::set_paused{OwnerType}(&tree, entity, paused, now)` checks a live entity
from the tree's app. One owner can pause an active timeout, preserving its exact
remainder. Another entity cannot resume or replace that pause. Pure untimed input
cannot acquire pause ownership. A real pending advance resets the full duration
while preserving pause; invalid continuation still resolves fallback and replay.
Repeats, raw modifier events and ordinary commits do not extend the timer.

Final owner release is reconciled on the next tree chord wait/status/input/expiry
operation. The resumed deadline starts at recorded disposal time, so delayed
queries do not add extra time. Wait/status queries can reconcile this release
but never deliver actions; expiry/input uses the existing checked routing path.
The release signal does not keep the owner alive, and no background thread or
callback accesses tree storage. Paused timers permit indefinite native poll;
the normal app loop observes invalidation/recomputes its wait interval.

Manual pause/resume and automatic input reconciliation stage resolver changes.
Owner watch registration is admitted before publication. Map/focus/cancel/close
retire the watch; failed dispatch cannot consume its release signal. A regression
fills the watch table, releases the owner, rejects a malformed input map, and
observes that registration capacity remains occupied until a successful query
publishes resume. Tree closure while paused releases its slot before storage is
freed; subsequent entity disposal only updates remaining copied watch records.

Other executed cases include exact preserved remainder, due/zero remainder,
backward clocks, overflow, duplicate pause, wrong/foreign owner, owner clone
lifetime, late release observation, paused advancement, named-map change,
registration-capacity rollback, active-frame rejection, aborted frame retention,
focus cancellation and reused registrations. The headless suite also executes
the existing three intended compile-time ownership rejections with the new core
release module included in the entity fixture.

This is focused evidence for the stated behavior. It does not establish broad
IME/accessibility/performance, other OS execution, hardware-key coverage,
keystroke observer/interceptor callback parity or full GPUI/Kit completion.


## validation-t51

### T51: app globals and owned service lifecycle

Executed headlessly on Windows x64, 2026-11-10. This increment implements a
bounded typed globals/service container, not concrete native desktop services or
complete GPUI app/context compatibility. T5 remains open.

#### Executed checks

`tools/check-portable.ps1` and its `-Unchecked` variant pass sequentially, without
native platform, DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes:
generated declarations/data, five tooling tests, private native fake adapters,
checked and unchecked optimized C3 suites, and five compile-fail fixtures. The
final native application and check binaries are rebuilt with compiler checks.
The counter application compiles with its Theme stored in an app global.

No real window, physical input, clipboard operation or GPU presentation is used.
Broad IME, accessibility, performance and platform qualification remain deferred.

Focused cases in `tests/unit/globals.c3` execute:

- Per-app/type isolation, missing values, optional reads preserving output,
  ensure without overwrite, read/update exclusion and nested readers.
- Wrong typed tokens, stale scopes after normal/fault exit and reinstallation,
  ordinary thread/closed-app rejection, and committed writes surviving fault exit.
- Deferred type coalescing, latest-value/removal reads, callback changes waiting
  for another flush, callback faults, self cancellation and weak target retirement.
- Observer cancellation/reuse during delivery: a new generation cannot join the
  already snapshotted batch and receives the next change.
- Owned service adoption clearing its source, explicit independent clone,
  borrowed replacement failure preserving both owners, replacement disposal,
  transfer without disposal and reverse-publication clear/shutdown.
- Cleanup reading a surviving dependency while global mutation, recursive close
  and flush reject. A service owning an entity requires explicit global teardown
  before its store and app close; failed app-close admission preserves it.
- Full 64-type storage and independent 64-type notification queue admission,
  64 nested read scopes, revision/publication-order exhaustion and failure rollback.
- Malformed queue-count rejection before either entity/global batch is drained.

The new `global_resource_set.c3` and `global_resource_read.c3` fixtures must fail
with the intended ownership diagnostics. Existing resource-copy, disposable
entity-state and raw typed-handle fixtures continue to fail as intended.

#### Ownership and lifecycle contract

One installed payload exists per C3 type per app. Values declaring `dispose`
cannot use generic copying read/set/remove operations. `adopt` transfers an
explicit source only after admission, `take` transfers out, `erase` disposes, and
a checked read scope can call an explicit `clone` through `clone_owned`.
Assignment never retains. Scoped access expires on normal and fault exits;
optimized unchecked builds retain the app's ordinary lifetime checks.

The `dispose` convention is synchronous, non-fallible explicit cleanup. Clear
and close detach each service before invoking cleanup, in reverse order of last
installation/replacement. Context value updates do not change that order. A
replacement is installed before the old payload is disposed. Cleanup can read
surviving globals but cannot mutate globals, flush or recursively close the app.
Explicit `clear_globals()` is available before closing services' dependent stores
or resources. App shutdown preserves the existing external-lifetime prechecks.

The `Type.dispose` convention does not inspect nested fields, retain borrowed
slices, prove deep ownership or provide a memory-safety guarantee. Resource
wrappers must declare their cleanup and use explicit typed operations. Checked
contexts and app storage require the app itself to remain address-stable and
alive. Main-thread ownership remains the model.

#### Selected semantics and remaining work

At this T51 checkpoint, global change notifications are coalesced by type. Flush snapshots both queues
and observer generations, delivers entity batches before global batches, and
defers callback-generated work to the next flush. Registration is immediate:
an observer installed before a flush can see an already queued type change;
registration during that flush cannot join its batch. This C3 policy differs
from upstream's deferred subscription activation.

T52 subsequently replaces grouped entity-before-global processing with a shared
FIFO effect journal. See [T52 validation](validation-history.md#validation-t52) for current ordering
and its executed regression evidence; the T51 checks above describe this
checkpoint's original run.

Removal also queues a change. Explicit clear defaults to notification; upstream's
test clear helper does not notify. `clear_globals(false)` skips new notifications
and preserves previously queued type changes; shutdown subsequently discards the
remaining queues. These choices are documented behavior, not full executor/API
parity. See [source references](port-map.md#t51-app-globals-and-services).

Concrete platform services, typed emitted events, async contexts/executors,
entity-to-window dependency invalidation and the remaining Kit components are
still open. This increment establishes their app-scoped storage/lifecycle seam.


## validation-t52

### T52: typed entity events and ordered app effects

Executed headlessly on Windows x64, 2026-11-10. This increment ports selected
typed emit/subscribe behavior and extends the shared app foundation. Full app,
executor, window callback and GPUI/Kit compatibility remain incomplete.

#### Verification

`tools/check-portable.ps1` and its `-Unchecked` variant pass. The portable backend
links no Windows, DirectWrite or wgpu implementation. `tools/check.ps1 -Headless`
passes with five tooling tests, generated ABI/data checks, private native fake
adapters, checked and unchecked optimized C3 checks, and seven intended
compile-time rejections. Final native application/check binaries are rebuilt
with compiler checks enabled. No window, physical input, real clipboard or GPU
presentation is exercised. Broad IME/accessibility/performance/platform
qualification remains deferred.

The counter application builds with a second weak metrics subscription receiving
typed CounterChange events alongside its existing coalesced change observer.
Each action emits its copied event from the counter's checked writer scope.
The updated event count has not been reviewed in a live window.

#### Executed behavior

`tests/unit/events.c3` covers:

- Multiple distinct same-type payloads, copied value independence, event type and
  emitter filtering, deferred delivery and skipped pre-registration emissions.
- Read-only/stale source-context rejection, wrong typed event views, expired
  copied views, and cleanup of target scopes/current-event/flush guards.
- Callback faults followed by remaining batch delivery, callback emission into
  the next flush, recursive flush/discard rejection and self cancellation.
- Cancellation/reuse during delivery, stale Subscription cancellation, weak
  target/emitter retirement and object reuse, including queued payload draining.
- FIFO global/event/entity/event order with notification coalescing at its first
  position; event discard preserving remaining global/entity order.
- Adopt clearing its source without retain, explicit resource clones, exact
  disposal after delivery/discard/shutdown, expired views before payload cleanup,
  and cleanup rejecting recursive app operations.
- Full event queue, preserved owned source/serial on rejection, serial exhaustion,
  delivery-generation exhaustion and malformed-journal rejection before drain.
- Self subscriptions updating their single checked context and emitting deferred
  follow-up events; explicit owned entity payloads preserving store/app lifetime
  checks until discard releases their ownership.
- Registration order after lower slot reuse, shared 64-subscription capacity,
  null callback rejection and exhausted registration-order admission.

Two new negative fixtures reject copying a disposable event into the queue and
copying one out of a delivery view. Existing entity/global/resource/typed raw
handle fixtures continue to produce their intended diagnostics. Resource tests
count explicit clone ownership and disposal; assignment never retains.

#### Ordering and lifetime choices

Entity notifications, global notifications and distinct events now use a shared
192-entry FIFO journal referencing their separate bounded queues (64 each).
Changes of the same entity/global type coalesce without moving their position.
The full journal is checked before flush consumes queues. This supersedes T51's
grouped entity-before-global delivery order; T51's recorded historical run remains
the evidence for that earlier increment.

Flush snapshots all effects and observer generations/registration order. Work
created by callbacks is processed by the next explicit flush. This is the C3
batch policy, not upstream's drain-until-empty executor schedule. Subscriptions
record the emission serial at registration and cannot observe already emitted
events, matching the selected consequence of upstream deferred activation.
Entity/global observation retains its documented immediate registration policy.

Event delivery temporarily upgrades weak source and target endpoints and enters
a checked target update scope. Payload View tokens contain app identity and the
active event generation; they expire before the payload is disposed. Source and
target are not retained by the queued event/subscription. An explicitly adopted
payload can independently own entities/resources and must declare its cleanup.
This does not prove deep ownership, lifetime safety of arbitrary borrowed fields,
or cross-thread safety. All app operations retain main-thread checks.

Pending owned events can be discarded explicitly before closing their dependent
stores. App close keeps external-lifetime admission, discards remaining events
before globals, then retires subscriptions. Disposers are synchronous,
non-fallible typed conventions. Successful earlier state writes/emissions are
not rolled back when a subsequent independent operation fails.

Window-bound callbacks, arbitrary captured closures, executor scheduling,
app-level typed callback variants and broader subscription composition remain
open. [Source references](port-map.md#t52-typed-entity-events-and-effects) record
the pinned upstream behaviors and deliberate C3 differences.


## validation-t53

### T53: explicitly owned resource-bearing entity state

Executed headlessly on Windows x64, 2026-11-10. This extends the existing checked
entity lifecycle to explicitly owned state. It does not complete the entity/app
context API, reservations, dependency invalidation or the full port.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially without Windows,
DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes generated ABI/data
checks, five tooling tests, private native fake adapters, both optimized C3 modes
and nine intended compile-time rejections. Final native application/check binaries
are rebuilt with compiler checks. The counter application compiles with an
image-owning entity and an explicit scoped resource clone for rendering.

No real window/input/clipboard or GPU presentation is used. Live review of this
increment and broad IME/accessibility/performance/platform qualification remain
unexecuted. Earlier live review does not qualify these new ownership paths.

#### Executed ownership cases

`tests/unit/entity_resources.c3` executes:

- Store adoption clears the caller source without cloning or disposal; null
  source rejection occurs before dereference/publication.
- Entity assignment aliases a lease, while Entity.clone retains the entity
  without cloning its resource state. Context.clone_owned explicitly creates a
  resource lease that can outlive the entity independently.
- Checked reader rejection of replacement/transfer, stale copied context
  rejection, explicit take_state leaving the wrapper's empty state, and later
  replacement of that empty state.
- Replacement publishes new state and disposes old ownership once; a later
  ordinary fault retains that committed replacement and cleans the access scope.
- Exact installed-payload alias adoption rejects through both Store and Context
  APIs before clearing source or publishing another entity.
- Scope pins delay final disposal after the external entity lease is released;
  weak identity is retired before typed state disposal.
- Cleanup reads a surviving global dependency while recursive flush/close and
  app-bound store/entity creation reject. Nested state owning another resource
  entity releases it and restores the cleanup guard.
- Full 64-object storage preserves an unadmitted source/live count. Full 256-lease
  storage rolls back a newly attempted cell without disposing caller ownership;
  the slot can be used after lease capacity returns.
- Full notification storage rejects replacement/take before state/revision/source
  changes. Revision exhaustion preserves source and effect queue; replacement
  succeeds after capacity/exhaustion conditions are removed.

The existing disposable entity-constructor fixture now rejects the copying
constructor with an explicit-adoption diagnostic, rather than stating that owning
state is unimplemented. New fixtures reject copying disposable state through
Entity.read and Context.set. The seven existing resource/global/event/raw-handle
rejections retain their intended scope, for nine fixtures total.

#### Contract and boundaries

State declaring `dispose` uses explicit Store.adopt, scoped Context.adopt,
take_state and clone_owned, or a trusted typed adapter. Generic new/read/set do
not copy it. Replacement admits the notification/revision before taking ownership,
then installs new state and synchronously disposes the old value. Final explicit
lease/scope-pin release retires entity identity and disposes the final state.
Disposers are non-fallible conventions; ordinary fault cleanup is exercised, not
panic/unwind recovery.

Resource wrappers must support a valid empty `{}` state and empty disposal.
Adoption/transfer use ordinary C3 value copying internally and explicitly clear
the source. There are no implicit destructors/copy hooks or compiler-enforced
moves. An inline address-anchored registry cannot be moved this way; reference
stable storage with checked handles instead. Nested ownership and borrowed slices
are not inferred or recursively protected. App/store memory must remain alive
and address-stable; this is not a memory-safety or threading guarantee.

The counter adopts its decoded image owner into DemoAssets state, clones that
resource explicitly through a checked read context, and disposes both independent
leases before the image registry closes. The standalone clone remains owned by a
named scoped variable; the render helper receives a borrowed alias to that lease.
Only compilation, not interactive rendering, was verified for this consumer.

Entity reservations, broader app/async contexts and dependency tracking remain
open. The pinned behavior/source mapping is in
[T53 source references](port-map.md#t53-resource-bearing-entity-state).


## validation-t54

### T54: typed entity reservations and construction identity

Executed headlessly on Windows x64, 2026-11-10. This increment implements selected
reserve/insert behavior and an explicit checked construction identity scope.
It does not complete the GPUI Context facade, deferred/async app work or the port.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass without native platform,
DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes five tooling tests,
generated ABI/data checks, private native fake adapters, checked and unchecked
optimized C3 checks, and ten intended compile-time rejections. The application
and check binaries are rebuilt with compiler checks. The counter application
builds with its own identity captured during reserved construction.

No real window/input/clipboard or GPU presentation is exercised. Live review of
this increment and broad IME/accessibility/performance/platform qualification
remain pending. The first native check attempt caught an overlong negative-test
module name before its intended diagnostic; the corrected fixture and complete
headless check both pass.

#### Executed cases

`tests/unit/reservations.c3` executes:

- Full typed identity and live ownership before state; app/store closure rejects
  pending ownership. Successful construction preserves that identity and transfers
  the original reservation lease without another allocation.
- Checked construction id/app/entity/weak_entity, unfinished reads through both
  future Entity and forged ordinary Context, recursive insert/cancel rejection,
  active-scope flush rejection and ordinary runtime thread checks.
- Candidate/resource transfer, normal construction-context expiry, copied
  consumed reservation rejection, explicit take, ordinary value-copy insertion,
  final weak expiry and slot/lease reuse without authority revival.
- Cancellation without any uninstalled-state disposer call; fault exit preserving
  pending reservation and caller-owned modified candidate; expired construction
  token after fault; successful retry after a failed builder.
- Cancellation with escaped future handles, rejected cancelled clone/upgrade,
  delayed final-release watch until the last explicit handle releases, and caller
  disposal of the failed candidate separately from placeholder cleanup.
- All 64 object slots reserved; all 256 leases occupied; construction pin admission
  failing without state/candidate mutation; insertion succeeding without another
  lease. A checked read still requires its temporary pin and correctly fails
  until capacity returns.
- All 64 shared scopes occupied; failed construction admission preserving its
  reservation/candidate and releasing the attempted pin; success after capacity
  returns and eventual retirement of every reservation/entity.
- Typed weak self-reference construction, successful same-identity upgrade after
  insertion and final weak expiry without an owning cycle.
- Wrong store, null candidate, wrong thread and installed-payload alias rejection
  before reservation/resource ownership changes.

The new compile-fail fixture rejects generic copying insertion of a disposable
reserved value with the intended insert_adopt/construction diagnostic. The nine
existing ownership/raw-handle fixtures retain their intended diagnostics.

#### Lifetime policy

Reservation is an explicit owning lease with stable identity, not an initialized
payload. Normal entity read/update/emission requires installed state. Construction
pins the reserved cell while providing only identity/app/handle methods. It adopts
the caller's candidate on success; ordinary errors/early return restore pending
state and release the construction scope. Candidate edits and independent app
effects already performed by the caller are not rolled back.

Value insertion copies its input; owned insertion/construction clear the adopted
source and reservation. Consumed reservation copies cannot cancel the resulting
entity. Cancellation marks a pending identity cancelled, releases its lease and
never drops uninstalled state. Escaped explicit future handles must still be
released before their store/app can close. Release-watch identity/timing follows
the final explicit handle, including abandoned placeholders.

App/store address stability and main-thread checks remain. Assignment has no
retain hook and moves are not compiler-enforced; resource cleanup and caller
candidate ownership are explicit conventions. This is not a deep ownership or
memory-safety guarantee. Broader construction/context APIs, entity-created
observers, deferred operations and executor scheduling remain open.
See [source references](port-map.md#t54-entity-reservations-and-construction).


## validation-t55

### T55: typed deferred app/entity work

Executed headlessly on Windows x64, 2026-11-10. This implements one-shot deferred
callbacks with explicit captures and cancellation; task executors, futures,
timers and cross-thread handoff remain incomplete.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially, without native
platform, DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes generated
ABI/data checks, five tooling tests, private native fake adapters, both optimized
C3 modes and twelve intended compile-time rejections. Final application/check
binaries are rebuilt with compiler checks enabled. The counter builds with
deferred metrics initialization through a weak target context.

No real window/input/clipboard or GPU presentation is used. New live review and
broad IME/accessibility/performance/platform qualification remain unexecuted.

#### Executed cases

`tests/unit/deferred.c3` covers:

- Scheduling inside a checked writer scope, delivery after access ends, copied
  capture independence and checked weak target updates.
- PENDING/RUNNING/COMPLETE/CANCELLED/FAILED status, thread/closed-app rejection,
  wrong typed payload views and expiry before/after callback delivery.
- Slot reuse with stale status rejection and cancellation clearing only the old
  caller handle; replacement work remains pending. Detach preserves queued work.
- Callback faults retaining terminal error status while the remaining FIFO batch
  executes; callback-generated work waiting for the next flush.
- Recursive flush/discard rejection and running self cancellation retaining the
  payload until return. Already performed writes are not rolled back.
- Resource adoption clearing its source, explicit scoped clone ownership, exact
  disposal on callback/cancel/target retirement/shutdown, expired views before
  capture cleanup and rejection of app work creation during cleanup.
- Running resource capture alias adoption rejecting before a second task can
  clear the installed payload.
- Weak target retirement/reuse without redirected delivery. Failed reserved
  construction followed by cancellation skips its future target callback,
  reports CANCELLED and disposes the owned capture.
- Interleaved global/deferred/entity/deferred FIFO order and explicit deferred
  discard preserving the remaining global/entity effect order.
- All 64 registrations occupied, failed owned-source admission, exhausted
  registration generations, and explicit discard releasing a captured entity
  before its dependent store/app can close.

Two new negative fixtures reject generic copying schedule and copying read of a
declared disposable capture. The ten existing ownership/raw-handle fixtures keep
their intended diagnostics. A review regression also fixes stale scoped cancel
after terminal slot reuse; cancellation now follows the existing Subscription
generation-skip policy. The cancelled-future status regression failed before the
adapter fix and passes in both final build modes.

#### Scheduling and ownership policy

Deferred slots carry copied/explicitly adopted payloads and typed C3 callback
functions. App callbacks receive App* and a checked capture view; entity callbacks
add a temporary checked target update scope and retain only a weak target between
calls. A view is valid during delivery only, with app/type/generation checks in
optimized builds. It expires before payload cleanup. Resource clones are explicit;
assignment never retains a task, entity or capture resource.

The shared journal expands to 256 references for 64 each of entity/global/event/
deferred queues. The deferred registry itself has 64 total queued/running slots.
Cancelled queued markers retain their slot until flush/discard, while pending
capture ownership is disposed immediately. Running cancellation delays disposal
until return. Terminal metadata remains queryable only until slot reuse; it is
not a retained future result. Status/views reject stale generations, while cancel
safely ignores old generations and clears the caller.

Callbacks run synchronously in first-enqueue FIFO order outside access scopes.
Callback-generated work enters the next explicit flush batch. A callback fault
records FAILED, cleans the capture/guards and is returned after the rest of the
batch. If a running callback both cancels itself and faults, FAILED takes priority.
This batch policy differs from upstream's executor drain schedule.

App close checks external lifetimes, cancels deferred captures, discards event
payloads and clears globals. Captures explicitly owning app-dependent entities or
resources may require App.discard_deferred before their stores close. Disposers
remain synchronous non-fallible conventions; arbitrary nested ownership and
borrowed fields are not recursively validated. Tokens require app memory to stay
alive and address-stable on its owning thread. No memory-safety, implicit move,
automatic destructor, Arc or background execution guarantee is implied.

See [source mapping](port-map.md#t55-typed-deferred-app-and-entity-callbacks).


## validation-t56

### T56: timed foreground callbacks and wait composition

Executed headlessly on Windows x64, 2026-11-10. This extends typed deferred work
with one-shot deadlines/delays. Full foreground/background future executors,
periodic/idle scheduling and cross-thread handoff remain incomplete.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass without Windows, DirectWrite or
wgpu linkage. `tools/check.ps1 -Headless` passes generated ABI/data checks, five
tooling tests, private native fake adapters, both optimized C3 modes and thirteen
intended compile-time rejections. The final native app/check binaries are rebuilt
with compiler checks enabled.

The demo compiles with a timed weak-target metrics initializer that reads the
counter's current value at delivery, and App.wait_ms composing timer/chord limits
for the existing native poll. gpu::ticks and the default App clock both delegate
to platform ticks. No native window/input/GPU execution was used for this change.
The existing fake native finite-wait contract checks pass; live timed wakeup and
broad timing/performance/IME/accessibility/platform qualification remain unrun.

#### Executed cases

`tests/unit/timers.c3` uses an injected deterministic clock to execute:

- No timer requiring no clock read/wakeup; future WAITING status/deadline without
  ready effects, pending count or redraw spin; query-only wait composition with
  shorter, longer, zero and indefinite external limits.
- One millisecond before deadline without delivery, exact deadline delivery once,
  terminal deadline metadata and no residual repeat/wait.
- Zero and past deadlines without inline invocation; callback-created zero timers
  remaining waiting until the next explicit flush.
- Late promotion sorted by deadline then registration, after already queued
  immediate work; reset acquiring a new equal-deadline registration position.
- Waiting reset, ready/terminal reset rejection, stale reset after slot reuse and
  relative reset from the current clock.
- Callback faults allowing remaining due work to run and cleaning the flush guard.
- Explicitly adopted resources retained while waiting, reset without hidden clone,
  separate explicit clone/original disposal at delivery and weak target expiry.
- Backward admission/reset/query/flush rejection preserving source, deadline,
  order, capture and unrelated ready queue; cancellation/cleanup still usable.
- Malformed journal preflight preserving waiting ownership and scheduler clock,
  followed by successful delivery after metadata restoration.
- Long finite waits clamped below the native indefinite sentinel, exact sentinel
  duration remaining finite, and cancellation restoring indefinite idle wait.
- Delay overflow preserving source and clock/order metadata; maximum representable
  absolute deadline reaching delivery without overflow.
- Weak target retirement cancelling a future timer immediately, reused target
  exclusion and checked target updates at the deadline.
- Full 64-slot waiting capacity without runnable work; rejected owned source and
  metadata preservation; cancellation returning capacity immediately; bulk discard
  and shutdown releasing waiting captures.
- Timer-order exhaustion preserving source while ordinary deferred work remains
  usable.

The new timer-resource negative fixture rejects copying a disposable capture via
after with the intended explicit-adoption diagnostic. Existing twelve ownership/
raw-handle fixtures retain their intended diagnostics.

#### Scheduling contract

Timers reuse the existing explicit capture/weak target/view/handle lifecycle.
They occupy deferred slots while waiting, then enter the shared FIFO journal
when flush samples a reached deadline. Promotion is admitted as one bounded
batch; callbacks created during that batch wait for another flush. No future
callback is invoked by a wait query, and time is not advanced by the scheduler.

The clock is the app's monotonic millisecond time source. Injected providers must
remain synchronous and avoid app re-entry. Cancellation/reset have explicit
generation checks; cancellation of waiting work frees its slot immediately, while
already queued markers persist until drained. Owned capture cleanup is explicit
and non-fallible by convention, with no assignment retain or implicit destructor.

The native loop is responsible for using the composed wait and pumping flush.
This increment does not provide a separate OS timer/thread, precision guarantee,
background execution, Rust Task/async syntax or full scheduler parity.
See [source mapping](port-map.md#t56-foreground-timer-behavior).


## validation-t57

### T57: cooperative foreground tasks and typed results

Executed headlessly on Windows x64, 2026-11-10. This ports selected foreground
task/poll/result/cancellation behavior with explicit C3 state machines. Background
execution, cross-thread handoff, idle scheduling and full executor/context facade
parity remain incomplete.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially without Windows,
DirectWrite or wgpu linkage. `tools/check.ps1 -Headless` passes generated ABI/data
checks, five tooling tests, private native fake adapters, checked and unchecked
optimized C3 checks, and eighteen intended compile-time rejections. Final native
application/check binaries are rebuilt with compiler checks enabled.

The counter compiles with task-based metrics initialization: it suspends on a
timer, reads current counter state through a weak entity, updates metrics through
a checked context and stores a typed result. Its task lease is explicitly
released before entity stores/app shutdown. No real window/input/clipboard or GPU
presentation is exercised. New live wakeup/rendering review and broad timing,
performance, IME, accessibility and platform qualification remain unrun.

#### Executed cases

`tests/unit/tasks.c3` executes:

- Initial pending result reads preserving caller output, one poll per queued
  effect, expired poll contexts, and app closure rejecting live task leases.
- Assignment alias versus independent lease clone, last nondetached release
  cancelling unpolled work, checked stale leases/wakers after slot reuse, retained
  typed output and one explicit result take across task handles.
- Repeated external/in-poll wakes coalescing into one later batch, with no inline
  repoll or terminal wake.
- Timer suspension before/exactly at a deadline, timer callback waking the next
  task batch, completion retiring its timer, and cancellation removing waiting
  timer ownership.
- Parent state explicitly owning a child task, dependency registration, child
  completion waking the parent, typed result propagation and child cancellation
  becoming the parent's retained failure without aborting the app flush.
- Adopted resource state explicitly transferred into a retained result; result
  read scopes rejecting take; independent explicit clone, transfer and exact
  disposal; expired copied result contexts.
- Resource state replacement/clone/take, exact input/output alias rejection and
  duplicate completion preserving a new caller-owned source.
- Fault after staged completion and cancellation while polling disposing input/
  staged output once; cancellation remains observable during the poll.
- Detached completion disposing unclaimed output, and a result pin surviving
  release of the external owner from inside the explicit clone operation.
- Faulting result clone cleaning scope/lease pins while preserving ready state.
- Result scope retaining data after its external task owner releases; missing or
  inconsistent Pending/Ready output becoming INVALID_POLL failures.
- All 64 records and 256 leases occupied, result reads requiring a temporary
  lease pin, rejected spawn preserving owned source, and recovery after release.
- All 64 dependency registrations occupied, duplicate coalescing, self-wait
  rejection and bulk cancellation clearing dependency-generated queue markers.
- Finished target wakers refusing dependency allocation; this regression failed
  before the fix and passes in both final build modes.
- Poll/record generation exhaustion, runtime thread mismatch, wrong typed result
  rejection and copied waker rejection after app closure frees its registry.

Five new compile-fail fixtures reject copying disposable future state at spawn/
read, copying disposable output at complete/read, and copying ready-result
construction. The thirteen existing ownership/raw-handle fixtures retain their
intended diagnostics.

#### Ownership and scheduling

The app lazily allocates 64 erased task records, 256 explicit owner leases and
64 weak dependency registrations. FIFO task effects extend the journal to 320
entries. Ordinary task assignment aliases a lease. Explicit clone retains the
same task; last nondetached release cancels pending work. Detach permits continued
work with no owners and discards unclaimed results at completion.

The poll function receives a checked type/task/poll-generation context and returns
Pending or Ready. Input state is copied only for ordinary values or explicitly
adopted for declared resources. Completion likewise copies/adopts typed output.
Ready requires one staged output; Pending requires none. State/output are retained
until the poll returns if cancellation occurs during execution. Task errors are
stored for owners, while the app can continue processing its batch.

Result borrows hold a separate task lease and checked app scope, preventing take
or final destruction during access. Scope exit retires copied contexts even on
ordinary errors. Type-specific clone operations remain explicit. Output can be
taken once or retained until final release. Resource wrappers must support their
empty/dispose convention; arbitrary nested ownership and borrowed slices are not
inferred or recursively protected.

Copied wakers are weak app/task identities with no ownership retain. Wakeups are
main-thread operations and coalesce. Timer wakes and dependency completion enter
later FIFO batches; returning Pending alone does not arrange another poll.
Bulk cancellation stops unfinished tasks, removes their timers/dependencies and
preserves completed owned results. External leases and resource/store lifetimes
must be resolved before app closure; explicit cancellation can release captured
dependencies first.

This is cooperative foreground execution with C3 function callbacks, not Rust
async syntax, implicit Drop, Arc, cross-thread safety or a memory-safety guarantee.
App memory remains address-stable and alive for copied tokens. Panic cleanup,
background/native-thread execution and broader scheduler qualification are not
claimed. [Source mapping](port-map.md#t57-foreground-tasks-and-results) records the
pinned selected behavior and deliberate C3 differences.


## validation-t58

### T58: background CPU jobs and app-thread delivery

Executed headlessly on Windows x64, 2026-11-10. Real CPU worker callbacks now
deliver typed results through foreground tasks. This is an initial background
executor increment. Background future polling/rescheduling, priorities, dedicated
sessions and full scheduler/context parity remain incomplete.

#### Executed evidence

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. These checks use
real standard-library OS threads, synthetic per-thread runtime identities and a
mutex/condition-variable signal backend. They do not link the project's Win32
window, DirectWrite or wgpu backends. They are not evidence for macOS or Linux.

`tools/check.ps1 -Headless` passes generated-source/ABI/data checks, five tooling
tests, private fake native-adapter tests, checked/unchecked optimized C3 suites
and 21 intended compile-time rejections. The three new rejections cover copying
declared disposable background input at spawn/read and copying disposable output
at completion. Final application/check binaries are rebuilt with checks enabled.

The same background suite runs with the Windows manual-reset event adapter.
The native fake-wait regression additionally checks one completion handle,
indefinite/finite intervals, input-available flags, dirty bypass and wait failure.
It preserves all previous no-handle cases. No live window or input injection is
needed. Integration with the real window message loop is compiled, not exercised.

`tests/unit/background.c3` verifies:

- A real worker has a different thread identity; app access and worker-context
  access from the wrong thread reject. Previous callback/engine contexts cannot
  access retired input, including after engine shutdown/restart.
- Gated work stays pending without manufacturing an app busy loop. Completion
  wakes a bounded real signal wait, remains signaled before delivery, makes the
  app report work, and is reset by the completion pump.
- Typed output reaches a foreground task; duplicate completion rejects. A weak
  task dependency wakes a foreground consumer, and ready results survive engine
  shutdown while their task owners remain.
- Explicit input/result adoption clears caller sources. Retained input and
  unclaimed output dispose exactly once on the app thread, including failures
  after staged output and missing-result failures.
- Cancelling a running job preserves its input/output storage until it finishes.
  Reusing its old task slot cannot redirect a late completion or wake its new
  occupant.
- Two real workers and 62 queued jobs occupy all 64 records. Another admission
  preserves the caller's source. Shutdown cancels queued work before its callback
  runs, cooperatively stops running work, joins both workers and disposes all
  transferred input on the app thread.
- Close rejects live task owners before changing the engine. Explicit shutdown
  retains observable cancelled task status. App close joins detached work once
  external task leases are gone.
- Injected pool shutdown rejects a staged submission without consuming input,
  publishing a job/task/effect, or disposing the rejected source. The caller can
  subsequently dispose that source once.
- A full 64-job completion wave runs through both workers while the app pumps
  results and collects job storage. All 64 owned inputs/results dispose once,
  without cancellation being used to empty the queue.

The counter compiles with a CPU metrics job and a resource-owning foreground
consumer waiting through task dependency registration. Its desktop poll includes
the app's private completion signal. Cancellation of the consumer releases its
worker-task lease. This increment's consumer, graphics and live wakeup review
remain unrun while the user owns the computer.

#### Lifetime and synchronization

The app lazily owns a stable engine with two standard-library pool workers and
64 job records. Worker input and output are separate allocations from foreground
task output. Cancellation only marks a live job and detaches its task receiver;
it cannot free storage a worker still uses. Completing workers publish under the
engine mutex and set the signal before unlocking. The app scans/acknowledges
completion and resets that signal under the same mutex. Foreground task wakeups
and all registry updates run on the owning app thread.

Worker contexts validate against the currently executing thread-local job before
dereferencing any saved job/engine pointer. Job, engine and app generations
separate reuse. Pool submission occurs while holding the engine mutex; a worker
cannot observe a half-published job. Caller input is consumed only after the pool
accepts the callback and its foreground task is published.

Shutdown first requests cancellation and retires task receivers, then processes
queued pool entries and joins all workers before closing the event or freeing
the engine. Running callbacks must return or observe cooperative cancellation;
there is no forced termination or finite shutdown guarantee for arbitrary code.
Use explicit shutdown before tearing down any services required by retained job
cleanup. A failed external-lifetime precheck leaves app shutdown unstarted.

Only explicitly transferred CPU data belongs in worker callbacks. C3 does not
prove Send, inspect nested pointers, retain on assignment or enforce moves. Job
storage synchronization does not make arbitrary captured data thread safe, and
workers cannot use app/entity APIs. Explicitly taken input/result ownership still
requires the caller's explicit cleanup. Panic unwinding is not promised.

No broad performance, stress, IME, accessibility or platform qualification is
claimed. Native interactive/GPU validation and macOS/Linux execution remain open.


## validation-t59

### T59: resumable background futures and weak cross-thread wakes

Executed headlessly on Windows x64, 2026-11-10. Background futures now return
Pending/Ready from manually written C3 poll callbacks. Pending releases the
worker until a weak wake schedules another poll. This does not complete upstream
scheduler parity: background timers, priorities, dedicated/realtime sessions,
broader context APIs and scheduling inspection remain open.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real
standard-library threads and a mutex/condition-variable signal test backend.
These checks do not link project Win32 window, DirectWrite or wgpu backends and
do not establish macOS/Linux support.

`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private native fake-adapter tests, checked/unchecked optimized C3 suites
and 23 intended compile-time rejections. Two new negative fixtures reject
copying disposable future state at spawn and replacing disposable worker state
through generic set. Final native binaries are rebuilt with checks enabled.

`tests/unit/background_futures.c3` executes:

- Three self-woken polls complete without an app flush. Repeated self-wakes
  coalesce, and an active-callback counter checks that polls never overlap.
- Actual prior poll contexts reject. A previous poll generation on the same
  current worker also rejects, independently of thread migration. Incorrect
  state types reject before payload access.
- A dormant future creates neither terminal signals nor an app busy loop.
  External wake resumes it directly on the pool. Two producer threads issue
  200 accepted wakes during a gated poll; these produce one later poll.
- Empty/out-of-range wakers reject. Former job-slot wakers cannot redirect to a
  replacement. Finished jobs reject further wakes.
- Failed external scheduling returns the pool fault while retaining a retryable
  dormant future. Retrying succeeds. Failed self-rescheduling becomes an
  observable foreground task failure and wakes the app.
- Missing Ready output, Pending with staged output, invalid poll enum values
  and exhausted poll generations produce retained failures.
- Explicit disposable state adoption, alias rejection, clone and replacement
  preserve ownership. A failing clone releases its guard so subsequent take/
  adoption works. Clone/old-state cleanup cannot reentrantly take/replace state
  or publish a result. This regression failed before the V90 guard fix.
- Dormant cancellation immediately disposes retained state on the app thread.
  Running cancellation preserves state until its gated poll returns, permits
  cooperative cancellation inspection and retains cancelled task status.
- All 64 engine-directory entries are occupied by real engines with lazy pools.
  Another admission preserves its source and publishes no engine/task/effect;
  the unadmitted source remains caller-owned. All extra engines close normally.
- A producer issues wakes while shutdown cancels queued/running/suspended work,
  then issues 1,000 more wake attempts after both engine and app allocation are
  freed. Every post-retirement wake rejects. Reusing the directory slot cannot
  revive an old engine. Detached dormant work closes without an external lease.
- Every engine directory registration is retired after shutdown.

Existing T58 ownership, CPU execution, completion-signal, 64-job wave and joined
shutdown checks continue to run in both modes. The counter compiles with a
self-woken background metrics future whose foreground consumer waits through a
task dependency. Its live window/input/GPU behavior has not been reviewed.

#### Lifetime and scheduling boundaries

Job metadata tracks queued/running/wake-requested state under the engine mutex.
Only one poll of each job is queued or running; a wake during a callback records
one later poll. Callback input is worker-owned across polls and may move between
pool threads. TLS plus poll generation validates every scoped input/result
operation. Pending requires no output; Ready requires one transferred result.
The app still performs foreground task/result publication and retained cleanup.

Weak wakers contain directory/job indices and generations, with no app or engine
pointer. A bounded process-lifetime directory uses one initialized mutex and
64 engine entries. It allocates nothing per waker and keeps no engine alive.
Wake locks directory then engine; shutdown removes directory authority in that
same lock order before joining workers or freeing memory. Completed job removal
uses the engine lock before freeing its allocation. Directory/job generation
checks prevent reuse from changing weak authority.

The directory mutex/storage intentionally live for the process lifetime so late
copied weak values have stable lookup storage. App shutdown retires all engine
entries, joins worker threads, and frees their pools, payloads and signals. There
is no reference-counted App/Arc ownership claim. Waker copying retains nothing.

Explicit Context.clone_owned/adopt_input execute on the worker. Replacement
disposes prior CPU state there; those operations require worker-valid resource
behavior. Engine-retained state and unclaimed results still dispose on the app
thread. Clone/replacement cleanup excludes reentrant state/result mutation and
resets its guard on ordinary/fault exit. Explicit take transfers responsibility
to the caller. C3 supplies no Send proof, deep ownership inspection, implicit
destructors, enforced moves or panic-unwinding guarantee.

Shutdown cannot preempt arbitrary running callbacks. They must return or observe
cancellation. No broad stress/performance, native message-loop wakeup, IME,
accessibility, GPU or other-platform qualification is claimed.


## validation-t60

### T60: independent background future timers

Executed headlessly on Windows x64, 2026-11-10. Background futures can now
register replaceable timer wakes without occupying pool workers or requiring
app flush to resume. Priorities, dedicated/realtime sessions and broader
scheduler/context APIs remain incomplete.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially using real
standard-library threads and the test completion-signal backend. They do not
link project Win32 window, DirectWrite or wgpu backends and do not prove
macOS/Linux support. `tools/check.ps1 -Headless` passes generated-source/data/ABI
checks, five tooling tests, private fake native-adapter tests, optimized
checked/unchecked C3 suites and the existing 23 intended compile-time rejections.
The final native application/check binaries are rebuilt with checks enabled.

`tests/unit/background_timers.c3` executes:

- A real monotonic 25 ms timer resumes its future without any app flush. The
  resumed background timestamp is at/after its deadline. This is no-early-wake
  evidence, not a scheduling precision or upper-latency guarantee.
- Injected clock admission at 100 ms, replacement, relative delays, cancellation
  and status inspection. Promotion at 199 ms leaves a 200 ms deadline dormant;
  advancement to exactly 200 ms resumes it once.
- A sleeping future creates no app busy loop, and both configured pool workers
  can enter separate gated CPU jobs while it waits. This regression failed with
  the standard library's lazy worker startup: consecutive submissions could
  both signal one idle worker before it woke. First admission now prewarms the
  configured width, while empty engine construction stays lazy.
- With both workers gated, three due futures enqueue by deadline, then
  registration order for ties. Inspection holds the pool lock; it makes no
  promise about subsequent parallel callback execution order.
- Zero-delay and past-deadline wakes; completion with a still-pending timer
  retires the timer before reclaiming its job.
- Explicit cancellation prevents an old deadline from waking a dormant job.
  Overflow and registration-order exhaustion preserve the previous deadline.
- Backward clock admission publishes no timer or dispatcher. A dispatcher clock
  failure signals a retained task failure instead of stranding the future.
- Due pool submission failure signals a retained task failure. A queued job
  retains its allocation and latent timer fault until its worker entry consumes
  that fault, skipping user repoll. A running job retains owned state until its
  callback returns, then delivers the error and disposes state on the app thread.
- Shutdown interrupts an actual far-future condition-variable wait and joins the
  dispatcher without waiting for its deadline, including a detached future.

The existing V90 regression also checks that clone/old-state cleanup cannot
reentrantly register or cancel sleep. All T58/T59 background ownership,
rescheduling, weak retirement and joined-shutdown checks continue to execute.
The counter compiles with a background metrics future suspended on a 1 ms timer
and a foreground dependency consumer. Live message-loop wakeup, input and GPU
review of that consumer remain unrun.

#### Scheduling and lifetime

One lazily started timer thread per engine waits on a condition variable for the
nearest deadline. It shares the engine mutex with timer publication, replacement,
cancellation and worker completion. Every wait rechecks predicates/time; long
finite intervals clamp below the native indefinite sentinel. Due wakes coalesce
with queued/running polls using the existing job state machine. At most one
timer belongs to each of the engine's 64 job records.

Clock/delay/order admission precedes timer metadata mutation. The default
background clock uses standard-library monotonic milliseconds and is separate
from the injected foreground App.clock. Call Context.now for compatible absolute
deadlines. Tests replace the private clock only under the engine lock. Fatal
clock/wait faults retire pending timers and persist on that timer service; an
engine restart is needed to create a fresh service. Due pool faults affect their
job rather than disabling the entire timer service.

Timer faults cannot reclaim running or queued payloads. Those jobs retain a
latent error until the corresponding worker entry finishes or dispatches. Main
thread result delivery and retained resource cleanup remain unchanged. Shutdown
retires weak authority, cancels timers/jobs, notifies and joins the timer thread,
then joins the worker pool before freeing jobs, signals, condition variable or
engine mutex. Arbitrary running callbacks still require cooperative return.

Sleep methods register wake sources; another explicit wake can resume a poll
before its timer fires. Such a poll must inspect sleep_status/now and remain
Pending when it still needs the deadline. cancel_sleep does not retract an
already queued wake. There is no preemption, precision, broad stress/performance,
IME, accessibility, GUI/GPU or other-platform qualification claim.


## validation-t61

### T61: weighted background priorities

Executed headlessly on Windows x64, 2026-11-10. Background CPU jobs and manually
polled futures now accept HIGH/MEDIUM/LOW priority, with MEDIUM preserving
existing calls. Scheduling uses deterministic 6:3:1 weighted opportunities and
FIFO within each lane. This adapts upstream priority intent rather than claiming
its randomized selection policy, preemption or native thread priority changes.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real standard-
library workers and the test completion-signal adapter. They do not link project
Win32 window, DirectWrite or wgpu backends or establish macOS/Linux support.
`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private fake native-adapter tests, checked/unchecked optimized C3 suites
and the existing 23 intended compile-time rejections. Final native application/
check binaries are rebuilt with compiler checks enabled.

`tests/unit/background_priority.c3` executes:

- Two workers are occupied before 20 mixed-priority jobs are admitted, with low
  and medium arrivals before high arrivals. One worker stays gated while the
  other dispatches each job individually. Actual callback entry follows two
  complete weighted cycles: six high, three medium and one low per cycle.
  Low work runs while high work remains queued; each lane preserves FIFO.
- CPU callbacks inspect their explicit/default priority and retain independent
  typed results. The observed order comes from live callback gates/trace rather
  than a model-only queue simulation.
- Stale ready-entry generation, out-of-range slot, malformed cursor and invalid
  ready count reject through ordinary branches. Failed claim preserves queue
  count and restores no authority to a replacement job.
- A forged invalid priority rejects before consuming an owned source or changing
  effects. A ready-enqueue pool fault after preparation preserves staged input,
  disposal count and ready/effect queues; the caller disposes its source once.
- Cancelling a queued high-priority job preserves transferred input until its
  marker is claimed. The user callback never runs, cancellation remains
  observable, and main-thread collection disposes input once before subsequent
  work proceeds.
- A high-priority future retains its priority across initial/self/external/timer
  scheduling. With workers gated and low work already queued, its due/coalesced
  wake remains in the high lane; actual resumed entry precedes the low callback
  at the controlled weighted turn.

All T58/T59/T60 tests continue to execute, including 64-job waves, simultaneous
weak producers, job/task reuse, dormant/running/queued faults, real/injected
timers, admission rollback, cancelled shutdown queues and weak rejection after
app allocation has been freed. The T60 timer-order fixture now inspects the
engine's MEDIUM ready lane, preserving its deadline/registration-order assertion
after scheduling moved out of the standard-library FIFO.

The counter compiles with an explicitly LOW background metrics future and a
foreground dependency consumer. New live native message-loop/input/GPU review
remains unrun. No broad stress, performance, IME, accessibility or other-platform
qualification is claimed.

#### Scheduler and lifetime

Each engine has three bounded ready rings, with at most 64 total queued entries.
One shared weighted cursor advances on each claim and skips empty lanes. A
continuously ready low lane receives a selection opportunity within each ten
weighted turns; this is a dequeue opportunity, not a wall-clock latency promise.
Callback execution on two workers can overlap and finish in another order.
Running callbacks are never interrupted by higher-priority arrivals.

The standard-library pool still supplies the two native workers. First work
admission starts two engine drain callbacks; they wait on the engine's ready
condition variable and select jobs under its mutex. Priority and ready metadata
are private C3 values. Each marker carries a job slot/generation, validated
before claim/pop. Claimed jobs remain marked queued until their worker entry
starts, preventing cancellation or timer failure from freeing their payloads in
the handoff interval. Existing per-poll TLS checks and main-thread result/
retained-resource delivery remain in force.

Initial admission, self/external wakes and due timers all use the same ready
enqueue path. Priority is immutable per job. Source ownership transfers only
after ready admission succeeds. Partial drainer startup remains owned by the
app engine so a failed first submission can be followed by retry or joined
shutdown without consuming a caller payload.

Shutdown retires weak directory authority, cancels jobs/timers and broadcasts
both condition variables. Drainers consume cancelled ready markers through the
normal checked worker entry, then exit when the ready queue is empty. The timer
thread and worker pool join before engine synchronization/storage is destroyed.
No implicit retain, compiler-enforced move, Arc/App thread-safety, panic-unwind
or memory-safety guarantee is added. Dedicated/realtime sessions and broader
scheduler/context facades remain incomplete.


## validation-t62

### T62: dedicated worker sessions

Executed headlessly on Windows x64, 2026-11-10. Explicit Dedicated handles now
own long-lived native worker sessions. CPU callbacks and resumable futures can
target one session's FIFO thread while retaining the existing task/result,
timer, weak-wake and main-thread cleanup contracts. Managed thread-bound local
resources, realtime/audio policy and broader scheduler/context APIs remain open.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially using real standard-
library threads and the test completion-signal backend. They do not link project
Win32 window, DirectWrite or wgpu backends or establish macOS/Linux support.
`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private fake native-adapter tests, optimized checked/unchecked C3 suites
and 25 intended compile-time rejections. The two new fixtures reject implicit
disposable input copying through session CPU/future spawn. Final native binaries
are rebuilt with checks enabled. No interactive window/input/GPU review runs.

`tests/unit/dedicated.c3` executes:

- A real native session thread differs from the app thread. Repeated callbacks
  retain thread identity and observable thread-local counter state; two live
  sessions use separate native threads/TLS. Temporary pool allocation works on
  the dedicated thread and is retired at thread exit.
- Explicit clone creates another owner lease, take transfers without retaining,
  and an ordinary copied handle becomes stale when its lease is consumed.
  Wrong-thread, wrong-app, old lease and old-engine authority reject.
- App close and explicit background shutdown reject live session owners before
  tearing anything down. Dedicated-only work starts no shared-pool drainers.
- Explicit cancellation joins the session while retaining observable CLOSED
  status for live handles. Already delivered typed task results remain readable.
  Closed-session admission preserves owned caller state.
- With its sole worker gated, a FIFO burst produces results 1..5 from actual TLS
  increments. A stale queue generation rejects before pop/count mutation, and
  the shared pool cannot claim a dedicated marker. A malformed session queue
  rejects staged resource admission without consuming its source/effects.
- All 64 owner leases and all eight native session slots are bounded/reusable.
  Slot/lease generation exhaustion rejects before thread creation/publication.
  Reopening the background engine cannot revive an old session handle.
- Self, external producer and timer wakes all poll on the same session thread.
  Prior poll scopes expire even on that same thread; late weak wakes reject
  after result delivery/session closure.
- One cooperatively running owned callback and 63 queued owned jobs occupy the
  full job capacity. Another admission preserves caller ownership. Session
  cancel requests running cancellation, skips every queued user callback, joins
  the worker and disposes all 64 inputs exactly once on the app thread. The
  rejected input remains caller-owned and is explicitly disposed separately.
- Last handle release also cancels/joins a running callback before reclaiming
  the session; its task retains observable cancellation.
- A completed owned input can hold the final independent session lease. Its
  main-thread disposer closes/joins the idle worker while the garbage job still
  pins session storage; the final job reference then reclaims the record. The
  task result survives and no session lease/record remains.

All existing background pool, priority, timer, ownership and shutdown regressions
continue to run. The counter compiles unchanged through its low-priority timed
metrics API; dedicated consumers execute in the focused check runner. No broad
stress/performance, IME, accessibility, audio or other-platform qualification is
claimed.

#### Lifetime and threading

Each engine holds at most eight session records and 64 explicit session owner
leases. A session starts its own standard-library Thread, separate from the
two shared pool workers, and waits on a FIFO condition-variable queue. Markers
carry the existing checked job slot/generation. At most 64 jobs are admitted
across shared and dedicated execution together. Initial/self/external/timed
scheduling routes through the immutable job session pointer.

Session owners are main-thread values. Assignment aliases a lease; clone creates
an independent one; take/release consume caller values explicitly. A task does
not implicitly keep its session open. Last session release or explicit cancel
marks matching jobs/timers cancelled, wakes the worker and joins it. Queued/
claimed/running job allocations remain live until their worker entry retires.
Session storage remains pinned by owner leases and uncollected job references,
including during reentrant release from owned-input disposal. Ready results
already published into ordinary tasks need no session storage.

Retained job input and unclaimed output dispose on the app thread. Explicit
worker clone/replacement/take operations retain their existing CPU-data rules.
No automatic worker initialization/disposal of arbitrary thread-bound user
resources is provided; session-local managed resource APIs remain separate work.
Only the standard-library temporary allocation environment is initialized and
destroyed with the worker thread. Running callbacks still require cooperative
return; there is no forced interruption or finite close-time guarantee.

App/background close checks live session leases before unlinking the engine.
Release/cancel session roots and release/cancel tasks in their explicit ownership
order; App.cancel_tasks can retire captures owning session leases. App storage
must outlive all session handles, including aliases. BackgroundWaker values keep
their separate pointer-free post-shutdown rejection contract. No Send, Arc,
implicit destructor, enforced move, general thread-safety, panic-unwind or memory-
safety guarantee is claimed.


## validation-t63

### T63: managed dedicated-session local resources

Executed headlessly on Windows x64, 2026-11-10. A typed worker initializer can
now create session-local state and retain it across jobs/polls. Retained local
state disposes on that same dedicated thread before it exits. CPU seed and job
input/result ownership remain separate. Realtime/audio, concrete device resource
qualification and broader scheduler/context facades remain open.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real standard-
library threads and the test completion-signal adapter. They do not link project
Win32 window, DirectWrite or wgpu backends and do not establish macOS/Linux
support. `tools/check.ps1 -Headless` passes generated-source/data/ABI checks,
five tooling tests, private fake native-adapter tests, optimized checked/
unchecked C3 suites and 31 intended compile-time rejections. Six new fixtures
reject copying declared disposable seed/local values through startup open/seed
read, initializer local read/set and per-job local read/set. Final native
application/check binaries are rebuilt with compiler checks enabled.

`tests/unit/session_local.c3` executes:

- Heap-backed local resources record their construction thread; clone, explicit
  replacement and final disposal check that same native worker identity.
  CPU seed clones clean up on their explicit worker owner, while accepted seed
  storage cleans up on the app thread after joined local teardown.
- Fault before construction, fault after partial local adoption and success
  without installing state return failures without publishing a session owner.
  Partial local cleanup completes before failed open returns. Caller seed
  ownership/value remains available for retry or explicit disposal.
- A failed initializer's saved token rejects on retry even after the fixture
  simulates reuse of its OS thread ID. This regression failed before reserving
  session generation at native thread startup rather than owner publication.
- Startup seed/local type mismatches reject before casts/mutation. Main-thread
  startup/local access rejects. Startup scope expires before later jobs and
  before teardown; local job scopes expire before another callback/poll and
  before final worker resource disposal.
- Explicit clone, failing clone, replacement, take/uninitialized status and
  re-adoption preserve ownership. Local clone/disposal blocks reentrant local,
  job input, result and timer mutations; failed clone releases its guard. Seed
  clone and initializer replacement cleanup also reject reentrant adoption.
- Local values persist across jobs and three same-thread self/timer future
  polls. Ready output remains usable after managed-session shutdown.
- Running cancellation retains local resources until the active callback
  returns, skips queued local access, then disposes state before joined close
  returns. Accepted seed cleanup rejects recursive app teardown through the
  normal app mutation guard.
- Shared-pool and unmanaged-session work cannot obtain managed local state.
  Plain-value seed/local open, read and set also execute end to end.

All existing entity, task, timer, priority, dedicated, ownership, rollback and
shutdown suites continue to run. Counter compilation remains verified through
existing APIs; managed consumers execute in the check runner. No interactive
window/input/GPU review, broad stress/performance, IME, accessibility, audio or
other-platform qualification is claimed.

#### Startup, scope and ownership

session_local::{Seed,Local} builds private typed capture storage and starts the
dedicated worker with an initializer. Managed open waits for ordinary callback
success/failure under the engine condition variable. Only success publishes a
Dedicated owner and clears an adopted caller seed. Failure stops/joins the
thread before freeing capture storage; its seed alias is not disposed because
the caller retains ownership. Callback side effects outside these managed values
are not rolled back. The thread-started generation is reserved even on failed
startup because an initializer may have exposed a scope token.

Initializer access validates worker TLS, app/engine/session generation and seed/
local types before pointer use. Later session_state::{Local} contexts validate
the current background job/poll token and local type. Copied contexts retain
nothing and expire at their respective callback boundary. No local resource
pointer is exported by the public context API; trusted typed adapters can access
checked payloads under the same explicit conventions as other resources.

One local value is retained per managed session. Generic copying rejects
declared dispose types. clone_owned invokes an explicit clone; take transfers
responsibility and leaves uninitialized state; adopt installs an explicit value
and clears its source. A worker-local busy guard excludes reentrant state/input/
result/timer mutation during clone/replacement cleanup and resets on ordinary/
fault exit. Explicit clones/taken values still require caller cleanup on a
suitable thread; the framework cannot inspect nested ownership or stop callers
from exporting inappropriate thread-bound values in results.

Retained local disposal runs after all session callbacks have returned/skipped,
before standard-library temporary allocation teardown and native thread exit.
Joined main-thread reclamation then disposes accepted seed storage under the app
mutation guard. Existing queued/running job pins, owner leases and ready task
result lifetimes remain in force. Initializers and running callbacks must return;
there is no forced interruption, finite startup/close guarantee or panic-unwind
cleanup claim. No Send, Arc, implicit destructor, enforced move, OS sandbox or
general memory/thread-safety guarantee is inferred.


## validation-t64

### T64: delayed task rendezvous

Executed headlessly on Windows x64, 2026-11-10. A typed receiver Task can now be
created before its source Task is available. An explicitly owned Sender accepts
one Task handle, including from another thread. The app pump validates that
handle, waits for its result and transfers the result to the receiver. Receiver
cancellation or detach is remembered for a source delivered later.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with real standard-
library threads and the test completion-signal adapter. They do not link the
project window, DirectWrite or wgpu backends or establish native macOS/Linux
support. `tools/check.ps1 -Headless` passes generated-source/data/ABI checks,
five tooling tests, private fake native-adapter tests, optimized checked/
unchecked C3 suites and the existing 31 intended compile-time rejections. Final
native application/check binaries are rebuilt with compiler checks enabled.

`tests/unit/task_rendezvous.c3` executes:

- A gated real producer thread delivers a Task and wakes an app waiting on the
  completion signal. Producer clone/release operations execute there; ordinary
  Task status and receiver creation still reject on that thread. The app consumes
  the typed result after joining the producer. Late worker deliveries to both
  cancelled and detached receivers are also exercised.
- Waiting before delivery, early ready delivery and pending-child dependencies
  preserve batch ordering. Child completion wakes the receiver for the next
  batch. Child cancellation, failure and already-taken results propagate; last
  sender release without delivery stores a distinct abandonment failure.
- Last receiver release cancels its owned child lease; detach releases that
  lease with detach disposition. Both orders relative to delivery execute. An
  independent child clone survives receiver cancellation. Heap-backed results
  verify app-thread disposal exactly once after cancellation, result take and
  unconsumed receiver release.
- Sender assignment aliases one lease; explicit clone/take/release preserve
  ownership. Live sender roots prevent engine/app close. Duplicate and foreign-
  app deliveries preserve the caller's source. Wrong result types and stale task
  generations fail on the app thread before casting or releasing a replacement.
- Self and two-receiver relay cycles terminate. A cycle with both external Task
  owners transferred away also retires every internal lease. This does not
  detect arbitrary dependency deadlocks in user future callbacks.
- Sender/cell exhaustion and exhausted generations preserve task lease/journal
  counts. A full dependency table faults the receiver and releases its child.
  Sender slot/cell reuse and lookup after engine shutdown reject stale aliases.
  Joined engine shutdown cancels receivers and drains transferred tasks before
  freeing transport storage. Explicit task cancellation also drains late delivery.

Existing ownership, task, worker, timer, priority, dedicated-session and managed-
local suites continue to run. No interactive window/input/GPU review, broad
stress/performance, IME, accessibility, realtime/audio or other-platform
qualification is claimed.

#### Ownership and thread boundary

Private per-engine transport has 64 rendezvous cells and 128 sender leases.
Sender identities contain checked directory/lease generations rather than an
App pointer. Directory then engine locking pins transport during producer
methods. Active sender owners block engine teardown; stale lookup after engine
retirement never dereferences the old App.

deliver transfers the opaque Task token and clears its source only on successful
publication. It compares copied app identities without reading the app task
registry. Validation of the actual Task lease/result type happens later on the
app thread. A forged or already-released same-app token can therefore be accepted
into transport and subsequently fail the receiver. Failed delivery retains the
source. Callers must explicitly arrange exclusive ownership of the transferred
value; aliases do not retain and must not be used concurrently.

The normal foreground Task poll performs typed result transfer, dependency
registration and failure propagation. Cancel/detach disposition lives in the
transport after the receiver's state is released, so late delivery can release
or detach the source on the app thread. User cleanup runs outside the transport
lock under the app mutation guard. Notification scanning and completion-signal
reset share the publication mutex, preserving later producer wakeups.

The last sender release before delivery fails a waiting receiver rather than
leaving it pending indefinitely. Closing an app still requires explicit release
of all ordinary Task and Sender owners; cancel_tasks can drain internal task
ownership first. Public APIs provide no Rust Future syntax, Send/Arc, implicit
destructors, enforced moves, memory safety, panic-unwind cleanup or general
thread-safe Task access guarantee. The pinned upstream rendezvous is an internal
scheduler facility; this C3 surface is an explicit ownership adaptation.


## validation-t65

### T65: reversed row and column layout

Executed headlessly on Windows x64, 2026-11-10. Containers now support reversed
main-axis placement through reverse(bool), row_reverse and column_reverse.
Sizing and wrap line membership still follow declaration order. Vertical
scrolling exposes a negative minimum when reversed columns overflow above
their initial content edge, making that content reachable.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. These run shared
core/UI checks with test platform adapters, without project window, DirectWrite
or wgpu backends; their success does not establish native macOS/Linux support.
`tools/check.ps1 -Headless` passes generated-source/data/ABI checks, five tooling
tests, private fake native-adapter checks, optimized checked/unchecked C3 suites
and the existing 31 intended compile-time rejections. Native application/check
binaries are rebuilt with compiler checks enabled at the end.

`tests/unit/reverse.c3` executes:

- Both axes, nonzero viewport origin, padding/gaps and start/center/end/space-
  between justification. START/END remain flow-relative in this C3 API; cross
  alignment remains physical and independent of main-axis reversal.
- Weighted grow/shrink, constrained freezing, percentage bases and unshrunk
  overflow. Sizes are resolved before positions are assigned from the far edge.
- Source-order wrap line formation in each axis, unchanged cross-line direction,
  and responsive intrinsic height propagation through a nested reversed wrapper.
- Relative offsets after flow placement; absolute children retain physical
  insets and remain excluded from intrinsic/flex/gap calculations.
- Declaration paint order, overlapping topmost hits and Tab order. Direction
  changes preserve keyed identity/focus while committed hit geometry changes.
  Aborted changes, invalid noncontainer reverse flags and reverse coordinate
  overflow preserve the prior committed paint/hit/focus/identity state.
- Negative leading scroll bounds, initial zero offset, signed clamp/residuals,
  complete content reachability and exact clipped hit geometry. Negative offsets
  persist through keyed rebuilds; candidate clamps publish only on commit.
  Content shrink and switching to forward flow clamp into the new valid range.
- Nested reversed/forward scrollers consume the same signed physical distance
  from deepest target outward. Negative and positive residual routing execute;
  stale hit maps reject between motion and rebuild.

Existing layout/wrap/position/scroll/input, resource and task suites also run.
No interactive window/input/GPU review, broad stress/performance, accessibility,
IME or other-platform qualification is claimed.

#### Direction and scroll contract

The existing row/column axis is retained, with a copied reverse flag. Normal
row/column selection clears that flag; call reverse after selecting an axis, or
use the explicit row_reverse/column_reverse helpers. Reverse is only admitted on
a container. The original bounded flex/line sizing algorithms are reused;
placement subtracts each resolved main size from a cursor at the content end.
Justification consumes free space measured from that end. Relative positioning
then applies its physical offsets; absolute positioning is unchanged.

Children are not reordered. Paint/hit precedence, focus order, key paths and
per-line membership retain their existing declaration order. Reverse affects
neither cross-axis line stacking nor text direction. RTL, wrap-reverse, grid,
margins, broader flex sizing and full CSS/Taffy behavior remain open.

ScrollInfo now includes minimum alongside offset and limit. Positive vertical
distance still moves content up. A reversed column may have a negative minimum;
negative distance moves content down toward leading overflow. Ordinary forward
containers retain minimum zero. Existing positive overflow remains independently
represented by limit. Signed offsets/ranges are candidate state until commit,
and the same translated/clipped bounds feed paint and hit testing. Horizontal
scrolling is still unimplemented; reversed-row horizontal overflow is not
claimed reachable through vertical scrolling.


## validation-t66

### T66: reversed wrap-line direction

Executed headlessly on Windows x64, 2026-11-10. wrap_reverse places the first
source-order line at the content cross end and later lines toward the cross
start. It composes with either main-axis direction. Physical and flex-relative
cross alignment are distinct, and no_wrap explicitly clears wrapping state.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with the test
platform adapters. They do not link project window, DirectWrite or wgpu backends
or establish native macOS/Linux support. `tools/check.ps1 -Headless` passes
generated-source/data/ABI checks, five tooling tests, private fake native-adapter
checks, optimized checked/unchecked C3 suites and the existing 31 intended
compile-time rejections. Final native application/check binaries are rebuilt
with compiler checks enabled.

`tests/unit/wrap_reverse.c3` executes:

- Both axes with nonzero viewport origin, padding, item/line gaps and independent
  main reversal. Source-order membership and sizing are preserved while line
  placement starts at the far cross edge. wrap restores forward cross direction;
  no_wrap clears both wrap flags and line gap.
- Physical START/END, FLEX_START/FLEX_END, CENTER and fixed-size STRETCH fallback
  on both axes. Per-item overrides remain independent of inherited alignment.
  Content stretch clamped by a maximum aligns at reversed flex start. Ordinary
  nonwrapped flex-relative alignment also executes.
- Per-line weighted growth, nested responsive intrinsic height and transposed
  intrinsic width with both axes reversed. A constrained content wrapper retains
  its bounded height while exposing only its actual leading overflow to scroll.
  Relative offsets apply after placement; absolute children keep physical insets
  and do not affect line planning.
- Declaration paint and Tab order, final paint/hit agreement and keyed identity/
  focus across wrap-direction changes. Aborted changes preserve committed output.
  Forged flags, noncontainer wrapping, negative line gaps and cross-coordinate
  overflow fail without publishing new geometry, identity or focus.
- Reversed-row-wrap negative scroll minimum, physical signed movement, exact
  clipped hits, full leading-content reachability and same-sign clamp residuals.
  Keyed offsets persist through rebuilds. Candidate shrink clamps publish only
  on commit; switching to normal wrap/no_wrap updates the range transactionally.
  Nested reversed-wrap and forward scrollers consume negative and positive
  residuals from the deepest visible target outward.

Existing reverse-main, layout/wrap/position/scroll/input, ownership and task
suites continue to run. No interactive window/input/GPU review, broad stress/
performance, accessibility, IME or other-platform qualification is claimed.

#### Direction and alignment

Copied container flags represent main reversal and wrap reversal independently.
The bounded source-order line/flex planner is unchanged. Placement begins at the
cross end and subtracts each natural line extent and gap. The existing responsive
intrinsic reconciliation still propagates natural cross extents through content
ancestors before publication.

Align.START/END retain physical cross-edge meaning. New FLEX_START/FLEX_END
follow the wrap cross direction. CENTER is unchanged. STRETCH first applies
existing content-only constrained sizing, then any remaining space falls back
to flex start. This distinguishes a bounded stretched child from a child that
actually fills its line. Justify.START/END remain flow-relative on the main axis.

Vertical leading overflow is enabled for reversed-row wrapping as well as the
existing reversed-column main flow. It uses the same finite signed minimum,
candidate clamps and translated paint/hit bounds. Positive distance still moves
content up. No new platform ABI or native input behavior is introduced.

Line membership, declaration paint/hit precedence, keyboard traversal and keyed
paths are not reordered. RTL, align-content distribution, horizontal scrolling,
margins/grid and full CSS/Taffy flex sizing remain open. The pinned GPUI style
types motivate selected behavior; their layout engine is not copied.


## validation-t67

### T67: wrapped-line distribution

Executed headlessly on Windows x64, 2026-11-10. Element.align_content(LineAlign)
now distributes wrapped lines within available cross space. Supported values
are physical START/END, FLEX_START/FLEX_END, CENTER, STRETCH, SPACE_BETWEEN,
SPACE_AROUND and SPACE_EVENLY. The default FLEX_START preserves prior layout.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. These checks do
not establish native macOS/Linux support. `tools/check.ps1 -Headless` passes
generated-source/data/ABI checks, five tooling tests, private fake native-adapter
checks, optimized checked/unchecked C3 suites and the existing 31 intended
compile-time rejections. Final native application/check binaries are rebuilt
with compiler checks enabled.

`tests/unit/line_alignment.c3` executes:

- All nine distributions on both axes, all combinations of main/cross reversal,
  distinct physical/flex-relative edges, unequal natural line extents and
  explicit gaps. Main placement and source-order membership remain independent.
- Empty and single-line wrapped containers, nowrap, and cross overflow for each
  distribution. A single line centers for around/evenly, while between falls
  back to flex start. Negative free space is clamped to zero under this engine's
  existing bounded overflow policy; gaps never become negative.
- Fractional between/around/evenly spacing over three unequal lines. Free-space
  shares add to explicit gaps without rounding positions to whole pixels.
- Line-box stretch before item stretch. Explicit pixel/percentage item sizes
  remain fixed; content item stretch honors max constraints and uses final
  line extent for reverse flex-start fallback. Nested natural content height
  and transposed width exclude allocated free cross space.
- Nonzero viewport origin, padding, absolute-child exclusion, final paint/hit
  geometry and declaration focus order. Committed changes preserve keyed
  identity/focus; aborted changes retain prior geometry and input targets.
- Invalid alignment from test-forged underlying storage rejects in checked and
  unchecked builds. C3's checked enum casts are intentionally bypassed only in
  this malformed-value fixture. Coordinate overflow also fails before
  publication; both paths preserve committed paint/hit/identity/focus state.
- Overfull reverse-wrapped lines retain signed leading scroll extent. Motion
  uses existing signed deltas/stale-hit rejection. A later nonoverflowing
  distribution/range change clamps its candidate offset only when committed.

Existing wrap/reverse/position/scroll/input, ownership and task suites continue
to run. No interactive window/input/GPU review, broad stress/performance,
accessibility, IME or other-platform qualification is claimed.

#### Natural and allocated cross space

The line planner first resolves source-order main sizes and natural line cross
extents. Free cross space is the nonnegative remainder after those extents and
explicit line gaps. STRETCH divides it equally among line boxes before existing
content-only constrained item stretching. Other modes return a starting offset
and/or extra inter-line spacing; reverse-cross placement interprets physical and
flex-relative edges distinctly. No child links or paint/focus order change.

Intrinsic wrap measurement uses an unallocated cross dimension. Thus line
stretch does not turn assigned free space into natural content size. Existing
bounded responsive reconciliation still propagates final natural extents through
content ancestors. No-wrap ignores line distribution. Main-axis justification,
relative offsets, absolute physical insets and candidate scroll publication keep
their existing contracts.

This is an original bounded C3 adaptation of selected pinned GPUI style values.
Default placement, clamped-overflow and intrinsic rules remain explicit C3
policies. Margins/grid, RTL, horizontal scrolling, broader flex sizing and full
CSS/Taffy layout behavior remain open.


## validation-t68

### T68: physical margin edges

Executed headlessly on Windows x64, 2026-11-10. Elements now accept copied margin
values for all four physical edges: signed pixels, percentages and auto. Outer
sizes participate in intrinsic measurement, flex distribution, wrap planning and
scroll extents. Painting and hits retain the visible border box.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. These do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and the existing 31 intended compile-time
rejections. Final native application/check binaries are rebuilt with compiler
checks enabled.

`tests/unit/margins.c3` executes:

- Asymmetric physical edges on rows/columns with either main direction. Adjacent
  margins add without collapsing and retain explicit gaps. Percentages on every
  edge use parent content width. Negative pixel margins allow overlap without
  changing clipping or declaration paint/hit precedence.
- Intrinsic outer main sums/cross maxima before parent padding, and responsive
  wrapped extents through content-sized ancestors on both axes. Unresolved auto
  margins contribute zero to intrinsic size.
- Grow and shrink account for fixed margins. Border-sized shrink weights and
  min freezing remain intact; fixed margins do not shrink after border sizes
  reach zero. Trailing margin overflow remains scrollable.
- One/two main-axis auto edges distribute post-flex free space before
  justification in both axes/directions. Growth precedes auto allocation;
  constrained growth leaves its residual for auto margins. Overflowing main auto
  margins remain zero.
- Cross auto overrides inherited alignment and prevents content stretch. Both
  auto sides center a natural label. Overflow fallback retains the physical
  leading edge. Line/item stretch subtracts numeric margins before constraints,
  including reverse flex-start fallback after a max clamp.
- Relative offsets move the final margin box without changing reserved flow
  space. Absolute opposing insets stretch border size inside margins; opposing
  anchors also resolve auto margins independently of parent direction. Root
  viewport geometry ignores its own margins.
- Outer main sizes drive wrapping; outer cross sizes drive line extents. Leading
  and trailing margins contribute to signed reverse/forward scroll bounds.
  Keyed offsets survive rebuilds and exact clipped border hits match final paint.
  Margin shrink clamps candidate range/offset only on commit.
- Margin space is blank/noninteractive. Committed margin changes retain keyed
  identity/focus while updating geometry; aborted changes preserve output.
  Test-forged margin kind, nonfinite values, percentage multiplication overflow
  and negative-margin stretch overflow fail before publication, including with
  compiler checks disabled. Invalid arithmetic cannot be concealed by max bounds.

Existing layout/reverse/wrap/position/scroll/input, image/resource and task suites
continue to run. No interactive window/input/GPU review, broad stress/performance,
accessibility, IME or other-platform qualification is claimed.

#### Values, sizing and placement

Margin has PIXELS/PERCENT/AUTO kinds. margin_px, margin_percent and margin_auto
construct values. Element.margin sets all edges; margins accepts a Margins value;
margin_x/y and margin_left/top/right/bottom refine copied edges. Margins are
physical, independent of main/wrap reversal. All percentage edges resolve against
the direct parent's content width. Percentage/auto contributions are zero during
intrinsic measurement; cyclic percentage sizing is not a full CSS sizing claim.

Private resolved edges use double intermediates, with finite/range checks before
float geometry is published. Numeric margins are outside the existing border
size/min/max contract. Flex shrink weights remain based on border size, while
outer sizes determine line breaks and available free space. Negative margins can
reduce outer size and create overlap. Margin collapse is not applied to flex
items. Main auto edges share positive residual after flex sizing, then consume
it before justification. Cross auto excludes stretching/alignment and resolves
against the final line extent. Overflow fallback retains physical leading
readability. Numeric cross margins are subtracted before constrained stretch.

Reverse placement consumes the appropriate physical leading/trailing edges.
Relative offsets apply afterward. Absolute size/position uses the existing direct
parent content containing block, excluding margins from opposing-inset stretch;
auto margins resolve when both anchors are present and otherwise remain zero.
The existing absolute/static-position policy is not full CSS containing-block
behavior. Root viewport bounds remain authoritative.

Visible border edges and outer margin edges both contribute to direct-child
vertical scroll envelopes, so negative/auto margins cannot hide visible overflow.
Forward containers retain their existing zero minimum; reversed column/row-wrap
leading overflow uses signed minima. Margin space never enlarges a quad, hit,
focus outline or child content box. Existing candidate publication, keyed state
and declaration paint/focus order remain intact. Writing modes/RTL, grid,
horizontal scrolling and broader CSS/Taffy sizing remain open.


## validation-t69

### T69: two-axis scrolling and horizontal wheel input

Executed headlessly on Windows x64, 2026-11-10. Containers now opt into horizontal,
vertical or both scroll axes. Typed scalar/vector requests preserve independent
signed ranges and residuals. Windows horizontal-wheel packets pass through the
private adapter without changing prior event IDs or native packet layout.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. These do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and the existing 31 intended compile-time
rejections. Final native application/check binaries are rebuilt with compiler
checks enabled.

`tests/unit/scroll_xy.c3` executes:

- Independent x-only/y-only queries and disabled-axis pass-through. Keyed x
  offsets survive rebuilds, while shrink or axis disable clamps only on commit.
  Aborted candidates retain prior ranges, offsets, paint and input geometry.
- Signed leading ranges for reversed rows and reversed wrapped columns, complete
  leading-content reachability, direction-change clamps, trailing margins and
  positive/negative clamp residuals.
- A diagonal request consumes both axes before marking geometry stale. Invalid
  second components preserve both offsets. A later scalar request rejects until
  rebuild. Layout remains unscrolled; prepaint translates descendants while the
  scroller itself stays fixed. Both signs clamp independently.
- Nested x-only, y-only and both-axis scrollers pass each remaining component to
  eligible ancestors. Saturated inner axes retain their own offset while outer
  axes consume residuals independently. Test-forged stale ancestor identity and
  malformed parent cycle fail before staged offsets publish.
- A diagonal image crop remaps both UV axes. Legacy glyphs, rounded geometry,
  focus outline and hit bounds share the same viewport clip. Original translated
  rounded-shape coordinates remain intact. GPU scene validation executes on
  those CPU-generated values without presenting GPU frames.
- Large x offsets expose float quantization: accepted distance is bounded by the
  actual float input, preserving residual sign even if stored offset movement
  rounds up by an ULP.
- Fractional horizontal wheel dispatch, sign, standalone-modifier suppression
  and pending-chord cancellation. Consumed horizontal motion cancels held
  pointer/key activation and suppresses stale pointer release.

`tests/platform/windows/wheel_packets.c` executes the helper used by the real
window procedure with a fake coordinate service. It verifies mixed vertical/
horizontal event order, appended kind 20, negative screen coordinates, client
conversion, signed fractional detents, copied modifiers, no text/ticket fields
and unchanged output on conversion/admission failure. It creates no window and
sends no messages or input. The Windows C3 normalization suite verifies copied
mixed-axis packets and whole-batch rollback after malformed later wheel data.

`tests/platform/windows/text_field.c3` additionally uses actual DirectWrite CPU
shaping/rasterization to verify that diagonal container movement translates a
focused field's caret and text-hit coordinates together. The copied composing
IME target matches that translated clipped caret; no IME API is invoked by this
fixture. Stale caret queries reject between motion and rebuild.

Existing vertical scroll/layout/input, ownership and task suites continue to run.
No real wheel device, live message delivery, interactive window/input/GPU review,
touch/precision gestures, broad stress/performance, accessibility, real IME or
other-platform qualification is claimed.

#### Values, routing and geometry

Element.scroll_x/scroll_y opt into independent axes; scroll_xy enables both.
scroll_info remains vertical and scroll_info_x returns the horizontal
ScrollInfo { offset, limit, minimum }. Tree.scroll retains its scalar y contract;
scroll_horizontal is its x counterpart. scroll_by accepts ScrollDelta { x, y }
and returns ScrollResult2D with componentwise consumed/remaining values.
Positive x/y pixels move content left/up. A disabled axis passes its distance.

Routing begins at the deepest visible scroll region under the pointer. Each
axis consumes only within its own range, then passes residual along the same
ancestor chain. Offsets stage locally until the whole request validates. Any
accepted motion cancels held activation, invalidates the app and blocks further
geometry input until successful commit. Runtime guards remain ordinary branches
with compiler checks disabled.

Direct-child border and margin envelopes measure both ranges, including signed
leading horizontal overflow for reversed rows/column wrapping. Candidate clamps
and cumulative x/y translation feed common clips, paint, text/image origins,
focus and hits. Axis disable resets only that candidate axis; root own offsets
translate descendants, not the root box. There are no new retained resource
owners or raw platform handles in these public values.

Input.Kind.WHEEL_HORIZONTAL appends to prior ordinals. Its delta remains signed
detents: Windows positive horizontal rotation scrolls right, while the existing
vertical convention remains positive-up. Tree.dispatch maps each detent to
48 pixels with the appropriate axis/sign, retaining prototype sensitivity rather
than claiming native line/page settings. The private helper validates metadata,
uses signed screen coordinates and publishes only after client conversion.
Programmatic scroll handles/reveal, axis latching, momentum, touch/precision
packet behavior, richer masks and complete upstream scroll propagation remain.


## validation-t70

### T70: owned scroll handles and queued reveal

Executed headlessly on Windows x64, 2026-11-10. Applications can create a scroll
handle before layout, track a container, queue offsets/item reveals and retain
state across bindings. Nested keyed reveal processes inner containers before
outer ones. Requests and geometry publish together on successful frame commit.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters, without project window, DirectWrite or wgpu backends. They do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
The new scroll_resource_copy fixture rejects copying the owned adapter payload
through generic lease read. Final native application/check binaries are rebuilt
with compiler checks enabled.

`tests/unit/scroll_handles.c3` executes:

- Prebind item requests, explicit owner clone/take/release, checked weak upgrade,
  assignment alias retirement and independent tree binding pins. App/registry
  close prechecks ownership. Tree close releases the final pin; external owners
  can retain copied state after unbinding.
- Set-offset/top/bottom requests, disabled-axis clamps and signed reversed
  ranges. Pending requests do not change committed offsets/geometry before a
  successful frame. Abort and a fault after prepaint preserve the request and
  prior snapshot while releasing staging reservations/pins.
- Index requests intentionally follow current declaration order and remain
  pending if the index is not yet present. Keyed requests follow identity through
  reorder; omission reports STALE_ELEMENT and consumes that request at commit.
  A later generation cannot inherit stale reveal authority.
- Nearest/start/center/end alignment on both axes. Oversized nearest targets
  align physical start and remain stable on repeated requests, matching the
  reviewed pinned GPUI policy.
- Nested keyed reveal queues all tracked ancestors. Inner candidate offsets
  settle before outer target projection, revealing the same descendant through
  independent x/y viewports. Exhausted ancestor revision rejects before any
  selected handle is queued. Outside-subtree targets reject.
- Rebinding retains handle-owned offset, clamped to the new container's range.
  This regression failed before seeding a new binding from retained handle state.
  Detaching after wheel input retains the latest logical offset but rejects stale
  geometry until republished.
- Active frame reservations reject request mutation, including a frame whose
  candidate omits the previously bound tracker. The latter regression failed
  before checking bound-tree active state as well as capture reservations.
  Duplicate trackers, foreign apps, foreign wrapper/token pairing, moved
  registries, wrong thread, invalid offset/alignment, object/lease capacity and
  stale weak reuse reject without publishing a new binding/request. Combined
  tracker/image admission preserves image capacity when tracker capture fails;
  an image failure releases an already reserved scroll capture.
- Aborted queued scrolling preserves held activation on committed geometry;
  committed scrolling cancels it even when keyed focus stays visible. Ordinary
  wheel offsets remain queryable while geometry methods reject stale layout.

`tests/platform/windows/text_field.c3` uses actual DirectWrite CPU shaping to
verify queued handle offsets move the focused caret and copied IME target
together. An aborted request preserves the old caret and pending offset. These
checks invoke no native input/IME mutation or window creation.

Existing scroll/layout/input, image/resource and task suites continue to run.
No live window/input/GPU review, real wheel/gesture/touch, accessibility, real IME,
broad stress/performance or other-platform qualification is claimed.

#### Ownership, requests and publication

ScrollRegistry attaches to an App and owns an address-stable lease registry:
64 handle objects, 256 leases. Each handle's private state is heap allocated.
Handle assignment aliases a lease; clone creates a separate owner; take clears
its source; release and checked weak upgrade are explicit. Registry/app storage
must outlive handles and be closed explicitly. Runtime app/thread/identity checks
remain ordinary branches. These conventions supply no implicit destructor,
compiler-enforced move, Arc, memory-safety or general thread-safety guarantee.

track_scroll captures an independent frame pin. A resource reserves one active
candidate, and one committed tree binding owns a separate pin. Successful commit
transfers the candidate pin into the new binding; omission/tree close releases
old pins. Request mutation is blocked during relevant active frames, while
ownership clone/release and copied committed-state reads remain available.

One latest queued request is retained per handle. Prepaint first seeds new
bindings from handle-owned position and clamps ranges, then applies requests
from inner to outer containers using fresh layout and candidate offsets. Index
requests address direct declaration children; keyed requests may address deeper
descendants. Tree.reveal queues each tracked ancestor atomically. Only commit
updates snapshots and consumes applicable requests; failures/abort retain them.
Missing indices wait for later content; stale keys report an error rather than
waiting to redirect to a new generation.

Logical offset/range metadata is separate from world geometry. info/offset reflect
current keyed positions, including wheel movement before rebuild. bounds and
child_bounds return copied committed geometry and reject stale layout. Detached
stale geometry remains unavailable until another successful binding publishes
it. No raw pointers into handle payloads are exported by these public methods.
Requests clamp to supported ranges and do not promise visibility through
unscrollable clips or undersized viewports. Logical/visible item-index helpers,
virtualized lists, scrollbars, gesture policy and full upstream facade parity
remain open.


## validation-t71

### T71: scroll position queries and logical anchors

Executed headlessly on Windows x64, 2026-11-10. Scroll handles now expose physical
edge-item indices, signed logical anchors and strict local visible indices.
Queued anchor restoration keeps an item-relative edge position across layout
changes, using the existing commit-only request path.

#### Verification

`tools/check-portable.ps1` and `-Unchecked` pass sequentially with test platform
adapters and no project window/DirectWrite/wgpu backend linkage. They do not
establish native macOS/Linux support. `tools/check.ps1 -Headless` passes generated-
source/data/ABI checks, five tooling tests, private fake native-adapter checks,
optimized checked/unchecked C3 suites and the existing 32 intended compile-time
rejections. Native application/check binaries are rebuilt with compiler checks
enabled at the end.

`tests/unit/scroll_queries.c3` executes:

- Top/bottom and left/right queries with nonzero viewport origin, both axes and
  reverse flow. Logical anchors report the signed child-edge displacement from
  the viewport edge. Maximum offsets retain physical signed range conventions.
- Strict rectangular local visibility in declaration order, partial children,
  opposite-edge contact exclusion, overlapping and cross-axis-offscreen children.
  A short caller slice retains every previous element; unused output tail stays
  untouched on success.
- Empty unbound/committed lists return zero edge index/offset and no visible
  writes. Unsorted absolute children use interval coverage and physical following-
  child fallback in gaps, independently of declaration order.
- Leading and trailing anchor restore across preceding size changes on both axes
  and reversed flow. The orthogonal axis stays unchanged. Aborted frames retain
  old offsets/anchors and pending restore requests; commit preserves the saved
  item-relative position. Future indices wait, and impossible positions clamp.
- Stale geometry rejects edge/logical/visible queries without touching caller
  output. Forged axes/edges, nonfinite anchors and wrong app thread reject with
  runtime guards; invalid restore retains request revision and pending state.

Existing ownership, layout, handle, input and native text suites continue to run.
No live window/input/GPU review, gesture/touch, accessibility, real IME, broad
stress/performance or other-platform qualification is claimed.

#### Query and restoration rules

edge_item(axis,edge) reads committed local geometry. top/bottom/left/right_item
are convenience methods. Leading coverage uses [start,end), trailing coverage
uses (start,end]. Multiple covering children choose the first declaration index.
In gaps, the physically closest following child is chosen; if none follows, the
furthest preceding edge wins. Empty content returns index zero. This bounded
scan supports unsorted/reversed/wrapped/overlapping layouts without assuming the
sorted child geometry used by the pinned upstream binary search.

visible_items fills a caller-owned uint slice with indices whose positive-area
border rectangles intersect the full local viewport in both axes. Capacity is
checked before writes. This is local rectangular visibility, not occlusion,
ancestor clipping or global window visibility. Edge queries can identify a
following child outside the viewport when the physical edge lies in a gap.

logical_position and its top/bottom/left/right convenience methods return a
copied ScrollAnchor { index, offset }. Offset is signed child edge minus viewport
edge, computed with double intermediates and checked float range. restore_anchor
queues an index/offset plus axis/edge; fresh prepaint geometry restores that
relationship on the selected enabled axis before commit. It follows index
semantics, not keyed identity; use keyed reveal for identity-based targeting.
Missing future indices retain the request and range clamps can prevent exact
restoration. Virtualized list models, scrollbars, gesture policy and broader
scroll facade behavior remain open.


## validation-t72

### T72: fixed-height uniform list virtualization

Executed headlessly on Windows x64, 2026-11-10. This slice adds an actual element
that constructs visible/overscan row subtrees after viewport layout. It reuses
the existing owned scroll handle and transactional frame pipeline. The caller
supplies a fixed row height; this is not full upstream UniformList parity.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project window/DirectWrite/wgpu
backend and do not establish native macOS/Linux support. tools/check.ps1 -Headless
passes generated-source/data/ABI checks, five tooling tests, private fake native
adapter checks, native DirectWrite/WIC CPU tests, optimized checked/unchecked C3
suites and 32 intended compile-time rejections. The final application/check
binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_list.c3 runs in both portable and Windows suites:

- A million logical rows build four or five row wrappers/subtrees for a 60-pixel
  viewport. Full model count/range/child geometry and visible indices remain
  available. Overscan stays outside strict visible indices, and short output
  capacity leaves caller data unchanged.
- Direct jumps to index 500000, physical top/bottom, missing future indices,
  flipped order and resize with trailing anchor restoration. Retained visible
  indices preserve ElementId; omitted rows retire it. Wheel-like tree scrolling
  invalidates geometry until a rebuild selects the updated range.
- Shared paint/hit geometry at distant indices, nested tracked normal/virtual
  keyed reveal, and virtual lists admitted within other virtual rows then
  materialized independently. Their scroll origins, clipping and hit results
  account for cumulative rebased ancestor offsets.
- Inset-child START reveal with configured overscan zero reserves adjacent guard
  rows for exact alignment, so the final viewport remains fully materialized.
- Eight million fractional-height rows with a fractional world origin near a
  ten-million-pixel offset. Only three rows build; adjacent row hits preserve
  the fractional geometry. A nonrepresentable exact maximum rounds down while
  retaining the final row.
- Callback failure, caught failure and a painted-but-aborted frame retain old
  output/metadata/binding/offset and pending requests. Successful retry consumes
  the request only on commit. An old-tree key is consumed with a stale diagnostic
  after rebinding, without redirecting the replacement tree.
- Unmaterialized/directly populated lists and callback writes outside the row
  subtree reject. Callback layout entry is blocked. Visible-row and overscan
  capacity failures, zero height, sub-float-step row spacing and extreme finite
  extent/viewport precision reject through runtime guards.

Existing ownership, frame, layout, input, text and image regressions also run.
Large counts here are focused geometry checks, not stress/performance benchmarks.
No native window/input injection, clipboard access or GPU presentation is used.
Live scrolling, broad performance/correctness, accessibility, real IME and native
other-platform qualification remain unrun.

#### Scope

Frame.uniform_list admits the container and captures its handle. Initial layout
resolves the actual viewport and full extent. @uniform_rows resolves logical
requests and constructs only the selected physical range plus overscan, using
index-derived wrapper keys. After successful row layout, prepaint checks coverage
and publishes through the usual paint/commit path. Failed scopes remain
uncommittable; abort releases frame pins without consuming requests.

Materialized content still shares the prototype's 64 nodes, 4096 text bytes and
16-level path limit. Public offsets remain float values with explicit precision
limits. Rows fill the viewport width and have caller-supplied fixed height.
Representative measurement, variable heights, decorations, richer width/sizing
modes, scrollbar/gesture behavior and full upstream facades remain.

Pinned upstream source identity and adaptation scope are recorded in
[the port map](port-map.md#t72-fixed-height-uniform-lists).


## validation-t73

### T73: representative uniform-row measurement

Executed headlessly on Windows x64, 2026-11-10. Uniform lists can now derive their
row height from a selected representative element layout, then build visible rows
using that height. This extends the explicit-height T72 slice; it does not complete
UniformList or variable-height List parity.

#### Verification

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

#### Scope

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


## validation-t74

### T74: uniform-list horizontal sizing and scrolling

Executed headlessly on Windows x64, 2026-11-10. Uniform lists now support default
fit-list width and optional unconstrained natural/explicit content width. Rows
share the resolved width, with horizontal scrolling over the existing independent
axis pipeline. This extends T72/T73 and does not complete list parity.

#### Verification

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

#### Scope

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


## validation-t75

### T75: uniform-list Auto and Infer sizing

Executed headlessly on Windows x64, 2026-11-10. Uniform lists now distinguish
upstream-default Auto styling from explicit Infer preferred sizing. A bounded
controller reconciles representative width/height using one sample graph.
The full port, list facade and Taffy parity remain incomplete.

#### Verification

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

#### Scope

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


## validation-t76

### T76: keyed uniform-list decorations

Executed headlessly on Windows x64, 2026-11-10. Uniform lists can declare ordinary
element overlays and build them after model scroll/range resolution. Incremental
prepaint preserves identities while decoration children are appended. This does
not complete the list facade or the full port.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
Application/check binaries are rebuilt with compiler checks enabled at the end.

tests/unit/uniform_decoration.c3 executes:

- Strict logical visible range excluding overscan, padded viewport geometry and
  unchanged million-row model count/extent. Clipped negative/overflowing overlay
  rectangles paint and hit after rows; uncovered row input remains available.
- Large-offset local row bounds and retained decoration IDs while the materialized
  row set changes. Existing row/root IDs remain stable across incremental prepaint.
  Flipped logical ranges and empty-list callback suppression/retirement also run.
- Deferred reveal of an old decoration child, omission/stale authority and new
  generation on reappearance. A normal tracked outer ancestor reveals the overlay
  without subtracting the uniform owner's large model offset.
- Exact inset-child model reveal changes the final visible range and offset before
  decoration computation; context uses that result rather than the coarse row plan.
- Multiple roots built in different orders preserve child IDs and declaration
  paint/hit order. Shared image copies and text atlas entries survive repeated
  layout. Native Windows runs use actual DirectWrite here; portable runs use the
  bitmap fallback and do not claim native shaping.
- Nested scrollers and a virtual list inside a decoration, followed by its own
  decoration. Pending nested subtree slots preserve identity after the outer scope
  completes. Nested handle binding/offsets publish at commit; owner extent/count
  remain unchanged.
- Failed callbacks, painted abort and caught failure retain prior scene/identity/
  offset/pending request. A failed root cannot reenter and publish partial children.
  Unbuilt roots, out-of-scope mutation, duplicate keys and callback layout entry
  reject. Two-node namespace/root admission preflights capacity without consuming
  the final available node on failure.

Existing ownership, frame, text/image, layout and scrolling suites also run.
No interactive window/input injection, clipboard access or GPU presentation is
used. Real IME/accessibility, live scrolling, broad correctness/performance and
native other-platform qualification remain unrun.

#### Scope

Declare a root during BUILD, construct rows, prepaint the model, run its scoped
decoration builder, then prepaint again before paint/commit. The context uses
viewport-local geometry and a double-subtracted model row helper. Decorations
clip to the content viewport, follow ancestors and paint/hit after model rows.
The uniform owner's own model translation is represented through the context,
not applied twice to the decoration group.

Candidate allocation reserves old descendants under pending declared roots and
matches paths before issuing new IDs. Nested pending roots retain reservations;
omitted children retire. Final snapshots and request consumption publish only at
commit. Failed/early roots cannot reopen. Callback application side effects still
have no general rollback or purity guarantee.

Internal groups/roots, actual elements and pending slot reservations share the
64-node/4096-byte/16-level prototype budgets. Public offsets remain floats, with
normal runtime numeric/phase/thread/identity checks in both optimized modes.
Retained trait/entity callback facades, richer strategies, variable-height lists
and complete upstream parity remain.


## validation-t77

### T77: uniform-list vertical scroll strategies

Executed headlessly on Windows x64, 2026-11-10. Owned scroll handles now queue a
typed uniform-only vertical strategy with strict/non-strict behavior and row
offsets. This extends the existing generic reveal and uniform-list pipeline;
the full port and list facade remain incomplete.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
Final application/check binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_scroll.c3 executes:

- All four strategies against an already visible target in strict and non-strict
  modes. Top/center/bottom strict positions differ while non-strict requests keep
  the current eligible position; strict nearest retains an eligible target.
- Top/center row offsets, nearest edge selection, the pinned bottom placement and
  leading-offset eligibility behavior, zero/end clamps, a million-row model and
  uint::max row offset using bounded final positions.
- Flipped logical-to-physical target mapping with actual clipped row hit geometry.
  Oversized nearest follows leading-then-trailing selection, separately from
  generic reveal's existing oversized-start behavior.
- Every policy preserves a valid horizontal offset. Decoration context and a
  subsequent incremental prepaint observe the same resolved vertical position.
- A queued row offset uses newly measured height 30 instead of committed height
  20. Failed actual row construction and painted abort retain the old measurement,
  offset and pending policy; commit publishes the new height and position together.
- Visible-capacity failure preserves the queued policy and old model geometry;
  a valid retry applies the original strategy. Input between queue and render is
  read from the current keyed offset, so a non-strict request does not undo it.
- Prebind empty/missing future targets remain pending until count grows, then
  clamp/apply. Later generic offsets replace uniform requests and vice versa,
  without applying overwritten uncommitted coordinates.
- Aborted regular binding retains a prebind request; committed regular binding
  consumes it with NOT_UNIFORM_LIST. Already bound mismatch, forged strategy,
  wrong App thread, exhausted revision, active frame and retired copied lease
  reject without replacing the valid pending request. A retained owner applies
  that request after guard failures.

Existing lifetime, measurement, decoration, layout, input and text/image suites
also execute. No interactive window/input injection, clipboard access or GPU
presentation occurs. Live scrolling, real IME/accessibility, broad performance/
correctness and native other-platform qualification remain unrun.

#### Scope

UniformScrollOptions selects nearest/top/center/bottom with an optional strict
flag and row offset. A separate request kind preserves generic two-axis reveal
semantics. Uniform planning evaluates the policy using current keyed position,
fresh measured height and logical-to-physical mapping. Double arithmetic feeds
the existing finite range clamp; no horizontal movement is requested.

Eligibility and placement follow the pinned algorithm, including its leading
row-offset threshold and bottom target without an offset subtraction. The C3
future-index wait contract is retained. Queue/binding diagnostics and commit-only
consumption reuse explicit scroll leases and frame pins. Actual content remains
subject to the existing frame budgets and float-offset precision limits.
Retained handle facade, flipped viewport transition policy, variable-height lists
and complete upstream parity remain.


## validation-t78

### T78: flipped uniform viewport lifecycle

Executed headlessly on Windows x64, 2026-11-10. Flipped lists now seed their
initial viewport at the physical maximum and reflect direction changes from
committed layout history. The full port and list facade remain incomplete.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not establish native macOS/Linux support.
tools/check.ps1 -Headless passes generated-source/data/ABI checks, five tooling
tests, private fake native adapter checks, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked C3 suites and 32 intended compile-time rejections.
Final application/check binaries are rebuilt with compiler checks enabled.

tests/unit/uniform_flip.c3 executes:

- Initial flipped physical maximum with logical beginning visible, including
  visible indices and actual row hit geometry. A first painted abort leaves
  history unknown and cannot revive its candidate decoration authority.
- Direction changes between offsets 45 and 1855 for a 2000-pixel model/100-pixel
  viewport. The same logical span, row IDs, focus and horizontal offset remain;
  decoration context observes the reflected range. Live input updates reflection
  while the logical direction getter remains usable with stale world geometry.
- Simultaneous count/height/viewport changes use old committed dimensions, then
  clamp to the fresh range. A subsequent transition uses the newly committed
  measurement. A smaller fresh model also clamps the reflected value correctly.
- Physical offsets/endpoints, vertical anchors and typed logical strategies take
  precedence over the seed. Horizontal anchors preserve reflected y. Decoration
  reveal preserves it through incremental prepaint, and future indices can wait
  while direction commits, then resolve after growth.
- Painted abort, failed measured/actual/decorative builders and visible-capacity
  failure preserve old history/offset and pending requests. Temporary App resource
  counts recover; valid retries apply reflection once from the old dimensions.
- Omission and same-tree/new-tree rebind preserve independent history. Regular
  binding replaces current geometry while retaining uniform history; later
  reflection uses its current base offset and last uniform dimensions. History
  getter rejects retired leases and wrong App thread.
- Empty commit records direction, and same-direction population/growth/resize does
  not invent tail following. An explicit logical request can follow the new content.
- Eight million 1.25-pixel rows with a 3.25-pixel viewport and fractional origin.
  The float maximum rounds down to 9999996; reflection yields 0.75 using exact
  stored dimensions, preserving partial edge rows, nearby hit geometry and a
  representable inverse round trip.

Existing flipped physical-order fixtures now queue a physical top request when
that is their intended viewport. All ownership, strategy, decoration, measurement,
layout, text/image and input suites continue to run. No interactive windows,
real input injection, clipboard access or GPU presentation occurs. Real IME/
accessibility, live scrolling, broad correctness/performance and native
other-platform qualification remain unrun.

#### Scope

Uniform planning reads handle-owned committed direction/content/viewport history
and the live keyed offset. Initial flipped placement or reflection precedes queued
requests. The resulting candidate is reused by later prepaint passes; history and
snapshot/request consumption publish only at commit. The getter exposes the last
committed uniform direction without depending on current world geometry.

Empty commits count as history. Same-direction changes retain/clamp physical
offset, with no automatic tail-following. The existing frame budgets and float
offset precision limits apply. Retained handle facades, variable-height lists and
complete upstream/platform qualification remain.


## validation-t79

### T79: variable-height measurement index

Executed headlessly on Windows x64, 2026-11-10. Adds the portable owned height
cache and edit/index operations needed before variable-height frame integration.
It does not render variable-height lists or complete the full port.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. Neither links the project's native window,
DirectWrite or wgpu backend; neither establishes native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five Python tooling
tests, fake native adapters, actual DirectWrite/WIC CPU checks, optimized
checked/unchecked C3 suites and 33 intended compile-time rejections, including
the new owned list resource copy rejection. Final application/check binaries
are rebuilt with compiler checks enabled.

tests/unit/list_index.c3 and the test-only same-module generation fixture cover:

- Copied actual/provisional measurements, uniform hints and range/all invalidation.
  Unknown, hinted, measured and known zero-height rows stay distinct. Uniform
  hints preserve existing known sizes rather than overwriting true zero heights.
- Total/range/prefix aggregates and half-open indexed lookup, exact row boundaries,
  skipped zero-height rows, fractional item positions and the count end sentinel.
  Empty and all-zero models have explicit checks.
- Stable surviving IDs and cached dimensions after insert/remove/replacement;
  reset replaces all IDs and deletion cannot revive them. Full 4096-row capacity
  and last-row lookup execute.
- 240 deterministic mixed splices compared with a separately maintained linear
  size array. Every prefix and positive-row midpoint, a non-prefix range and total
  count/height/width/measurement summary are compared after each edit.
- Invalid later batch dimensions, negative/nonfinite values, invalid ranges,
  count overflow, insufficient caller output and empty edit ranges. Failed/no-op
  edits leave revision, identity and App redraw unchanged; successful edits dirty
  the App.
- Model-local serial and revision exhaustion injected through test-only access to
  private counters. The final ID is issued once; further allocation cannot wrap;
  deletion/empty reset remain available after serial exhaustion.
- Explicit clone versus alias, take, weak upgrades, final release, slot reuse,
  moved/foreign registry, App identity/thread guards and resource-registry capacity.
  These checks execute in both optimized safety modes.
- Double positions beyond float offset precision, representable fractional heights
  after a large prefix and subnormal float heights. A 2^53/2.5 regression first
  failed: magnitude-only admission allowed fractional height rounding. The final
  binary-quantum guard rejects that candidate and retains the old model. The
  pinned double.nexthigher helper has a compilation typo; local positive-double
  bit conversion supplies spacing without modifying the toolchain.

Existing ownership, layout, uniform-list, decoration, scroll-strategy, text/image
and input checks continue to run. No native window, input injection, clipboard
access or GPU presentation occurs. Real IME/accessibility, live list behavior,
broad correctness/performance and native other-platform qualification remain unrun.

#### Scope

The model is capped at 4096 rows. A private fixed segment tree supplies logarithmic
queries; edits copy/rebuild bounded value storage before one publication. This is
not a performance qualification. Row IDs are local identifiers, not authority.
Explicit owner/weak operations retain the project's main-thread lifetime checks.
No implicit retain, compiler-enforced moves or memory-safety claim follows.

The model deliberately has no viewport or scrolling side effects beyond App
invalidation. Variable-row frame materialization, measured-size scheduling and
width invalidation, logical anchors, alignment, follow-tail, focused-item retention,
scrollbars and upstream list facade behavior remain. Float render/scroll precision
needs separate admission when this index is connected to frames.


## validation-t80

### T80: variable-height row frames

Executed headlessly on Windows x64, 2026-11-10. Known/hinted variable-height models
now construct cached or freshly measured viewport rows using the shared element,
scroll, hit and paint pipeline. The full list facade and full port remain open.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not prove native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapter checks, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked C3 suites and 33 intended compile-time rejections. Final application/
check binaries are rebuilt with compiler checks enabled.

tests/unit/variable_list.c3 covers:

- A thousand varying rows with only three viewport row builders, full count/range,
  half-open visibility, partial edges, prefix-derived child bounds and actual hits.
  A distant logical jump constructs no preceding rows. Physical endpoints, signed
  anchors, keyed child centering and a future index resolve through queued requests.
- Live scroll invalidates world geometry and the next frame uses current offsets.
  Short caller-owned visible output rejects atomically.
- Insertion/deletion before the viewport preserves the surviving logical row,
  intra-row distance, element ID and visible focus. Removing the anchor moves to
  its replacement range. The replacement regression first failed because the
  fallback skipped newly inserted rows; nearest surviving predecessor fallback
  fixes it. Reset returns to the start. Another model cannot reuse equal local IDs
  as old element authority.
- Shared isolated sample/visible measurement publishes one model revision with
  the frame. Painted abort and failed sample/actual builders preserve old model,
  scene, scroll and pending requests; temporary App resource counts recover.
- Natural unconstrained width, independent horizontal offsets, width/mode changes
  and offscreen measurement invalidation with hints retained. Responsive wrapped
  children change from 23 to 10 pixels high as width grows; reconciliation samples
  newly exposed rows to fill the viewport.
- Pixel overdraw, known zero-height rows, Infer content sizing and visible-capacity
  rejection. Unknown models reject before capture and require supplied hints.
- Large prefixes followed by 1.25-pixel rows retain nearby fractional bounds and
  hit geometry through double rebasing. A double index that cannot resolve rows
  at float range scale rejects without replacing committed geometry. A further
  1e20-row prefix regression first failed because layout added the small viewport
  origin before subtracting the prefix. Subtraction now happens first, preserving
  a two-pixel marker at origin 20 consistently in actual hits and model queries.
- Duplicate model capture, wrong App and public mutation during a capture reject.
  Original final-owner release is safe through the frame's explicit clone; after
  commit the model registry can close while copied geometry and scene remain usable.
- Caught row failure cannot retry or publish incomplete materialization. Namespace
  admission failure after capture releases its pin on abort. Nested variable/outer
  scrolling consumes inner range then passes residual motion outward, with final
  ancestor-shifted model bounds and clipped hit geometry.

Existing uniform-list, ownership, layout, text/image and input checks continue to
run. Shared ListWidth/ListSizing values retain legacy uniform aliases. Runtime
guards execute in both optimized safety modes. No native window, input injection,
clipboard access or GPU presentation occurs. Real IME/accessibility, live list
review, broad correctness/performance and native other-platform qualification
remain unrun.

#### Scope

The index stays capped at 4096 rows and actual frames at 64 nodes. Measurement
uses at most 64 isolated samples/64 reconciliation passes. Rendering requires
known heights or hints; unknown discovery is still missing. The captured cache
and staged scroll snapshot are separate owned value copies, published only after
successful frame construction. Public scroll offsets remain floats, with explicit
renderability admission beyond the double index's precision guard.

Proportional remeasurement anchors, measurement readiness/all-item scheduling,
bottom alignment/follow-tail, offscreen focused-row retention, callbacks/scrollbars
and complete upstream facade behavior remain. Explicit C3 ownership conventions
do not imply compiler-enforced moves, implicit retain or memory safety.


## validation-t81

### T81: unknown variable-height discovery

Executed headlessly on Windows x64, 2026-11-10. Measured variable lists now start
from unknown rows, discover logical viewports/targets/end ranges and optionally
measure the full bounded model. The full list facade and full port remain open.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not prove native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked C3 suites and 33 intended compile-time rejections. Final application/
check binaries are rebuilt with compiler checks enabled.

tests/unit/variable_discovery.c3 covers:

- A thousand unknown rows: four samples discover three visible rows and a positive
  frontier; 996 remain unknown. Actual bounds/hits agree, unknown bounds reject,
  and estimated extent/known-height metadata remain explicit. Scrolling reaches
  the known frontier, then the next frame discovers another real row.
- A logical jump to item 500 samples that viewport directly, preserving unknown
  preceding rows. The INDEX regression first failed because it shared the default
  early return; the dedicated logical goal fixes request handling.
- End backward fill, centered targets, near-start center clamping with additional
  trailing coverage, physical prefix discovery, future targets and inserted unknown
  rows without caller-provided hints.
- Painted abort, failed sample and failed actual builder preserve model revision,
  original unknown count, scene/snapshot and pending requests. Temporary App
  resource counts recover; retry publishes one revision with the frame.
- Explicit ALL mode measures every row, reconciles natural width changes and
  reports complete measured extent. A 96-row case exceeds the default visible
  sample budget while keeping actual materialization within frame bounds.
- A distant physical prefix that exceeds the visible sample budget rejects
  atomically. Actual zero-height rows become known without fabricated hints;
  Infer content bootstraps to the available viewport. A zero viewport skips
  sampling and retains the request until a valid viewport returns.
- Nearest reveal of a previously known target across 500 inserted unknown rows.
  The regression first failed because collapsed unknown heights implied false
  visibility. Fresh target sampling and known intervening-height checks fix it.
  Fresh oversized nearest targets align at the start.
- A small keyed marker inside a tall discovered row. The regression first failed
  because final discovery dropped adjacent materialization; retaining keyed
  neighbors makes exact centering agree with final hit geometry.

Existing V111/V112 index/frame checks and uniform-list, ownership, layout,
text/image and input checks continue to run. Guards remain ordinary branches in
both optimized safety modes. No native window, input injection, clipboard access
or GPU presentation occurs. Real IME/accessibility, live list review, broad
correctness/performance and native other-platform qualification remain unrun.

#### Scope

Models remain capped at 4096 rows and actual frames at 64 nodes. VISIBLE permits
64 sample calls; ALL permits 8192 including width retries. Work can reject before
publication. ALL currently samples every item each frame; cached scheduling and
readiness callbacks remain. Cached-only builders still require known sizes.

Unvisited rows retain unknown status and no invented height. A partial model's
numeric scroll range uses currently known heights; physical input clamps/residuals
follow that range. Exact undiscovered-frontier input/endpoint policy remains.
Geometry across unknown gaps rejects, while the contiguous rendered interval has
usable relative bounds. Complete measurements are needed for a full measured
pixel range. Public offsets remain floats with existing precision admission.

Proportional remeasurement anchors, bottom alignment/follow-tail, offscreen focus,
scroll handlers/scrollbar behavior and full retained facade remain. Explicit
ownership does not imply implicit retain, compiler-enforced moves or memory safety.


## validation-t82

### T82: measurement readiness and cache scheduling

Executed headlessly on Windows x64, 2026-11-10. Variable measured rows now declare
readiness in checked scopes, retain unfinished size hints and reuse completed
offscreen cache in ALL mode. Full list behavior and the full port remain open.

#### Verification

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading. They do not link the project's native window,
DirectWrite or wgpu backend and do not prove native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked C3 suites and 33 intended compile-time rejections. Final application/
check binaries are rebuilt with compiler checks enabled.

tests/unit/variable_readiness.c3 covers:

- Scoped default/explicit readiness. False keeps known dimensions with
  measured=false and estimated extent; later selected samples can complete it.
  Fresh provisional pass status remains separate from unknown offscreen extent.
- Current-row-only, provenance, single-shot, post-build, expired frame, App-thread
  and cached-builder guards. Both optimized modes execute ordinary check branches.
- Unchanged unfinished samples retry once per frame without another model revision
  or repeated App invalidation. Zero-height unfinished hints retry and can become
  ready without materializing any row wrappers.
- ALL initially samples 96 rows, then only three visible rows on an unchanged
  frame. Height-only resize samples the expanded viewport. One invalidated
  offscreen item adds one callback and updates full extent.
- Unfinished offscreen ALL rows retry alongside visible rows, then rejoin the
  completed cache when ready. Splice measures inserted rows while retaining
  completed survivors. Width/mode changes and full invalidation refresh the
  incompatible dimensions. Switching from VISIBLE to ALL reuses a completed
  frontier measurement while filling unknown rows.
- A width-reconciliation regression first failed: early not-ready samples left
  final pass metadata provisional even after all final-width samples became ready.
  Per-row latest status and width-pass reset now publish the correct result.
- Painted abort, failed sample/actual builders and contradictory actual readiness
  preserve old model revision, scene/snapshot, request and metadata. Temporary
  App resource counts recover; consistent retry consumes the queued request.

Existing V111/V112/V113, uniform-list, ownership, layout, text/image and input
checks continue to run. No native window, input injection, clipboard access or
GPU presentation occurs. Real IME/accessibility, live list review, broad
correctness/performance and native other-platform qualification remain unrun.

#### Scope

Readiness controls hint/completed state, retries and current-pass metadata. A
retained readiness callback facade and provisional logical-anchor/pending-end
settling remain; ordinary clamping/request publication still applies. Follow-tail,
proportional anchors, offscreen focus, undiscovered-frontier input/endpoint policy,
scroll handlers/scrollbar behavior and full retained facade are incomplete.

Models stay capped at 4096 rows and frames at 64 nodes; sample budgets remain 64
for VISIBLE and 8192 for ALL including width retries. Cache reuse is demonstrated
by executed callback counts, not broad performance qualification. Ownership remains
explicit clone/take/release, with no implicit retain, enforced moves or memory-
safety claim.


## validation-t83

### T83: provisional scroll settling

Executed headlessly on Windows x64, 2026-11-10. Pending logical position survives
unfinished/zero-height measurements and end requests settle when required rows
become ready. The full list facade and full port remain incomplete.

tools/check-portable.ps1 and -Unchecked pass sequentially with test adapters and
standard-library threading, without the project's native window/DirectWrite/wgpu
backend. This does not establish native macOS/Linux support.

tools/check.ps1 -Headless passes generated/data/ABI checks, five tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked suites and 33 intended compile-time rejections. Final application/check
binaries are rebuilt with compiler checks enabled.

tests/unit/variable_pending.c3 covers:

- Logical row 16 at within distance 15 surviving an unfinished zero-height hint,
  temporary maximum 335 versus natural maximum 320, repeated and zero-viewport
  frames, and final ready dimensions restoring natural bounds/hit geometry.
- Final smaller ready height clamping the saved distance only when ready.
- Hint-filled pending end viewport, horizontal preservation, ready settlement,
  vertical cancellation and preservation of a newer explicit request revision.
- Appended rows settling an end viewport despite an unrelated provisional ALL
  item outside the viewport.
- Painted abort and sample/actual faults preserving cache, offset and pending
  intent; temporary App resource counts recover. Compatible new-tree/cached
  frames retain intent, completed cached dimensions settle it, insertion maps its
  model-local identity, and removal/reset retire it.
- Fault injection into an affected tracked lease: failed input admission leaves
  slots, pending request and end metadata unchanged.
- A small keyed target inside a tall provisional row. Exact alignment waits for
  readiness. The regression first failed on settlement because one neighboring
  short row did not cover the final viewport; viewport-height neighbor sampling
  and row-span coverage now produce complete hits.

Earlier readiness fixtures now expect frontier work to wait while a viewport is
unfinished. Existing list/layout/ownership/text/image/input suites continue to
run. No native windows, input injection, clipboard access or GPU presentation
occurs. Real IME/accessibility, live list review, broad correctness/performance
and other-platform qualification remain unrun.

Temporary pixel range extension is bounded by known content; pending logical
offset is separate from actual geometry and can remain retained while hint bounds
clamp physical position. This is not native overscroll or full gesture behavior.
Follow-tail, proportional anchors, offscreen focus, retained callback/list facade
and undiscovered-frontier input policy remain. Explicit ownership does not imply
implicit retain, compiler-enforced moves or memory safety.


## validation-t84

### T84: pinned API audit and layout dependency proof

Executed headlessly on Windows x64, 2026-11-10. This milestone follows the
accepted Windows-core-first approach: audit the pinned surface and reuse Taffy
before expanding the handwritten layout engine. It does not complete the port
or replace production layout.

#### Dependency and ABI evidence

`tools/check-taffy.ps1 -Bootstrap` fetched explicit build dependencies into
`.local/cargo-probe` and compiled the isolated Rust library with rustc 1.99.1.
The initial restricted attempt could not resolve crates.io; the authorized
network bootstrap then succeeded. No global toolchain installation occurred.

Taffy 0.15.0, its seven enabled features, slotmap 1.0.7, smallvec 1.16.1 and
version_check 0.9.5 match the compiled supporting package versions from GPUI's
pinned Cargo files. The Taffy archive SHA256 is
`3c8480887e8803986d96a7173729565520d4bbb721ad6b7ad6941a22897207aa`.
Cargo's lock checks and explicit archive hash comparisons pass. Serde/macro
packages are in the resolved lock/bootstrap cache but disabled and not compiled;
their resolution is not claimed identical to upstream. Retained dependency
licenses are in `third_party`.

`tools/check-taffy.ps1` and `-Unchecked` subsequently pass offline with optimized
C3 code. The private ABI revision, packet sizes/alignments and key offsets agree.
The C3 frontend exposes values/slices; native IDs never escape. Tests cover:

- Independent expected rectangles for flex growth/gaps/padding and reversed flow.
- Two-column fractional grid tracks, gaps and row placement.
- Distinct intrinsic measured leaf sizes.
- Nested block/parent-relative bounds, noncontiguous subtree ordering and hidden
  subtrees removed from layout.
- Repeated fresh trees with exact 50.5-pixel flex shares and no automatic rounding.
- C3 rejection of self-parent trees, negative style values, undersized output,
  nonfinite viewport, invalid grid count and excessive depth, preserving output.
- Direct native rejection of undersized output, bad parent, nonfinite dimension,
  invalid display, null pointers, zero count and excessive count before access,
  preserving native output. Extra caller output capacity is untouched.

The native tree and temporary output are call-owned and freed before return;
C3 packet scratch is explicitly allocated/freed on normal and fault exits.
Rust unwinds are contained at the ABI boundary. Abort/allocation failure is not a
recoverable result. This is not a memory-safety or process-isolation claim.

#### Audit and existing-build evidence

[API audit](api-audit.md) and its JSON ledger record eight pinned source blobs,
41 root reexport statements and 27 grouped selected contracts. Counts are ledger
scope, not exported API counts or completed-feature counts. Transitive wildcard
exports, full style and broader platform APIs remain unaudited. Existing C3
subsets, missing contracts and experiment-only behavior are distinguished.

`tools/check-portable.ps1` and `-Unchecked` pass sequentially using test adapters
and standard-library threading. `tools/check.ps1 -Headless` passes generated/data/
ABI checks, seven tooling tests, fake native adapters, actual DirectWrite/WIC CPU
checks, optimized checked/unchecked C3 suites and 33 intended compile-time
rejections. The final production application/check binaries are rebuilt with
compiler checks enabled. The production source selector excludes the experiment.

No windows, input injection, clipboard interoperability or GPU presentation were
used. Real IME/accessibility, broad correctness/performance, native macOS/Linux
and release qualification remain unrun.

#### Result and remaining work

Proceed with a private production Taffy adapter. The proof has only a small
pixel/auto style subset and constant intrinsic leaf context. C3 measurement
callbacks with known/min/max-content constraints, full existing-style mapping,
root auto fill, GPUI device-pixel snapping, checked persistent layout IDs,
invalidation/cache, frame/list reconciliation and transactional publication remain.
Final static/shared linkage and packaging remain open. Production still runs the
existing C3 layout engine. The audit next prioritizes custom elements/views,
window dependencies, rich text/drawing, multi-window/native services and
accessibility. Kit expansion and other platform implementations remain part of
the full goal after Windows core breadth.


## validation-t85

### T85: shared measurement values and dynamic Taffy callbacks

T87 later corrects the initial nonnegative available-space guard: Taffy can
produce finite negative content constraints when padding exceeds box size.
Known/result dimensions remain nonnegative. See [T87 validation](validation-history.md#validation-t87).

Executed headlessly on Windows x64, 2026-11-10. Shared C3 measurement values now
compile in the production source groups. The isolated exact-version bridge can
invoke real fallible C3 callbacks with typed caller state. Production still uses
the previous layout path; this is the measurement boundary for its replacement.

#### Executed checks

`tools/check-taffy.ps1` and `-Unchecked` pass offline with Taffy 0.15.0 and the
existing pinned package hash checks. ABI revision 2 adds private measurement and
available-space packets, a callback pointer and a call-scoped borrowed context.
Packet sizes/alignments agree across Rust/C3. The original V116 layout checks
continue to pass. The final proof executable is rebuilt with checks enabled.

`experiments/taffy-bridge/c3/measure_checks.c3` verifies:

- A C3 callback computes 200×10 max-content, 20×100 min-content and 50×40
  definite-space rectangles from the same wrapping model.
- A child with known width 80 returns height 30; that measured height propagates
  to its parent. Copied leaf index and known dimensions reach the typed callback.
- An original C3 callback fault is returned unchanged. A nonfinite callback
  result becomes `INVALID_MEASUREMENT`. Further user callbacks are suppressed
  and no geometry is published in either case.
- A later leaf failure after earlier successful measurements still preserves
  the entire output tree. A new call then succeeds after failure; extra output
  capacity remains untouched.
- Invalid available space and missing typed context reject before invoking the
  callback. Native validation also rejects malformed space and a callback that
  reports success with an infinite result, preserving output.
- A deliberately malformed native enum packet is rejected by the C3 trampoline
  before converting its ordinal to an enum or calling user code.

`tests/unit/layout_measurement.c3` verifies shared definite/min/max-content values,
known zero versus unknown, canonical unknown/indefinite payloads, forged enum
ordinals and negative/nonfinite input/result rejection. The forged enum fixture
first triggered a checked C3 cast panic before reaching validation; writing its
integer representation now tests the runtime guard in both compiler modes. The
private decoder independently checks ordinals before conversion.

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. The shared suite
uses test adapters and standard-library threads, without the native window/text/
GPU backend. `tools/check.ps1 -Headless` passes generated/data/ABI checks, seven
tooling tests, fake native adapters, actual DirectWrite/WIC CPU checks, optimized
checked/unchecked shared/native suites and 33 intended compile-time rejections.
The final production application/check binaries are rebuilt with checks enabled.

#### Contract and remaining work

`ui::layout` exposes copied C3 constraints and results only. The generic probe
frontend borrows `ContextType*` and a fallible C3 callback for a synchronous call;
the private trampoline catches optional faults, validates result dimensions and
records the first failure. Rust never retains the callback or context. Temporary
packets/trees/results are explicitly freed; output publishes only on success.
Caller callback side effects remain visible and are not transactionally undone.
There is no implicit retain, compiler-enforced move or memory-safety claim.

The wrapping fixture is a deterministic measurement model, not actual rich text
shaping. Production layout ownership/IDs, complete style conversion, root auto
fill, DPI snapping, text/image service routing and frame/list rollback integration
remain. New custom elements/views, window dependencies and broader core features
are still required. No windows, user input injection, clipboard interoperability
or GPU presentation ran. Real IME/accessibility, broad performance/platform
qualification and macOS/Linux implementation remain unclaimed.


## validation-t86

### T86: production layout engine boundary

Historical checkpoint: [T88](validation-history.md#validation-t88) supersedes the former element-frame path and portable fake layout provider.

T87 later extends the initial style subset and changes the engine default from
unrounded bounds to GPUI device-pixel snapping. See
[T87 validation](validation-history.md#validation-t87) for the current pipeline and evidence.

Executed headlessly on Windows x64, 2026-11-10. Public `ui::layout` now provides
an App-bound checked engine and node identities. Its Windows backend executes
the pinned Taffy kernel. This does not switch the existing element-frame layout
or complete full GPUI style/DPI/text/list integration.

#### Production boundary

The Rust kernel, Cargo manifest/lock and package pin move from the experiment to
`native/layout`. The crate is now `gpui-c3-layout`; Taffy 0.15.0, the seven enabled
features and four compiled registry-package versions/checksums are unchanged.
Windows selects only the private adapter in `src/layout/taffy`, links its import
library and copies `gpui_c3_layout.dll` beside the executables. Application startup
performs no package fetching. Normal builds use `--locked --offline`, verify the
four cached archive hashes and restore build environment changes. Explicit setup
is `tools/bootstrap-layout.ps1`; no global installation occurred.

The C3 engine owns copied styles and a child-before-parent single-parent forest.
Registry/App/thread checks, explicit leases and owner/clear-epoch/index LayoutIds
guard access. Native IDs never escape. A solve takes an independent lease pin,
borrows the callback synchronously, rejects mutation/release while busy and
stages native output. Finite parent-relative and accumulated absolute bounds
publish together after whole-tree validation. Failed recompute leaves previously
valid geometry available. Model changes invalidate old geometry until recompute.
Other roots at the same model revision retain their computed geometry.

#### Executed evidence

`tools/check-portable.ps1` and `-Unchecked` pass sequentially. Their new
`tests/support/layout.c3` backend is a deterministic test-only provider for
ownership behavior, not a Taffy implementation or layout correctness claim.

`tests/unit/layout_engine.c3` verifies:

- App/registry live-owner close rejection, moved-registry, wrong-App/thread
  rejection, assignment alias retirement, explicit clone/take, checked weak
  upgrade, final release and slot reuse.
- Duplicate/already-parented and foreign IDs rejected before graph mutation,
  including foreign IDs whose indices/epochs would otherwise be in range.
- Clear retiring IDs even when the exact index is reused at a new epoch.
- Invalid styles preserving model/revision/geometry, successful style edits
  invalidating old bounds and recompute restoring them.
- Measured-leaf callback admission; busy guards rejecting callback attempts to
  mutate/clear/release the engine; callbacks seeing only prior published bounds.
- Original callback faults and invalid results preserving old geometry,
  releasing busy/pin/scratch state and allowing later successful recompute.
- Depth admission preserving independent computed-root geometry and node-capacity
  rejection preserving the accepted forest/revision.

`tests/platform/windows/layout.c3` executes the actual production Taffy backend:

- Independent expected flex growth/gap/padding and reversed-flow rectangles.
- Equal fractional grid columns, column gaps and second-row placement.
- Nested block geometry, parent-relative versus absolute bounds and sibling
  ordering after a nested subtree.
- Typed measured-leaf identity through native packet reordering, known width and
  measured height propagation, and ordinary intrinsic leaves avoiding user code.
- Root auto-size fill preserving explicit dimensions and no-op revision/geometry.
- Independently computed roots retaining their own geometry.

An initial native fixture incorrectly demanded known width on every intrinsic
pass. Taffy also legitimately requests unknown/min/max-content measurements.
The fixture now checks explicit width when known and confirms a known pass
occurred; the production callback contract did not change.

`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling tests,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked/
unchecked suites, both V118 ownership/native geometry suites and **34** intended
compile-time rejections. The added rejection prevents copying the owned layout
allocation through generic `Owner.read`. Final application/check binaries are
rebuilt with checks enabled.

`tools/check-taffy.ps1` and `-Unchecked` also pass against the promoted shared
kernel; the final proof executable is rebuilt with checks enabled. Experimental
C3 frontends remain excluded from production selection. Architecture checks now
also reject common-module imports of the private Taffy ABI. No windows, input
injection, clipboard interoperability or GPU presentation ran.

#### Remaining scope

The engine style currently covers pixel/auto dimensions, flex direction/growth/
shrink, uniform padding, two gaps, equal-column grid, block/hidden display and
constant or dynamically measured intrinsic leaves. Bounds are unrounded logical
values. Broader sizing/min/max/percentage, wrap/alignment, per-edge margins/insets,
GPUI authored-metric/device-edge snapping, production font/text/image routing,
incremental native caching and element-frame/list rollback integration remain.
The old frame layout is still the active application path. Custom elements/views
and the other full-port work streams remain open. Final static/shared packaging,
real IME/accessibility, broad performance/platform qualification and macOS/Linux
implementation are unclaimed. Explicit ownership does not imply implicit retain,
compiler-enforced moves, Arc semantics, memory safety or OS sandboxing.


## validation-t87

### T87: layout-field conversion and device-pixel pipeline

Historical checkpoint: [T88](validation-history.md#validation-t88) supersedes the former element-frame path and portable fake layout provider.

Executed headlessly on Windows x64, 2026-11-10. The typed engine now maps the
layout fields consumed by pinned GPUI's Taffy adapter, within declared capacity
bounds, and applies its authored/measurement/absolute-edge device-pixel rules.
The existing element-frame layout is still active; text/image/list routing,
live DPI/render review and the full port remain incomplete.

#### Reference and implementation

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

#### Executed evidence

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


## validation-t88

### T88: default element-frame Taffy migration

Executed headlessly on Windows x64, 2026-11-10. Default `Frame.layout` now uses
the checked Taffy engine for ordinary elements, text/image measurement, mixed
content, list viewports, materialized rows/decorations and natural-width samples.
The old flex/wrap solver and fake portable layout provider are removed.
This completes the stated frame migration, not the full GPUI port.

#### Implementation and retained contracts

An address-stable Tree State owns an App-bound layout registry and explicit engine
lease. Initialization publishes the Tree only after engine admission succeeds;
error cleanup and close reverse resource admission. The engine is reused for
subtree solves and cleared between graphs. No raw ABI enters public element APIs.

Text/image resources are prepared in staging before native callbacks. Copied
frame text is borrowed during descriptor validation, including nonzero editable
selection and composition ranges. Own text/image and child flow share a private
grid/flex composite whose natural size is their maximum; absolute children retain
the outer containing block. These synthetic nodes do not consume element IDs,
change declaration paint/focus order, or capture caller resources.

Lists remain native leaf viewports in the parent solve. Their full logical extent,
double precision model and rebased row allocation remain explicit. Each visible
row/decorative subtree uses the same engine. Natural-width samples use max-content
and preserve the C3 zero-percent policy; nonzero percentages contribute intrinsic
width in that sample only. Model captures, keyed IDs, pending requests, image/text
caches, paint and input geometry still publish through existing frame commit.
Partial layout cannot advance to a committable frame.

Frame coordinates currently use default 1x snapping. Root viewport and virtual
row allocations are authoritative; ordinary child lengths and edges follow native
rounding. Standalone engine fractional-scale checks remain separate from live
window DPI behavior. Rich Style/grid values are not a full Element style facade.

#### Prototype differences resolved

The migration deliberately corrects old prototype expectations:

- Flex/line/auto-margin geometry snaps absolute boundaries. Large-model fixtures
  still test fractional logical extents and downward-rounded scroll maxima with
  a snapped viewport.
- Absolute anchors use the native parent padding box. Relative flow space and
  descendant translation remain intact, including inside mixed-content nodes.
- Unsafe center/end alignment can produce negative overflow. Distributed line
  alignment uses the pinned safe physical-start fallback. Cross auto margins can
  absorb negative space.
- Clip preserves automatic text minimum size; scrolling on that axis permits
  shrinking it. Independent direct native rectangles verify these differences.
- Inferred list callbacks fill definite available width and preserve natural
  width separately. Content-height inferred lists default to shrink 1 unless a
  weight was explicitly chosen; `shrink(0)` retains its opt-out. Fixed-size C3
  element defaults remain unchanged.

These follow the pinned GPUI `taffy.rs`/`uniform_list.rs` references and Taffy
0.15.0 `compute/common/alignment.rs` and `compute/flexbox.rs`. The reference commit,
package checksum and retained licenses remain unchanged. Native coefficient sums
and resolved dimension/inset/margin arithmetic outside the admitted float domain
reject with `INVALID_ELEMENT`; ABI/ownership faults retain their own identity.

#### Executed evidence

`tools/check-portable.ps1` and `-Unchecked` use real CPU Taffy with fake project
window/text services, without project GPU linkage. Both pass the existing focused
ownership/entity/async/input/text/image/layout/Kit suites and all uniform/variable
list measurement, discovery, readiness, anchoring, large-coordinate and rollback
checks. `tests/unit/frame_layout.c3` adds mixed own content/child flow, snapped
padding, absolute containing block, committed hit/image output, failed-frame
preservation, inferred shrink opt-out, partial-init unwind and engine close checks.

A new scroll-margin regression first failed because the C3 scroll envelope used
3.5 pixels while native layout used the authored snapped margin of 3. It now
shares that rounding and verifies an exact scroll limit of 13. The first Windows
run also caught descriptor revalidation against cleared caller text; restoring a
scoped slice from copied frame bytes fixes the existing native field/composition
regressions, including long-line atlas paging and caret geometry.

`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling checks,
fake native adapters, actual DirectWrite/WIC CPU checks, optimized checked and
unchecked suites, and 34 intended compile-time rejections. The final application
and check executables are rebuilt with checks enabled. Native style tests add
independent padding-box, clip/minimum, shrink, negative auto-margin and safe
distributed-overflow goldens alongside the previous 1x/1.25x/1.5x engine checks.

No native windows, input injection, clipboard interoperability or GPU presentation
ran. The existing Windows keyboard snapshot is read-only. Live DPI/text raster/GPU
alignment, real IME/accessibility, broad correctness/performance/platform/release
qualification and macOS/Linux execution remain unrun. Native trees are rebuilt
per solve; retained native dirtying/cache, custom elements/views, window services
and a complete public Style facade remain open.


## validation-t89

### T89: typed custom leaf phase lifecycle

Executed headlessly on Windows x64, 2026-11-10. Application-defined leaf payloads
now participate in request-layout, native measurement, prepaint and paint through
typed C3 callbacks with separate owned layout/prepaint state. This is a scoped
Element contract adaptation, not full custom-element/view or AnyElement parity.

Reference: pinned Zed `f0d896f2c18a543335eb155f729d36b624695591`,
`crates/gpui/src/element.rs`, blob `c9ec80acfa97f33def66f5361b22015871960aa3`.
The request/prepaint state relationship and transient element lifetime follow
that source; C3 admission, scoped contexts and reverse disposal are explicit.
Public callbacks use typed C3 data; private erased payloads stay internal.

`ui::custom::{adopt,add,Callbacks,Layout}` integrates with the default checked
Taffy frame route. Request runs once per node across repeated/sample layout;
optional native measurement receives copied logical known/available constraints.
Prepaint waits for final decoration geometry. Paint runs at most once for visible
nodes in declaration order under inherited clipping, with local quad/rounded
primitives. Normal keyed actions/hit/focus still use the admitted description.
See [custom API](custom-elements.md).

#### Executed focused coverage

`tests/unit/custom_element.c3` runs in checked and unchecked portable and Windows
headless suites. Its normal runtime checks cover:

- Explicit adopted source clearing, failed duplicate/unsupported admission
  preserving caller ownership, and plain value copying without disposal hooks.
- Typed owned request and prepaint state carried to actual native layout/paint;
  borrowed known constraints, copied candidate IDs/final rectangles and normal
  clipped scene/hit publication.
- Scope expiry immediately after callback return, expiry during later callbacks
  and disposal, App-thread validation and frame mutation reentrancy rejection.
- Faults in request, measure, prepaint and partially painted output; malformed
  request/measure sizes; poisoned-frame retry/commit rejection; previous committed
  scene, hit target and keyed identity preserved.
- Reverse element and phase disposal, exactly once, only for successfully
  admitted states; abort before request, after failures and normal commit.
- A measured uniform sample plus three visible custom rows, with one request per
  node despite natural/definite repeated solves; sample state cleanup independent
  of visible-frame cleanup.
- Custom nodes inside incremental list decorations: old request state retained,
  all prepaint callbacks delayed until final geometry, and each paint once.
- Fully clipped custom nodes skipping paint while releasing both phase states.

A negative regression reproduced scope revival during cleanup: setting the busy
flag for disposal while retaining the most recent paint serial/phase allowed a
copied context to become valid again. Cleanup now selects a distinct DROP phase
before invoking any disposer. The regression fails without that guard and passes
with it, including unchecked builds.

`tools/check-portable.ps1` and `-Unchecked` pass with real CPU Taffy and fake project
window/text services. `tools/check.ps1 -Headless` passes generated/data/ABI checks,
seven tooling checks, fake native adapters, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked suites and 35 intended compile-time rejections. The
new `custom_resource_copy.c3` fixture rejects copying a disposable payload through
generic `add`. Final Windows application/check executables are rebuilt checked.

No native window, input injection, clipboard interoperability or GPU presentation
ran. The existing keyboard snapshot remains read-only. General custom child/layout
graphs, dynamic element conversion/downcasts, entity-backed/stateless views,
retained dependency caches, accessibility and window contexts remain open. Native
DPI/GPU, real IME, broad performance/platform/release qualification and macOS/Linux
execution remain unrun. Typed callback pointer conventions provide no C3 memory
safety or panic cleanup guarantee; external callback side effects are not rolled
back.


## validation-t90

### T90: scoped component and typed view composition

Executed headlessly on Windows x64, 2026-11-10. Consumed stateless component
payloads and typed entity-backed View handles now build keyed subtrees through
checked nested ComposeContext scopes. Built-in elements, custom drawing leaves
and measured-list samples share the existing Taffy/paint/input pipeline. This is
eager uncached composition, not full AnyView/AnyElement/window/cache parity.

Reference remains Zed `f0d896f2c18a543335eb155f729d36b624695591`:
`element.rs` blob `c9ec80acfa97f33def66f5361b22015871960aa3` defines Render/RenderOnce;
`view.rs` blob `733373aac182f14cbd4d3c119a59d2386f173e4d` distinguishes stateless
component construction from entity-keyed rendering and cached boundaries.
The C3 implementation uses explicit source adoption, entity leases and checked
scopes. API details and remaining differences are in [composition](composition.md).

#### Implementation

`ui::component` consumes/disposes an explicitly adopted payload once its root is
admitted. Plain value add rejects disposable types. `ui::view` owns a typed entity
lease and callback, with clone/take/release and checked weak upgrades. Mount
validates/pins an exclusive model Context before root admission and returns the
composed Node after scope cleanup. Model writes on a failed render are retained
under the existing entity API; staged UI data remains atomic.

Composition scope/namespace logic lives in `src/ui/elements/composition.c3`.
Exact component type and full EntityId values map to monotonic tree-local namespace
tokens. Key paths carry namespace segments; identity matching and ancestor routing
compare them, while public keyed find resolves the current live path. Namespace
descriptions publish only with the frame. Expired tokens and copied contexts cannot
revive on reuse. No hash approximation or native handle enters this identity layer.

#### Executed coverage

`tests/unit/view_composition.c3` verifies with normal runtime branches:

- Owned and plain component admission, source preservation on root/callback
  validation failure, exactly-once consumed cleanup after scope expiry, and frame
  mutation rejection during disposal.
- Nested scopes suspending/restoring outer authority and expiring inner authority;
  subtree confinement across child and keyboard-context APIs; layout reentrancy
  rejection; bounded recursive failure
  unwinding every scope and admitted/caller-retained payload.
- Scratch text copied before component return, actual native layout and paint/hit
  output, same-type keyed identity/focus retention and type replacement retirement.
- Failed renderer/namespace change preserving prior scene, keyed identity and
  focus; poisoned-frame publication rejection; committed omission retiring a
  namespace and reappearance receiving a fresh one.
- View adoption, explicit independent clone, ordinary copied-lease retirement,
  take clearing, weak upgrade/expiry and thread/App validation.
- Exclusive model borrow rejection before root mutation, expired model Context,
  failed-render borrow cleanup, explicit model writes persisting after render fault,
  and reused entity slot/generation never inheriting old view focus/control IDs.
- Final entity scope pinning while the external View is released inside render,
  with owned model disposal only after that renderer returns.
- Consumed components in isolated natural-width samples and three actual virtual
  rows, and component-built custom drawing leaves retaining their own phase state
  after the component builder is disposed.

A further negative regression found that guarding only Frame.add left another
Node API able to mutate a builder's ancestor keyboard context. The central
validate_node path now confines every build-time Node operation to the active
subtree. The regression first failed, then passed with that shared guard; the
same callback can still set context on its own root.

`tools/check-portable.ps1` and `-Unchecked` pass with real CPU Taffy and fake project
window/text services. The existing IME composition test remains separate; the new
fixture has its own filename/module. `tools/check.ps1 -Headless` passes generated/data/
ABI checks, seven tooling checks, fake native adapters, actual DirectWrite/WIC CPU
checks, optimized checked/unchecked suites and 37 intended compile-time rejections.
New fixtures reject disposable component copying and copying an owned View through
generic entity reads. Final Windows application/check binaries are rebuilt checked.

No native windows, input injection, clipboard interoperability or GPU presentation
ran. The existing keyboard snapshot is read-only. Dynamic view/element type erasure,
arbitrary custom child layout graphs, retained window dependencies/caches, broader
text/drawing/window/accessibility/platform work and real DPI/IME/performance/release
qualification remain open. C3 assignment does not retain, moves are not enforced,
and these checks do not establish memory safety or panic cleanup.


## validation-t91

### T91: checked AnyView and weak type erasure

Executed headlessly on Windows x64, 2026-11-10. Mixed model types can now share
AnyView collections, mount through the typed component/view path, expose copied
type/entity metadata and convert back through checked typed downcasts. AnyWeakView
upgrade follows entity lifetime, including after the final erased strong wrapper
has gone away while another typed/entity owner remains. Cached Window/reactive
boundaries, AnyElement and full ViewElement parity remain open.

Reference: Zed `f0d896f2c18a543335eb155f729d36b624695591`, `crates/gpui/src/view.rs`,
blob `733373aac182f14cbd4d3c119a59d2386f173e4d`. Strong/weak type introspection,
downcasting and entity-backed rendering follow the selected source contracts.
The C3 ownership/admission/control design is original; retained Apache-2.0
attribution and the pinned audit remain unchanged.

#### Implementation

`src/ui/view/any.c3` provides an App/thread-bound Registry with checked strong and
weak control leases. `erasure.c3` supplies private typed payload drop, mount and
weak-upgrade operations. Generic erasure validates the typed entity against the
registry App before admission; source clearing occurs only after success. Type
tags are checked before downcast payload casts. Downcasts admit a new typed entity
lease before consuming the erased source, so mismatch/capacity preserve it.

Strong and weak controls hold separate references to private metadata. Final
strong control drops the typed model lease. Weak control retains only a typed weak
identity and render metadata, and can recreate a strong control if that entity
still exists. It never prevents model disposal. Both controls retire safely if
model disposal reenters weak metadata cleanup. Public weak metadata ownership is
explicit; no ordinary assignment retains. See [AnyView API](any-views.md).

#### Executed focused coverage

`tests/unit/any_view.c3` runs normal runtime checks for:

- Heterogeneous model types rendering actual native CPU layout and scene/hit
  geometry in order, with typed-to-erased identity/focus retention.
- Exact type/entity metadata; independent erasures comparing the same entity;
  mismatch rejection before cast; nonconsuming typed clones, consuming View/entity
  downcasts, copied-lease retirement, independent clones and source-clearing take.
- Failed erased render preserving prior scene/focus, clearing reentrancy state
  and permitting the next render.
- Weak upgrades after final erased strong release with another typed owner alive;
  recreated wrappers cannot revive old erased leases. Final model release disposes
  owned payload exactly once while weak metadata remains available.
- Expired typed weak erasure, model slot reuse rejection, explicit weak metadata
  clone/take/release, and registry-close rejection with weak metadata owners.
- Final model disposal releasing its last erased weak owner reentrantly, without
  metadata use-after-disposal or model resurrection.
- Mount pinning through external strong release, recursive same-wrapper render
  rejection, final model disposal after callback return and independent staged UI.
- Foreign/moved registry, wrong App/thread and source-preserving foreign erasure.
- Strong object/lease, weak object/lease and entity-lease exhaustion; failed erasure
  and weak recreation reverse temporary model owners; render-pin failure; downcast
  retaining source when a typed lease cannot be admitted; weak-capacity faults
  cannot allocate a second metadata control or alter reference counts.

The initial heterogeneous paint fixture omitted the four ordinary focus-ring edge
quads when focus correctly survived conversion. Its golden now includes the focus
paint order while preserving identity/focus and second-view hit assertions. C3
compile fixes for optional catch syntax and explicit cross-module generic Type
arguments are recorded in SPEC.md; no runtime fallback was introduced.

`tools/check-portable.ps1` and `-Unchecked` pass with CPU Taffy and fake project
window/text services. `tools/check.ps1 -Headless` passes generated/data/ABI checks,
seven tooling checks, fake native adapters, actual DirectWrite/WIC CPU checks,
optimized checked/unchecked suites and 39 intended compile-time rejections.
New fixtures reject generic entity-read copying of disposable AnyView and
AnyWeakView. Final Windows application/check executables are rebuilt checked.

No native window, input injection, clipboard interoperability or GPU presentation
ran. The keyboard snapshot remains read-only. Cached/reactive view dependencies,
dynamic element phase/child graphs, Window contexts, accessibility, real DPI/IME,
broad correctness/performance/platform/release qualification and macOS/Linux
execution remain unrun. These conventions do not establish C3 memory safety,
compiler-enforced moves, Arc semantics or panic cleanup guarantees.


## validation-t92

### T92: dynamic elements and custom child graphs

Executed headlessly on Windows x64, 2026-11-10. Prepared built-in, custom,
component, typed View and AnyView values share a checked owned collection and
one-shot attachment API. Custom request callbacks build scoped subtrees, whose
layout and phases run through the existing native Taffy/frame pipeline.

Reference: Zed `f0d896f2c18a543335eb155f729d36b624695591`, Element blob
`c9ec80acfa97f33def66f5361b22015871960aa3` and View blob
`733373aac182f14cbd4d3c119a59d2386f173e4d`. Heterogeneous element ownership,
typed mutation and request/prepaint/paint state relationships follow selected
contracts. C3 admission, lease and builder design is original. Upstream attribution
and Apache-2.0 notice remain. See [API contract](dynamic-elements.md).

#### Focused execution

`tests/unit/custom_children.c3` checks scoped construction, custom authority
suspension/restoration, expired builder access, subtree confinement and layout
reentrancy. Actual native geometry verifies parent padding/gap, custom descendants
and zero versus nonzero own-intrinsic container sizing. Requests/prepaint/paint
run once per node. Final child bounds reject ancestors. Mid-builder and nested
request faults retain prior paint and release owned children/parents once in
reverse admission order.

A new negative regression reproduced suspended request authority reviving during
a nested component disposer. `custom_scope` now rejects any active composition
depth, even when a disposer temporarily enables the callback busy guard. The
regression passes in checked and unchecked builds. Mechanical compile/fixture
corrections are also recorded in SPEC.md.

`tests/unit/dynamic_element.c3` checks:

- Five different adapter kinds in one collection, actual layout/paint order,
  copied caller text and explicit successful source clearing.
- Component disposal before layout versus custom state disposal at frame commit.
- Image snapshot retention after original owner release and copied frame RGBA;
  tracker snapshot retention through committed binding and release at tree close.
- Exact payload metadata, mismatch-before-cast and immutable built-in snapshots.
- Checked plain read/set, explicit owned clone/take/adopt, empty-state guards,
  replacement disposer reentrancy and expired/nonreviving mutation scopes.
- Callback fault releasing scope pins/busy state, duplicate-key retry preserving
  source, and renderer fault disposing consumed state once without publishing UI.
- Moved/foreign registries, wrong thread/App, foreign tracker clone rollback,
  owners-remaining close, 64-object preparation capacity, 256-lease pin capacity
  and exhausted serial admission without partial busy state or consumption.

Portable CPU checked/unchecked suites pass. Windows `tools/check.ps1 -Headless`
passes generated/data/ABI checks, seven tooling tests, fake native adapters,
actual DirectWrite/WIC CPU checks, checked/unchecked suites and 42 intended
compile-time rejections. The three added fixtures reject copying AnyElement via
generic entity reads, copying disposable typed element state and preparing
disposable components through a value-copy API. Final Windows executables are
rebuilt checked.

No native window, input injection, clipboard interoperability or GPU presentation
ran. The keyboard snapshot remains read-only. Independent AnyElement phase/root
operations, window dependencies/caches, accessibility, real DPI/IME, broad
performance/platform/release qualification and macOS/Linux execution remain open.
No C3 memory-safety, Arc, implicit cleanup or compiler-enforced move claim follows.


## validation-t93

### T93: retained window identities and dependency invalidation

Executed on Windows x64 headlessly, 2026-11-10. Shared window records own retained
AnyView roots and independent actual CPU Tree scenes, with typed root scopes,
explicit replacement/removal and per-window entity/global dependency capture.
This is the shared lifecycle layer; native multi-window pump/renderer integration
is still pending. The existing demo retains its single-renderer loop.

Pinned reference: Zed `f0d896f2c18a543335eb155f729d36b624695591`,
`crates/gpui/src/window.rs`, blob `28752574dc8450390fb072f3abf3bbdfe1ebc7bb`,
10682 lines. Selected contracts include nonowning typed/erased handles and current
root type validation, window refresh/removal and dirty invalidator state. The C3
registry/capture design is original. Apache-2.0 attribution remains retained.

#### Executed coverage

`tests/unit/windows.c3` executes:

- Independent retained root types/trees, actual native Taffy layout and committed
  CPU paint at distinct window bounds; clean frames skip rebuilding.
- Typed root read/update contexts, copied metadata, independent entity/root
  leases, type mismatch rejection, expired scopes and callback-fault cleanup.
- Root replacement preserving window identity, disposing the final old model
  once, blocking reentrant removal and rejecting the old typed handle.
- Explicit/remove-on-scope-exit/bulk removal, stale copied handles after reuse,
  real 64-window admission and source-preserving overflow, copied enumeration,
  exhausted generations/serials and App/registry teardown guards.
- Moved/foreign registry and wrong App/thread checks before lifecycle access.
- Full-identity entity/global read capture, deduplication, selective redraw on
  secondary/root model and global changes, omitted dependency retirement and
  nonowning final-model-release invalidation.
- Failed renderer and caught capture overflow preserving prior scene/dependencies
  and leaving dirty state, with capture authority retired for the next frame.
- Notify during drawing remaining dirty after successful commit; a later stable
  render clears it. Missing global fallback becomes dirty after installation and
  returns to fallback after globals are cleared.

The missing-global regression initially failed: capture occurred only after a
successful lookup. Recording the attempted read before lookup fixes later
installation invalidation. The architecture import check also exposed its old
substring assumption: it rejected portable `ui::windows`. It now checks forbidden
native module roots per import item. Existing OS/raw import exclusions remain.
Both changes are recorded in SPEC.md with the selected invariants.

Portable optimized checked/unchecked CPU suites pass. Windows
`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling tests,
fake native adapters, real DirectWrite/WIC CPU checks, optimized checked/unchecked
suites and the existing 42 intended compile-time rejections. Final Windows
application/check executables are rebuilt checked.

No native windows, injected input, clipboard interoperability or GPU presentation
ran. Keyboard snapshot access remains read-only. This evidence does not prove
native multi-window routing, monitor DPI, retained per-view cache ranges, complete
Window facade or accessibility/IME/performance/release qualification. macOS/Linux
execution remains unrun. Explicit ownership and runtime checks do not imply C3
memory safety, Arc behavior, compiler-enforced moves or implicit cleanup.


## validation-t94

### T94: desktop Host and native multi-window routing

Windows x64, 2026-11-10. Shared retained windows now have private native renderer
ownership, routed polling, explicit per-target key decisions and scene
presentation through `gpui::desktop::Host`. The real driver and two-window example
compile. Interactive windows/GPU presentation remain unrun for this milestone.

`tests/unit/desktop.c3` injects private fake operations into the actual Host and
retained Tree/Taffy path. It checks source-preserving native open failure and
successful transfer, exact batch identities/fairness, other-window input during
pending keys, KEY_PENDING, foreign/duplicate acknowledgments and native failure
retaining a ticket. Actual CPU scenes reach two targets. Clean trees skip rebuild;
false/fault presentations retry. Resize, zero/restored viewports, one bounded wait
and other-window wake rescans execute. Driver callbacks cannot close an active
Host or render/remove an active target. Poll faults expire busy guards. Direct
and native removal release matching renderer/root/Tree owners, leaving others
live. Host close keeps its registry tombstone in caller-owned storage after
freeing scratch state, so later checked rejection does not read freed heap
registry memory. Host storage must still outlive all handle access.

`tests/platform/windows/multi_window_packets.c` includes the production native
adapter with fake queue/dispatch/translation/wait/keyboard functions. It creates
no native windows or real input. The first negative regression reproduced polling
B translating A's key before A could receive its decision ticket. HWND-filtered
PeekMessage fixes that path. A second reproduced WM_DESTROY clearing the HWND and
the next iteration selecting the entire thread queue; stopping when that window
closes fixes it. Queue order, independent text/close, pending keys, foreign
acknowledgments and thread quit are checked.

The implementation follows the documented [PeekMessageW HWND filter](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-peekmessagew)
and existing [MsgWaitForMultipleObjectsEx wait](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-msgwaitformultipleobjectsex).
No upstream Rust implementation text is newly copied. Existing GPUI attribution
and Apache-2.0 notice remain. Compiler fixes, queue regressions and the closed
registry lifetime correction are recorded in SPEC.md.

Portable optimized checked/unchecked suites pass. Windows
`tools/check.ps1 -Headless` passes generated/data/ABI checks, seven tooling tests,
the new full-adapter fake queue check, existing fake native checks, actual
DirectWrite/WIC CPU checks, checked/unchecked suites and 42 intended compile-time
rejections. Final application/check binaries are rebuilt checked, including
`--multi`/`--multi-smoke`; neither command ran.

No native windows, injected input, clipboard interoperability or GPU presentation
ran. Keyboard snapshot remains read-only. Live multi-window routing, Unicode
titles on screen, monitor DPI, full Window/AppContext services, accessibility/real
IME, per-view caches and broad performance/release/platform qualification remain.
macOS/Linux adapters and execution remain incomplete. C3 runtime checks do not
imply memory safety, implicit copy/destructor hooks or compiler-enforced moves.


## validation-t95

### T95: pinned path tessellation and triangle scene painting

Executed 2026-11-10 on Windows x64. `ui::path` builds filled/stroked immutable
meshes through pinned Lyon, and Scene/custom paint emits clipped triangle
instances through the current renderer. The selected GPUI reference is
`path_builder.rs`, blob `40a6e71e0a1738adf1ed261183d2340682826992` (347 lines),
at Zed `f0d896f2c18a543335eb155f729d36b624695591`. Public C3 ownership and private
ABI code are original. Existing GPUI attribution and new package notices remain.

The exact nine compiled registry packages match that checkout's Cargo.lock.
Normal builds use the locked project-local cache offline; explicit bootstrap is
separate. A tooling regression checks manifest/lock/checksum identities. Native
opaque mesh ownership remains scoped to build; final Path geometry belongs to C3.
The native boundary catches unwinding from tessellation, checks finite/bounded
commands/options/transformed controls/output and normalizes triangle winding.

`tests/unit/paths.c3` executes actual Lyon tessellation, checking EvenOdd holes
(area 300) versus NonZero same-winding contours (400), analytic quadratic/cubic
areas, all cap/join modes, affine composition, degree rotation and transform-before-
stroke semantics. A 10×10 pixel-center reference raster assigns exactly one
triangle per pixel, including the shared diagonal. Scene clipping retains original
points; encoded degenerate triangles reject. Capacity and translated-coordinate
failures do not partially append. Completely clipped geometry uses no capacity.
Custom painting checks node-local translation, explicit Path owner cleanup and
committed scene preservation on callback failure. Clone/alias/take/weak retirement,
full 64-resource registry, source-preserving build errors, moved registry and
runtime thread guards also execute.

Portable checked/unchecked suites pass. Windows `tools/check.ps1 -Headless` passes
generated/data/ABI checks, eight tooling tests, existing fake native transport
checks, actual DirectWrite/WIC CPU checks, checked/unchecked suites and 43 intended
compile-time rejections. The added fixture rejects generic entity-read copying of
an owned Path. Final application/check executables are rebuilt checked.

Separately, `tools/check-path-shader.ps1` successfully creates an actual headless
wgpu-native device and validates the updated WGSL plus the real pipeline/bindings.
There is no native window, surface, frame presentation or interactive input in
that check. It does not establish GPU pixel readback agreement or visual quality.
No live path/window/GPU presentation, real IME/accessibility, broad performance or
macOS/Linux qualification ran. Binary edge coverage, missing SVG arcs/dashes and
full canvas facade remain explicit limitations. See [path API](paths.md).

The user's supplied framework/VeryaOS references were recorded during this work
in [product direction](product-direction.md); Kit is outside active port scope.
They guide future typography, SVG/icons, backdrop materials, native bindings and
performance work rather than importing a browser or widget catalog.


## validation-t96

### T96: font family/face selection and explicit progress baseline

Executed 2026-11-10 on Windows x64. Copied `text::Font` selectors flow through
label intrinsic measurement/rasterization and editable caret/selection/hit
geometry. DirectWrite resolves the requested installed primary family before
creating the selected format. The public value is independent of native COM
objects; atlas keys contain canonical family/weight/slant/stretch.

Portable checked and unchecked runs execute copied temporary/Unicode names,
canonical defaults and trailing-byte independence, malformed UTF8/control/length/
weight/enum rejection, frame admission rollback and copied selector lifetime.
Windows CPU runs query the actual selected format attributes, distinguish default,
Arial, bold, italic and stretch cache entries, verify shared text storage, compare
actual face metrics and matching caret/selection/hit geometry, and render an
editable frame with the selected copied face. A nonexistent primary family leaves
atlas packing/cache/string state and the previous committed field snapshot intact.
Native collection/format/layout cleanup returns the tracked COM count to zero.

`tools/check-portable.ps1` and its `-Unchecked` variant pass. The complete
`tools/check.ps1 -Headless` passes checked/unchecked execution, generated bindings,
nine tooling regressions, 30 independent DirectWrite SDK facts, existing WIC/wgpu
ABI checks and 43 expected compile-time rejections. Final checked application and
check executables build. No native windows or GPU presentation are required.

The [progress ledger](port-progress.json) fixes a 100-capability GPUI-core planning
baseline, with 90 Windows/shared milestones. Kit and the future bundle/VM/QuickJS/
C API/backdrop-material product layers are excluded. T96 advances the initial
45/100 baseline to 46/100, and Windows/shared work from 45/90 to 46/90 (rounded
50% to 51%). These are equally weighted planning estimates, not exported-symbol
audit coverage, hours completed or release readiness. The transitive API audit
remains incomplete and its percentage remains unset. Scope revisions require an
explicit baseline version/rescore; missing work cannot be dropped to reach 100%.

Installed fonts only: no font files are bundled/registered by this slice. Rich
runs/wrapping/axes/features, native macOS/Linux text, live typography/IME/clipboard/
multi-window/DPI review, accessibility and broad performance remain unqualified.


## validation-t97

### T97: bundled font files and checked source identity

Executed 2026-11-10 on Windows x64. `FontRegistry`/`FontFile` own immutable copied
font input through a private DirectWrite 5 in-memory collection. Explicit
clone/take/release and weak upgrades follow the existing main-thread lease model.
Copied Font selectors borrow checked source identities; callers retain an owner.
Scoped native layouts pin owners until all native format/layout/collection
references have been released. No system-wide font installation or UI is involved.

Original deterministic TrueType fixtures are generated using only Python's
standard library. Both use `GPUI-C3-TestFont`, but A/B advances differ (600 versus
900 units at 1000 units/em). These are original rectangle glyphs, not redistributed
system or design-system fonts. Exact bytes and whole-font checksums have tooling
regressions. See Microsoft's [OpenType table reference](https://learn.microsoft.com/en-us/typography/opentype/spec/otff).

Portable checked/unchecked execution uses an explicit fixture-only fake provider
for ownership/admission. It checks copied names, short-buffer atomicity, absent
families, clone versus assignment, take, weak expiration, slot reuse, moved/closed/
thread guards, empty/oversized/malformed input and lease-full publication cleanup.
This does not imply native font parsing in the portable backend. The same unit
suite executes through the real DirectWrite provider in Windows checks.

Native CPU checks load caller-owned bytes then erase/free them, verify 24 versus
36 pixel advances for `AB` at 20px, find actual nonzero raster coverage, confirm
same-family source-specific cache entries with shared text bytes, and compare
caret/hit/selection geometry. Repeated malformed file attempts balance tracked
COM acquisitions/releases. A native layout survives caller-owner retirement via
its explicit temporary pin. After layout closure, stale selectors reject even
already-cached glyph runs; source reload gets a different key. A missing custom
primary cannot silently use installed Arial, and failed/stale frames preserve
previous committed identity and selected editor geometry.

`tools/check.ps1 -Headless` passes generated SDK bindings/data, ten tooling
regressions, 30 DirectWrite SDK facts, existing WIC/wgpu ABI checks, checked and
unchecked execution, 44 intended compile-time rejections, and final checked
application/check builds. A new negative fixture rejects generic entity-read
copying of an owned FontFile. Portable checked/unchecked suites also pass.

Windows SDK dwrite.h/_1/_2/_3 identities and most-derived overloaded method slots
are pinned in [dwrite-bindings.json](dwrite-bindings.json). The implementation
follows Microsoft's [in-memory loader ownership contract](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_3/nf-dwrite_3-idwriteinmemoryfontfileloader-createinmemoryfontfilereference)
(null owner copies bytes) and [custom font collection construction](https://learn.microsoft.com/en-us/windows/win32/directwrite/custom-font-sets-win10).

This earns TEXT-03 on the planning checklist: 47/100 overall (47%) and 47/90
Windows/shared milestones (52% rounded). Kit and future non-GPUI product layers
remain excluded. The exported-symbol audit remains incomplete, percentage unset.
Multi-file packs, production design fonts, richer typography, other OS text
backends, live font/IME/window/DPI review, accessibility and broad performance
qualification remain open. No GPU presentation or input injection ran.


## validation-t98

### T98: font and primary glyph measurements

Executed 2026-11-10 on Windows x64. Copied FontMetrics/FontMeasurements and
GlyphMeasurements expose design units, checked scaling, font bounds, ideal
primary glyph advances and typographic bounds. Baseline/underline helper formulas
and signed descent follow pinned GPUI; element line height and decorations are
not changed by this slice. Native font/glyph objects stay private.

References at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Reference | Exact Git blob | Lines |
|---|---|---|
| `crates/gpui/src/text_system.rs` | `0b75b980e6e440682a78db3e8b8ef94d71189026` | 1400 |
| `crates/gpui_windows/src/direct_write.rs` | `82ff963c1d7136af3d387f05169f9f3fcbcc0455` | 2076 |

Selected scaling, signed metric and baseline/glyph-box conversions are adapted
with Apache-2.0 attribution. C3 ownership, validation and private ABI boundaries
remain original. The port map records source links. Four selected text contracts
extend the API ledger from 34 to 38 grouped rows; these are not a denominator.

Portable checked/unchecked checks exercise negative descent and bounding origins,
baseline/underline formulas, invalid units/sizes/signs, finite-to-infinite scaling
rejection, surrogate/range guards, runtime thread checks and no atlas mutation.

Actual DirectWrite CPU checks verify original 1000-unit font metrics (ascent 800,
descent -200, box x=50/y=0/w=500/h=700), A glyph index 2, 12px ideal advance and
x=1/y=0/w=10/h=14 bounds at 20px. A second same-named font gives 18px advance and
16px outline width. Space has advance with empty bounds. A valid supplementary
scalar absent from the primary explicitly maps to glyph zero/.notdef. Installed
Segoe UI metrics also execute. Missing families and retired sources reject;
queries preserve atlas packing/cache and balance tracked native face references.

`tools/check.ps1 -Headless` passes ten tooling regressions, generated/data checks,
49 independent DirectWrite SDK GUID/layout/enum facts, existing WIC/wgpu ABI
checks, checked/unchecked execution, 44 expected compile-time rejections and final
checked builds. Portable checked/unchecked runs also pass. No native UI/input
injection or GPU presentation ran. See Microsoft's [design glyph metrics](https://learn.microsoft.com/en-us/windows/win32/api/dwrite/nf-dwrite-idwritefontface-getdesignglyphmetrics)
and [extended metric structure](https://learn.microsoft.com/en-us/windows/win32/api/dwrite_1/ns-dwrite_1-dwrite_font_metrics1)
for the native boundary.

Planning estimates stay 47% overall / 52% Windows. This advances part of the
larger metrics/cache/fallback milestone and earns no extra full checklist point.
Rich spans, element line-height/decorations, features/axes, font packs, retained
text services/caches, explicit fallback stacks and non-Windows text remain open.
Live typography/IME/DPI/accessibility and broad performance remain unqualified.


## validation-t99

### T99: two-stop gradient rendering

Executed 2026-11-10 on Windows x64. Copied gradient values feed clipped rounded
scene fills/strokes, element backgrounds and custom paint scopes. Existing solid
hover/pressed backgrounds override the base gradient. The GPU instance contract
changes from five to seven float4 attributes (80 to 112 bytes), with matching C3
offset assertions, renderer vertex descriptors and WGSL inputs/outputs.

GPUI references at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Reference | Git blob | Lines |
|---|---|---|
| `crates/gpui/src/color.rs` | `3bd893f99357051e1936f52e22c4c40d6dd24887` | 1070 |
| `crates/gpui_windows/src/shaders.hlsl` | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Two-stop values, angle/aspect geometry and selected Oklab transforms are adapted
with Apache-2.0 attribution. C3 lifetime/admission boundaries remain original.
The existing exact sRGB transfer and linear-output target remain; the upstream
gamma-2.2 approximation and dithering are not copied. See the [Oklab reference](https://bottosson.github.io/posts/oklab/)
and [sRGB conversion reference](https://www.w3.org/TR/css-color-4/#color-conversion-code).
Coincident stops get an explicit right-owned hard edge instead of division by zero.

`tests/unit/gradients.c3` executes all four cardinal angles, a nonsquare diagonal
against pinned aspect geometry, stop cropping/outside clamping, equal stops,
straight alpha, an encoded-sRGB midpoint (linear 0.21404114) and an independent
red/blue Oklab midpoint numeric anchor. Invalid angle/stops/colors and nonfinite
values reject. Scene checks cover original bounds after clipping, packed direction,
rounded stroke clamping, forged renderer payloads, empty culling, capacity failure
and no partial append. Element checks cover keyed identity, clipping, solid state
overrides, last base setter and failed/uncommitted-frame preservation. Custom
painting translates once to client coordinates and callback failure retains the
previous committed scene.

Portable checked/unchecked suites pass. `tools/check.ps1 -Headless` passes generated
bindings/data, ten tooling regressions, existing native transport/DirectWrite/WIC/
wgpu checks, checked/unchecked runs and 44 expected compile-time rejections. Final
checked executables build. Separately, `tools/check-path-shader.ps1` creates an
actual headless wgpu-native device and validates the updated shader plus the real
seven-attribute render pipeline. It creates no native window/surface and presents
no frame. This validates compilation/pipeline compatibility, not GPU pixel agreement.

The planning estimate stays 47% overall / 52% Windows: RENDER-07 also includes
underline/polychrome and broader primitives. This slice earns no additional full
checklist milestone. Gradient paths, patterns, dither, broader style/refinement,
multi-stop/radial fills, readback/live visual review and performance remain open.
No real IME/accessibility or macOS/Linux qualification ran.


## validation-t100

### T100: outer and inset shadows

Executed 2026-11-10–11 on Windows x64. Scene/Element/custom paint support copied box
shadow values, uniform rounded sources, offset/spread, zero-blur antialiasing and
blurred outer/inset masks. Element descriptions borrow a slice until admission;
Frame admission copies values into a bounded shared arena, with atomic rejection.
Outer shadows use ancestor clipping; insets layer after background and preserve
the original rounded element mask. All shadow state stays in copied C3 values.

References at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Source | Exact Git blob | Lines |
|---|---|---|
| `crates/gpui/src/style.rs` | `323c79e004fef41ffce959ac67eee2600ab50d39` | 1529 |
| `crates/gpui/src/window.rs` | `28752574dc8450390fb072f3abf3bbdfe1ebc7bb` | 10682 |
| `crates/gpui/src/scene.rs` | `a4116aa52519db1035b8b58cdc7fc2a08e6cc38d` | 949 |
| `crates/gpui_windows/src/shaders.hlsl` | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

BoxShadow fields, offset/spread/order, complementary inset geometry and the
selected Gaussian mask are adapted with Apache-2.0 attribution. Normalized
integration is algebraically equivalent to the selected four-sample integral,
with dimensionless weighting avoiding tiny-sigma density overflow. C3 admission,
arena lifetime and existing-packet WGSL adaptation remain original. Uniform radii
clamp to the source size; full per-corner shadow/style facade remains.

Portable checked/unchecked checks cover zero-blur center/edge/corner masks,
Gaussian center/half-plane behavior, one-sigma outside coverage versus an
independent normal CDF anchor, thin-box coverage versus an independent product-of-
erf anchor, rounded symmetry, inset clipping/complement, collapsed source/hole,
and finite exact-edge coverage with sigma 1e-25. These test CPU math; GPU subnormal
handling is not qualified. Scene checks verify offset/spread, three-sigma bounds,
fractional coordinates, clipped original geometry, inset metadata, malformed
packets and no append on capacity/invalid/culled input.

Frame checks verify copied temporary lists after source mutation, outer/fill/
inset/border ordering, exclusion from hit bounds, own clip versus ancestor clip,
visible tails from offscreen sources, arena-full/oversized-list atomic rejection,
and failed/aborted-frame identity/output preservation. Custom callbacks enforce
paint phase, translate local coordinates once and preserve prior output on fault.

`tools/check.ps1 -Headless` passes checked/unchecked runs, ten tooling tests,
generated/data checks, existing 49 DirectWrite SDK facts and WIC/wgpu ABI checks,
44 expected compile-time rejections and final checked executable builds.
Portable checked/unchecked runs also pass. Separately,
`tools/check-path-shader.ps1` creates a real headless wgpu-native device and
validates the updated shader and existing seven-attribute pipeline. There is no
native window, surface, input injection or frame presentation. Shader compilation
does not prove GPU pixel agreement or visual/performance quality.

The fixed planning estimate remains 47% overall / 52% Windows: RENDER-08 includes
asymmetric corners/borders and richer masks as well as shadows. No extra complete
checklist point is earned. Live typography/shadow/DPI/IME/accessibility, performance
and macOS/Linux qualification remain open.


## validation-t101

### T101: independent corners, solid asymmetric borders and rounded image masks

Executed 2026-11-11 on Windows x64. Copied Corners/BorderWidths feed Scene,
Element and custom paint. Solids, gradients, images, outer/inset shadows and focus
rings share the selected corner geometry. Solid borders use independent physical
edge widths and the selected GPUI inner-ellipse approximation. Original shape
geometry remains after rectangular clipping. Layout/hit bounds remain rectangular.

References at Zed `f0d896f2c18a543335eb155f729d36b624695591`:

| Source | Exact Git blob | Lines |
|---|---|---|
| `crates/gpui/src/geometry.rs` | `234299825c92fd53e05d284559d166cce0d33dac` | 4088 |
| `crates/gpui_windows/src/shaders.hlsl` | `2f9a00c4186c37269e1b16f63838816e42179ec1` | 1268 |

Independent half-short-side corner clamping, quadrant selection, zero-edge
suppression and inner-ellipse solid border rules are adapted with Apache-2.0
attribution. Existing shadow source mapping follows T100's pinned sources.
C3 value/admission/packet boundaries remain original.

`tests/unit/corners.c3` checks four independent corner selections, edge/center
coverage, clamp behavior, physical border widths, half-pixel transitions, zero
edge/all-zero fringe suppression and an independent quarter-ellipse numeric
anchor. It checks clipped solid/gradient/border packets, forged corner/edge/mode
rejection, independent inset source/element radii, oversized edge payload mode
separation, copied image runs with independent UV/mask clipping, no mutation on
invalid style/capacity failure, copied Element values after caller mutation,
rounded image/focus masks, last-setter precedence, rectangular hit policy and
failed/uncommitted frames. Custom callbacks check phase, local translation and
prior-scene preservation on paint failure.

The packet adds one float4 attribute: 128 bytes/eight attributes versus 112/seven.
Inset element corners and edge widths reuse the atlas payload only in their
checked modes. Source corners have their own attribute. Buffer stride, attribute
descriptors, shader inputs and C3 offset assertions agree. No new native
dependencies are added. Review identified a possible all-zero raw border fringe;
the shader now explicitly returns zero, matching CPU/Scene culling. GPU pixel
readback has not been performed for that case.

Portable checked/unchecked suites pass. `tools/check.ps1 -Headless` passes generated
bindings/data, ten tooling regressions, existing 49 DirectWrite SDK facts and
WIC/wgpu ABI checks, checked/unchecked execution, 44 intended compile-time
rejections and final checked application/check builds. Separately,
`tools/check-path-shader.ps1` creates a real headless wgpu-native device and validates
the updated shader plus eight-attribute pipeline. It creates no window/surface
and presents no frame; pipeline success does not establish pixel agreement.

T100 plus T101 cover the named RENDER-08 capability categories on the fixed
planning checklist: bounded shadows, asymmetric corners/borders and rounded image
masks. That earns its planning point without changing the denominator or criterion:
48/100 overall (48%) and 48/90 Windows/shared milestones (53% rounded). This is
not full Style/exported-symbol coverage or release readiness. Dashed borders,
arbitrary masks/subtree clips, layout/refinement integration, readback/live visuals,
DPI/accessibility/IME/performance and non-Windows execution remain unqualified.


## validation-t102

### T102: dashed border phase and style

Executed 2026-11-11 on Windows x64. Copied BorderStyle values flow through
Scene/Element/custom border paint and the CPU coverage reference. The existing
128-byte/eight-attribute packet reuses mode-5 stroke as its checked style tag;
no attributes, native dependencies or runtime downloads are added.

At Zed `f0d896f2c18a543335eb155f729d36b624695591`, BorderStyle comes from
`crates/gpui/src/scene.rs`, blob `a4116aa52519db1035b8b58cdc7fc2a08e6cc38d`
(949 lines). Straight edge fitting, nominal 2-width/1-width dash/gap, cumulative
rounded side/arc phase, neighboring corner velocities and antialias logic follow
`crates/gpui_windows/src/shaders.hlsl`, blob
`2f9a00c4186c37269e1b16f63838816e42179ec1` (1268 lines). Apache-2.0 attribution
remains. C3 copied values, shared finite-range admission and explicit degenerate
guards are original. Modulo uses a quotient truncated toward zero, matching HLSL.

Portable checked/unchecked execution verifies 2px borders with 4px dashes/2px gaps,
half-pixel transitions, fitted endpoints, continuous short edges and a reduced
single gap. Independent double-precision cumulative-perimeter anchors cover a
120×80 rounded shape with radii 8/12/16/4 and widths 2/4/3/1: top phase coverage
0.453672916, right 0.530658674 and bottom-left arc 0.377484249. The top-right arc
checks the slower neighboring velocity. Zero sides/all-zero masks, a lone side's
corner, tiny representable widths and rejection of nonrepresentable float phase
also execute.

Packet tests cover original phase after clipping, unknown style tags, forged
range failures, invalid-style-before-cull and capacity rollback. Frame tests cover
copied style after caller mutation, independent solid focus rings, unknown enum
admission, paint-time arithmetic failure, uncommitted output and legacy uniform
width/radius routing. Custom callbacks preserve local translation/phase and retain
the prior committed scene on paint fault. The malformed enum fixture forges local
storage explicitly; ordinary C3 checked casts correctly reject out-of-range values
before the API is entered.

Portable checked/unchecked suites pass. `tools/check.ps1 -Headless` passes generated
bindings/data, ten tooling regressions, existing 49 DirectWrite SDK facts and
WIC/wgpu ABI checks, checked/unchecked execution, 44 intended compile-time
rejections and final checked executable builds. Separately,
`tools/check-path-shader.ps1` validates the actual updated WGSL and pipeline on a
real headless wgpu-native device. No native window/surface/presentation or input
injection runs. Compilation/pipeline compatibility is not GPU pixel agreement.

Planning estimates remain 48% overall / 53% Windows. This improves the existing
rendering capability; it earns no extra full checklist point. Full Style/layout/
refinement/combined-quad services, GPU readback/live DPI/visual/performance,
accessibility/IME and macOS/Linux qualification remain open.


## validation-t103

### T103: actual offscreen GPU pixel comparisons

Executed 2026-11-11 on Windows x64 using wgpu-native v29.0.1.1, NVIDIA GeForce
RTX 5090, reported driver 621.14, selected backend Vulkan (enum 6). Both checked
and optimized unchecked executions pass **42 frames / 1,259,904 RGBA channel
comparisons**, with no values outside their stated bounds. This is focused
single-adapter evidence. It does not qualify Direct3D, other GPUs or other OSes.

`tools/check-renderer-pixels.ps1` is an explicit opt-in GPU check, separate from
ordinary `tools/check.ps1 -Headless`, which still requests no GPU device and
opens no window. The new tool creates no native window, surface or presentation
and does not inject input, activate layouts or access the clipboard.

Production renderer uploads, client-to-clip instance conversion, WGSL, pipeline,
texture bindings, blend state, pass encoding and submission are shared with the
diagnostic. Only the destination is an offscreen RGBA8 sRGB texture. Native
texture-to-buffer copy and map/read/unmap use generated private ABI. The 96×80
target exercises 384-byte pixel rows copied through 512-byte aligned GPU rows;
the returned tightly packed output contains no padding. Mapping callback userdata
stays in stable heap mailboxes until device/instance retirement. A callback only
updates its atomic result; UI and lease state are not touched. The diagnostic is
private and bounded to 512×512 and 64 captures. Address/thread/closed/quota checks
remain active in unchecked builds; this is not a general capture API.

The frames exercise clear/color channel order and sRGB encoding; two translucent
overlapping quads over opaque and transparent clears; uniform/asymmetric/clamped
corners and clipping; six angles in each sRGB/Oklab gradient space; equal-stop hard
edges; legacy uniform inward strokes; solid/dashed equal/unequal/zero-sided borders;
zero/1/4/9-radius outer/inset shadows with offset/spread and distinct corners;
scaled tinted sRGB RGBA image texels after source-owner release; actual DirectWrite
grayscale glyphs (231 fractional-coverage pixels); Lyon rectangle/hole geometry
with translucent shared-edge coverage; white-atlas reset after text; and a forged
all-zero-edge rounded border packet that must stay empty. Pixel centers compare
against CPU color math, public coverage references, raw source image/mask bytes,
and an independent rectangle/hole membership expectation. These are CPU-reference
comparisons, not upstream screenshot goldens or a separate GPU shader implementation.

The first strict ideal-float comparison failed at faint masked pixels. A separate
96-value white alpha ramp on transparent clear isolated source-factor rounding:
all 96 values fit UNORM8 alpha quantization within one output byte. For example,
source alpha 0.0015625 produces RGB/alpha 0/0; 0.0030208 produces RGB/alpha 13/1.
This is observed behavior of this backend, not a universal hardware rule. The
[Vulkan blending specification](https://docs.vulkan.org/spec/latest/chapters/framebuffer.html#framebuffer-blending)
permits basic blend computation precision bounded by destination representation.
The test therefore derives masked border/shadow/glyph RGB bounds by allowing half
a UNORM8 source-alpha step **before** sRGB encoding, plus two encoded rounding
steps. Alpha coverage is independently checked within one byte on transparent
clear. Other comparisons retain at most two encoded steps; clear/ramp use one,
and empty zero-edge output is exact. Largest deviation from the ideal unquantized
reference is 6/255 in dark RGB; the test does not use a blanket six-byte tolerance.
No production shader change was needed for this discrepancy.

Moved/closed/wrong-thread sessions and invalid output length, scene and quota are
rejected before publication; all caller sentinel bytes remain unchanged. Native
failure/device-loss behavior is guarded but not fault-injected here. Callback
source behavior was inspected in pinned
[wgpu-native lib.rs](https://github.com/gfx-rs/wgpu-native/blob/v29.0.1.1/src/lib.rs):
buffer mapping uses a completion closure driven by device polling and returns
NULL_FUTURE; the aborting InstanceWaitAny export remains unbound.

`tools/check.ps1 -Headless` passes checked/unchecked ownership/UI/native CPU checks,
11 tooling tests, 45 intended compile-time rejections (including diagnostic
privacy), 951 wgpu ABI facts and 288 descriptor-default fields, existing DirectWrite
and WIC facts, and final checked builds. The generated subset is now 55 functions,
129 transitive types and 43 initializers. The generator's new pointer-return
regression prevents misparsing Clang's `void *(args)` spelling.

Planning estimates remain **48% overall / 53% Windows**, fixed denominator, Kit
excluded. This strengthens existing capability evidence without awarding another
full checklist point. Live surfaces/DPI, broad visual/performance/IME/accessibility,
path edge antialiasing, SVG/provider breadth and macOS/Linux remain open.


## validation-t104

### T104: parsed static SVGs and tinted vector icons

Executed 2026-11-11 on Windows x64. The private SVG kernel uses resvg/usvg 0.46.0
and tiny-skia 0.11.4 from pinned GPUI's dependency lock. All 37 selected registry
packages are exact-version/checksum locked. Source identities and license notice
hashes are retained in native/svg/pin.json; imported notices preserve exact bytes.
An explicit bootstrap fetched five missing pinned archives into the project-local
cache; ordinary builds remain offline and application startup downloads nothing.
The original C3 wrapper shares GPUI's ExactSize raster pattern, preserving upstream
Apache attribution. It adds no Kit code or integration into Helios.

Public C3 Registry/Document/WeakDocument ownership uses explicit clone/take/release
and checked upgrades. Native packets/pointers stay in render/svg; a typed private
Vector seam separates them from the asset API. Source XML is needed only during
parse. COLOR raster returns straight-alpha sRGB RGBA images, explicitly converted
from premultiplied native pixels; ALPHA preserves antialiased coverage with white
RGB for existing image tint. Exact sizes, private ABI version/size, source/node/
nesting and finite-scale bounds validate before publication. Unsupported elements
and nonlocal hrefs reject according to the [static subset](svg-assets.md).

Portable checked and optimized unchecked execution uses the actual native kernel.
Independent anchors check a half-alpha #804020 rectangle, transparent exteriors,
nonuniform exact-size scaling, 96-DPI point units, gradients, circles with clip
paths, antialiased edges, even-odd holes and local use/translate. Caller mutation
does not change parsed geometry. Clones, alias rejection, take, weak retirement,
slot reuse, thread/moved/closed guards, malformed UTF8/XML, unsupported content,
input/node/depth limits, lease/object/target-image capacity, finite-scale overflow
and successful retry execute. A private native allocation counter verifies parsed
document retirement and cleanup after failed registry admission. Rust operations
contain ordinary panics at the FFI boundary; process-aborting allocation failures
are not claimed recoverable.

Element tests exercise existing picture fit/corners and copied atlas bytes after
document/source retirement. Failed SVG frames preserve committed scene and exact
element identities. CustomContext.sprite checks phase before owner access,
translates local coordinates once, copies atlas pixels and respects paint rollback;
explicitly adopted payloads release cloned images through existing reverse cleanup.

The actual GPU pixel tool now passes **44 frames / 1,321,344 channel comparisons**
in checked and unchecked builds. Two added SVG frames test COLOR and ALPHA output,
tinting, clipping, alpha blending and image upload after source image retirement.
The adapter reports NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. Precision
bounds and the maximum 6/255 ideal dark-RGB deviation retain the T103 documented
UNORM8 factor envelope; alpha is checked independently. GPU upload compares
against CPU raster bytes; CPU vector anchors separately check SVG interpretation.
No native window, surface, presentation or desktop input runs.

Windows `tools/check.ps1 -Headless` covers generated/data/ABI checks, 13 tooling
regressions, 46 intended compile-time rejections, checked/unchecked runtime checks
and final checked builds. Both SVG modules are invoked by the Windows and portable
runners; a focused tooling check guards their registration. Existing 951 wgpu ABI
facts, 288 descriptor defaults and DirectWrite/WIC checks remain unchanged.

Planning estimates remain **48% overall / 53% Windows**, Kit excluded. Static SVG
rendering advances partial RENDER-06; named provider/cache services and the full
SVG facade remain open, so no full checklist point is added. Live/DPI, broad visual/
performance/IME/accessibility and macOS/Linux qualification remain unexecuted.


## validation-t105

### T105: owned named asset sources

Executed 2026-11-11 on Windows x64. The selected load/list/default-source contract
follows GPUI assets.rs at Zed f0d896f2c18a543335eb155f729d36b624695591, blob
cb8b47ed0166ba1bf67842766cd50cdd30e8a6d2 (133 lines). Apache-2.0 attribution is
retained. Copied names, explicit C3 byte/source ownership, private typed erasure,
scoped sinks and main-thread runtime guards are original.

Portable checked and optimized unchecked execution verifies binary input copies,
zero-byte owners versus missing, weak retirement/slot reuse, alias rejection,
explicit take, copied embedded names/bytes after caller mutation, prefix/all-name
listing, deterministic sorting, output capacity rollback, empty source behavior,
invalid names/UTF8, and duplicate embedded admission. Typed adopted and plain
provider adapters both execute. Their tests cover callback faults after staging,
found/written disagreement, duplicate writes, caught sink faults, invalid/duplicate/
overflow/faulted lists and unchanged caller list output.

Temporary independent owner pins permit external source retirement during a
callback. The model remains live until scope cleanup and disposes once; its saved
context already rejects during disposal. Saved load/list contexts reject on later
calls and after source reuse. Same-registry recursive load/list and lifecycle
mutation reject; nested different registries execute, while a forged context using
another registry pointer/current serial rejects its mismatched registry identity.
Wrong-kind/thread/moved/closed and serial exhaustion checks remain normal runtime
branches. Source pin lease exhaustion never invokes a callback. Failed typed
adoption preserves caller-owned model/blob, and full embedded-source admission
can be retried. Explicitly cloned existing blobs retain identity and survive model
retirement; foreign output registries reject without consuming provider ownership.

Windows headless verification includes both asset fixtures in checked/unchecked
runtime suites, generated/data/ABI/tooling checks, 49 intended compile-time
rejections (three new asset ownership/adoption cases), and final checked builds.
The suite opens no native window, performs no presentation and injects no input.
No new native dependency or GPU shader change is introduced. Existing offscreen
pixel evidence remains from T104; this milestone does not claim new GPU execution.

Planning estimates remain 48% overall / 53% Windows. SVG source caching is T106;
the general asynchronous Asset/CachedLoad, App services, Send/Sync semantics,
platform adapters and broad performance/IME/accessibility qualification remain open.


## validation-t106

### T106: parsed/raster cache over named SVG providers

Executed 2026-11-11 on Windows x64. Cache keys use copied canonical asset names,
exact output sizes and explicit color/alpha mode. Source/document/image owners
are independent checked leases. External registries retain their existing storage
lifetime requirements; the cache never closes them. No native dependency or shader
code changes. Selected source/render contracts remain pinned to T104/T105 GPUI
references; the bounded C3 cache and resource-admission policy are original.

Portable checked and optimized unchecked suites execute the actual resvg kernel.
Tests verify hit image identity with distinct leases, one parsed document shared
across three size/mode variants, one source/parse attempt for those variants,
unchanged entries/recency after missing or malformed sources, and registry closure
guards while cached owners exist. Invalidation drops all variants and parsed state;
returned images survive cache close independently. Native parsed-document counters
return to their baseline after cleanup.

Separate limits exercise raster eviction while retaining parsed data, document
eviction with all paired images, and document LRU refresh on an image hit. Images
held by callers remain readable after eviction; weak references expire after the
last independent owner retires. Full image/document registries, caller output-lease
failure and hit-clone exhaustion preserve entries/LRU, release unpublished parsed
trees/raster resources and permit retry. Source-pin failure and invalid limits keep
the cache unopened. Address/thread/mode/size/clock guards and closure after empty
external stores close execute in both build modes.

Typed provider callbacks attempt lookup/invalidate/clear/close/stats reentry and
receive CACHE_BUSY. A staged provider fault publishes no cache entry. Changed
provider bytes do not affect a hit; explicit invalidation loads the new blue image
while prior red snapshots remain unchanged. Cache disposal marks its closed
tombstone before the last provider model disposer runs. An Element image frame
finishes with copied RGBA pixels and unchanged hit behavior after both the caller
and cache owners retire during frame admission.

The explicit offscreen GPU tool passes **45 frames / 1,352,064 channel comparisons**
in checked and unchecked builds on NVIDIA GeForce RTX 5090, reported driver 621.14,
Vulkan backend enum 6. Three named cached SVG frames cover color, alpha+tint+clip
and a repeated color hit. Their counters show one source/parse attempt, two raster
attempts and one hit. They compare rendered pixels with CPU raster bytes; the
existing CPU vector fixtures independently check SVG interpretation. T103's
UNORM8-factor precision envelope is retained, including a maximum 6/255 deviation
from ideal dark RGB. No native window, surface, presentation or input injection.

Windows headless checks pass checked/unchecked runtime suites, both cache runner
registrations, 13 tooling tests, 50 intended compile-time rejections (including
generic cache copies), existing generated/data/ABI checks and final checked builds.
No broad platform, timing, memory, idle, IME or accessibility qualification runs.

The fixed checklist's SVG/icon-rendering-and-providers category now has parsed
static assets, named embedded/custom sources and reusable raster output through
real CPU/GPU execution. This earns RENDER-06 without changing weights or scope:
**49% overall / 54% Windows** (49/90 shared/Windows points), Kit excluded. It does
not close the full SVG/Asset/Window APIs: generic async tasks, App dependencies,
DPI/supersampling, remaining SVG content and other platforms remain partial.


## validation-t107

### T107: copied OpenType features and native typography

Executed 2026-11-11 on Windows x64. Selected value/lookup/calt-helper behavior
follows pinned GPUI text_system/font_features.rs; DirectWrite default application
follows gpui_windows/direct_write.rs at the existing pinned Zed commit. Apache
attribution is retained. The C3 bounded copied representation, canonical storage,
private ABI and test fixtures are original.

Portable checked/unchecked value checks cover four-byte alphanumeric tags, full
uint parameters, copied mutable inputs, preserved pair order/duplicates/first
lookup, absent versus disabled, calt-only disable helper, unused-storage
canonicalization, excess capacity and unchanged short output. Features
participate in canonical font identity. Forged tags/counts reject before an empty
atlas run or Frame node admission, and a Frame copies settings before caller
mutation.

Actual DirectWrite CPU tests use a newly generated original font with a 600-unit
A/B advance and an unencoded 900-unit alternate. GSUB 1.0 DFLT/latn scripts expose
calt and ss01 SingleSubst format-2 lookups for A and B. At 20px, AB widths are
30px by default, 24px with calt off, 30px with ss01/calt off, and 36px with both
features. The raster coverage increases with the known wider outlines; two
equal-advance feature choices have distinct weighted pixel placement. Feature
variants do not alias atlas runs; exact repeats reuse them and share copied text
bytes. Caret advances, hit boundaries and selection widths match the selected
shaping. A real layout typography getter confirms the full UTF16 range and final
calt override. A field retains calt-off geometry after caller mutation; malformed
feature frames preserve committed identity/caret.

The real private typography adapter also executes against fake COM tables that
inject create failure, failure with a nonnull partial reference, every AddFeature
position and SetTypography failure. Acquired references balance in every case.
Tests verify pinned default order/zero overrides, duplicate nonzero pairs, full
uint values, invalid admission before native creation, and 16 entries plus three
defaults. The fake transport is failure evidence, separate from actual DirectWrite
shaping/raster/geometry execution. Existing reference counters return to baseline.

Independent pinned Windows SDK C/C3 verification grows from 49 to **59 facts**,
adding feature/range sizes/offsets and native tag constants. Method slots/GUIDs
for typography and layout setters/getters are regenerated from unchanged pinned
headers. No new SDK/native package dependency is added. Font fixture reproduction
and whole-font checksums pass; a separate parser checks GSUB script/feature/lookup
records and alternate metrics. The original 600/900 fixtures remain byte-identical.

The explicit GPU tool passes **49 frames / 1,474,944 channel comparisons** in
checked and unchecked builds. Four added feature frames verify the expected
advances, then compare uploaded grayscale glyph masks against CPU atlas bytes.
The adapter reports NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. T103's
documented UNORM8 factor envelope remains, with maximum ideal dark-RGB difference
6/255. No window/surface/presentation/input injection occurs. This is focused
single-adapter evidence, not broad text/platform qualification.

Focused typography and portable suites pass in checked and optimized unchecked
builds. Windows headless checks pass generated/data/ABI checks, 14 tooling tests,
50 intended compile-time rejections, checked/unchecked runtime suites and final
checked builds. The extended final raster-coverage assertions also pass the
focused actual typography tool.

Planning estimates remain **49% overall / 54% Windows**, Kit excluded. This
advances the shaping-features portion of partial TEXT-04; rich styled spans and
other typography capabilities remain. Audited exported API coverage remains unset.


## validation-t108

### T108: shared-layout mixed-font runs

Executed 2026-11-11 on Windows x64. Selected UTF8 lengths/font-run conversion and
single-layout ranged font application follow the existing pinned GPUI text_system.rs
and gpui_windows/direct_write.rs. Apache-2.0 attribution remains. The bounded copied
C3 values, explicit source pins and checked publication are original.

Portable checked and optimized unchecked runs verify copied input, exact coverage,
scalar boundaries including supplementary UTF8, rejected zero/overrun/partial/17-run
inputs, inclusive 16 runs, adjacent identical-font coalescing, canonical unused
storage, unchanged short output and forged count rejection. Static Frame and
erased descriptions capture caller run values; fields reject run formatting.

Actual DirectWrite checked/unchecked execution combines original narrow/wide font
files with the same family name in one layout. At 20px, AB measures 30px; reversing
the fonts retains 30px width but changes the raster and moves the first caret from
12px to 18px. Hit thresholds and selection geometry follow those advances. Exact
atlas repeats reuse the entry; reordered font identities separate entries while
sharing copied text bytes. Crops retain full-line advance. Sixteen alternating
font spans measure 240px. Original GSUB features independently apply to A/B ranges.
An actual typography getter verifies that the final B in A/emoji/B starts at UTF16
offset three despite a four-byte supplementary UTF8 scalar. This is range-conversion
evidence, not emoji raster/color or language qualification.

Five private range-setter HRESULT failures execute against fake COM tables and
stop at the failing operation. Actual missing-family failure after an earlier
successful range leaves atlas cache/text/placement unchanged. Source leases remain
upgradable after caller release while a native layout lives, then retire on close.
A stale source rejects even a previously cached line. Native success/partial-failure
references return to baseline. Static Frame production measurement/paint executes;
a later native range failure preserves committed identity and atlas.

The focused typography tool and portable suites pass checked and unchecked.
The offscreen GPU suite passes **52 frames / 1,567,104 channel comparisons** in both
modes, with zero envelope violations. Three added mixed-font/feature frames compare
production grayscale upload/draw output against CPU atlas coverage. NVIDIA GeForce
RTX 5090, driver 621.14, Vulkan enum 6. The existing T103 UNORM8 source-alpha
quantization envelope remains; maximum ideal dark-RGB error is 6/255, not a blanket
six-code tolerance. No window, surface or presentation is requested.

Private COM setter/getter slots regenerate from the unchanged pinned Windows SDK.
Existing **59 independent DirectWrite ABI facts** remain; no new native layout type
or dependency is introduced. The full headless suite passes 14 tooling tests,
50 intended compile-time rejections, 59 DirectWrite/951 wgpu ABI facts and 288
wgpu initializer defaults, checked/unchecked runtime suites and final checked builds.
Broad platform, visual, performance, accessibility and IME qualification
remain deferred and unclaimed. Fixed run arrays add bounded CPU descriptor storage;
no memory/performance target has been measured for this increment.

Planning estimates stay **49% overall / 54% Windows**, Kit excluded. TEXT-04 remains
partial for per-run paint styles and the full rich-text facade; TEXT-06 line height,
tracking and decorations is still open. Audited exported API percentage remains unset.


## validation-t109

### T109: rich static text paint

Executed 2026-11-11 on Windows x64. Selected TextRun/decoration values, background-
independent glyph grouping and solid-decoration baseline formulas follow pinned
GPUI text_system.rs, text_system/line.rs, style.rs and window.rs. Alternating
next-up font sizes follow pinned gpui_windows/direct_write.rs's paint-boundary
ligature policy. Apache-2.0 attribution remains. Copied bounded C3 values, private
effect markers, staged mask publication and ownership integration are original.

Checked and optimized unchecked portable checks cover copied canonical paint,
identical style coalescing, background-only glyph grouping, invalid active colors
and decoration thickness, inactive storage canonicalization, oversized/forged
counts, scalar splits and nested invalid features. Frame and erased descriptions
capture styles before caller mutation. Scene ordering is background/glyph/solid
decoration; capacity failure restores the prior instance count.

A deliberately nonexistent family is accepted only by a synthetic portable test
adapter. Its second raster operation writes partial temporary bytes then fails.
The test checks every atlas byte by weighted checksum, as well as cache/text/shelf
metadata, before/after failure. Exact style reuse bypasses that failing adapter;
eight-entry capacity rejects before raster. This proves staging/failure behavior,
not native shaping or raster fidelity.
Synthetic rectangle overflow and insufficient raster placement also reject before
mask publication and retain every prior atlas byte and relevant metadata.

Actual checked/unchecked DirectWrite tests use original narrow/wide rectangle
fonts with the same family name. AB measures 30px at 20px; separate native effect
masks contain only their selected A/B glyphs. Background and underline/strike
extents follow the known 12px/18px native advances. Measure/caret/hit/selection
share that geometry. Decoration positions match actual native baseline formulas.
Background-only changes produce one glyph group. All 16 alternating font/color
groups produce nonempty independent masks at 240px line width. Empty geometry
remains valid. An actual effect getter confirms B's UTF16 range after a four-byte
supplementary UTF8 scalar; this is conversion evidence, not emoji qualification.

Actual native layouts retain marker references and release them on close. Fake
COM tables execute all five effect/size failures across three groups, including
partial retained outputs; every marker/native count balances after layout-first
cleanup. Marker IUnknown queries, unsupported interface rejection and inactive
queries are checked. Actual late missing-family failure preserves rich metadata;
retired font sources reject cached rich pixels. Production static Frame paint
retains captured caller colors and correct ordered instances. A failed later
frame retains committed identity/scene. Existing native references return to baseline.
Five later metrics/line-metrics/dimension/overhang failures also unwind every
previously retained marker; ten setup failure phases are exercised in total.

Windows SDK C/C3 verification grows to **63 facts**, adding independent line-metric
size/height/baseline/BOOL offsets. New method slots regenerate from the unchanged
pinned SDK headers. No new native dependency is added.

The GPU suite passes **55 frames / 1,659,264 channel comparisons** in checked and
unchecked builds, zero envelope violations. Added fixtures cover actual rich
glyph masks, ordered colors/background/solid decorations, clipping and translucent
foregrounds on transparent clear. Independent pixel composition uses CPU atlas
coverage and native geometry. NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6.
The documented T103 UNORM8 source-alpha half-step envelope remains, with 2 output
code RGB allowance/1 alpha code; maximum ideal dark-RGB difference is 6/255, not a
blanket six-code tolerance. No window/surface/presentation/input injection occurs.

Full headless checks pass 14 tooling tests, 50 intended compile-time rejections,
63 DirectWrite and 951 wgpu ABI facts, 288 wgpu initializer defaults,
checked/unchecked runtime suites and final checked builds. Extended final
16-group/empty/Unicode-effect assertions also pass the focused checked/unchecked
typography tool. Focused portable and GPU tools pass in both modes.

TEXT-04 earns its fixed capability point for bounded styled spans plus OpenType
features: **50% overall / 56% Windows** (50/90), Kit excluded. This is a planning
estimate, not exported API coverage or release readiness. Wavy/ink exclusions,
line height/tracking, richer text facade and broad platform/performance/language/
IME/accessibility qualification remain. No measured memory/performance claim.


## validation-t110

### T110: copied line height and product tracking

Executed 2026-11-11 on Windows x64. Baseline centering and line-decoration placement
follow already pinned GPUI text_system/line.rs and text_system.rs. Apache-2.0
attribution remains. Copied option storage and character tracking are original C3
work; tracking is a product extension, not an upstream GPUI API completion claim.

Checked/optimized unchecked portable tests cover natural defaults, inclusive
height/tracking bounds, signed tracking, NaN/infinity rejection before native/empty
publication, explicit empty line height, copied Frame options and rejection of
invalid or unsupported bitmap-label settings.

Actual DirectWrite uses the original rectangle font. At 20px, natural/40px/8px
line boxes retain exactly **71,400 total coverage units** and the same advance;
glyphs are shifted, not rescaled or lost outside a short line box. Native line
spacing getters confirm uniform mode, height 40px and centered baseline 26px.
Caret/selection height and hit Y normalize to that line box because native
glyph hit metrics retain natural font height. Both tall and short cases execute.

Positive 3px tracking changes AB from 24px to 30px and its first caret to 15px;
−2px gives 20px advance. A −20px setting clamps advances to zero. Fractional
40.5px height/0.5px tracking retains 25px advance and a 12.5px first caret.
An actual character-spacing getter confirms zero leading/minimum, requested
trailing spacing and full UTF16 range, including a supplementary UTF8 scalar.
This is conversion/spacing evidence, not emoji or language qualification.

Monochrome/font-run/rich prepare, crops, measure and geometry all retain options.
Mono and rich cache entries distinguish both fields and exactly reuse repeats.
Styled underline/strike under added leading use natural ascent/descent, with
known Y anchors 28.472px/17px at a 40px line box. A valid height that lacks atlas
padding headroom rejects without metadata changes. Production committed fields
use tracked caret/hit and requested height; invalid option frames preserve prior
identity/caret. All actual native reference counters return to baseline.

Fake private COM tables exercise failed optional interface queries with null and
nonnull outputs, character-spacing failure and line-height setter failure.
Every partial interface reference releases. Height-only, malformed, empty-tracking
and natural options avoid unnecessary optional-interface calls. This failure
evidence is separate from actual native spacing/raster execution.

Independent pinned SDK C/C3 verification grows to **66 facts**, adding uniform
spacing enum, layout1 IID and FLOAT size. Set/get line spacing and character
spacing slots regenerate from unchanged pinned headers. No new native dependency.

Checked and unchecked GPU suites pass **59 frames / 1,782,144 channel comparisons**,
zero envelope violations. Four added frames cover tall/short line boxes, positive/
negative tracking and actual rich background/glyph/decoration output. Production
draw/upload uses CPU atlas coverage as the pixel reference. NVIDIA GeForce RTX
5090, driver 621.14, Vulkan enum 6. T103's source-alpha UNORM8 half-step envelope
and 2 RGB/1 alpha output-code allowances remain; maximum ideal dark-RGB error is
6/255, not a blanket six-code tolerance. No window/surface/presentation/input
injection occurs.

Full headless checks pass 14 tooling tests, 50 intended compile-time rejections,
66 DirectWrite/951 wgpu ABI facts, 288 wgpu initializer defaults, checked/unchecked
runtime suites and final checked builds. Final fractional/UTF16/crop/rich geometry
assertions also pass the focused checked/unchecked typography tool.

Planning estimates stay **50% overall / 56% Windows**, Kit excluded. TEXT-06
advances but remains partial for remaining decoration/typography controls. The
tracking extension adds no score. API coverage stays unset. Broad platform,
performance, language, visual, IME and accessibility qualification is unrun.


## validation-t111

### T111: analytic wavy underlines and explicit exclusions

Executed 2026-11-11 on Windows x64. Selected 1× stroke/origin snapping, band bounds
and explicit exclusion semantics follow pinned GPUI window.rs/util.rs. Analytic
wave coverage follows gpui_windows/shaders.hlsl. Apache-2.0 attribution remains.
C3 copied geometry, bounded admission, private mode packing and phased rich-text
integration are original.

Checked/optimized unchecked portable tests cover half-toward-zero ties, positive
thin-width/stroke clamping, maximal stroke with narrow width, quarter-period crest,
trough and antialias numeric anchors, nine-stroke period and clipped band bounds.
Malformed/overflowed geometry and forged raw wave payloads reject. Unsorted,
overlapping, inverted/outside and fully covering exclusions execute; the inclusive
64-span case emits 65 nonoverlapping gaps, while 65 inputs reject before culling.
NaN spans reject. Every split retains the original shape/phase. Partial Scene
capacity failure restores the prior count.

Custom callbacks verify PAINT-only admission, local origin/span translation,
expired frame rejection and committed Frame rollback after a later invalid span.
Copied styles retain the wavy flag, and wavy strike rejects. A synthetic portable
text adapter additionally sorts/unions 64 reversed overlapping native-style
regions into one wave. This validates grouping, not native shaping or rasterization.

Actual checked/unchecked DirectWrite fixtures verify authored wave bands, canonical
rich cache identity/reuse and source-snapped procedural instances. Frame painting
retains a captured wavy flag after caller mutation. A review found phase restarting
at font/background boundaries; matching resolved wave styles now coalesce logical
ranges and connected native regions. Original narrow/wide font files with different
foregrounds and the same explicit wavy tint produce one continuous 30px band.
Existing font/native reference counters return to baseline.

Checked and unchecked offscreen GPU suites pass **63 frames / 1,905,024 channel
comparisons**, zero envelope violations. Added cases cover rich continuous waves
across a font/foreground boundary, source-snapped fractional thickness, content
clipping and overlapping exclusions with unchanged original phase. Standalone
pixel references independently evaluate the pinned formula; **278 fractional-
coverage pixels** exercise its antialias ramp. NVIDIA GeForce RTX 5090, driver
621.14, Vulkan enum 6. The T103 UNORM8 source-alpha half-step envelope remains,
with 2 RGB/1 alpha output-code allowances; maximum ideal dark-RGB error is 6/255,
not a blanket six-code tolerance. No window/surface/presentation/input injection.

The 128-byte/eight-float4 Quad layout is unchanged; mode 6 uses existing fields
and no atlas texture sampling. No native dependency, SDK structure or wgpu binding
is added. Full headless checks pass 14 tooling tests, 50 intended compile-time
rejections, 66 DirectWrite/951 wgpu ABI facts, 288 wgpu initializer defaults,
checked/unchecked runtime suites and final checked builds. Final portable region-
union/boundary assertions pass both modes as well.

TEXT-06 earns its fixed capability point for the accumulated line-height and
typographic decoration controls: **51% overall / 57% Windows** (51/90), Kit excluded.
The original tracking extension earns no extra point. This is a planning estimate;
audited exported API coverage remains unset. Full TextStyle/Window/handler/DPI
facades, automatic ink discovery, wrapping and broad language/visual/platform/
performance/IME/accessibility qualification remain. No such qualification is claimed.


## validation-t112

### T112: shaped-cluster wrap planning foundation

Executed 2026-11-11 on Windows x64. This milestone implements the shared planner
and copied native geometry, not responsive wrapped painting or truncation.

The private service builds ICU segmenter 2.3.0 with the exact non-complex-script,
compiled-data configuration from pinned GPUI. All 31 locked registry versions
and archive checksums match the upstream workspace lock; 28 packages are selected
by this release build. Exact license/notice bytes and their hashes are retained.
Normal builds execute locked/offline; first cache population required an explicit
project-local bootstrap. The generated release DLL is 167,936 bytes in this local
build; this artifact size is not startup, memory, distribution or performance
qualification.

Checked and optimized unchecked portable/native typography tests execute actual
ICU breaks for words, NBSP, word joiner, combining text, emoji ZWJ, CJK and hard
breaks, with exact byte offsets and empty/inclusive 2048-byte cases. Invalid UTF8,
pointer/capacity rejection and private output/count preservation execute. Copied
synthetic cluster fixtures verify last-word opportunities, emergency wrapping,
zero/exact width, oversized combined clusters with interior ICU opportunities,
visual RTL ordering, empty rows, explicit clamp and inclusive 64-row capacity.
Needing 65 rows without a clamp rejects. Forged counts, coverage, visual indices,
width/limit values and nonfinite geometry reject before planning.

An original reproducible GSUB type-4 font maps AB to one 900-unit ligature.
Actual DirectWrite at 20px returns two 18px/two-byte clusters for ABAB; explicit
liga=0 returns four 12px/one-byte clusters. Wrap boundaries preserve those actual
shapes. Native supplementary UTF16 converts to exact UTF8 source coverage;
mixed feature ranges, rich color boundaries, height and tracking share existing
whole-line configuration. Empty layouts copy no clusters. Geometry snapshots
preserve atlas pixels/cache/placement, remain usable after source release and
reject stale sources on fresh admission. Native references return to baseline.

Private fake-query failures exercise native error/count overflow, zero lengths,
UTF16 coverage mismatch and first/later hit-test failure. None publish caller
cluster data or counts. Thread rejection remains enabled in optimized unchecked
execution. Independent SDK/C3 comparisons grow from 66 to **71 DirectWrite
facts**, including cluster size, length/flag offsets and separately materialized
can-wrap/RTL bit masks. The generated method slot comes from the unchanged pinned
Windows SDK headers.

The full headless suite passes **17 tooling tests**, 50 intended compile-time
rejections, checked/unchecked runtime checks, 71 DirectWrite/951 wgpu facts,
288 wgpu initializer defaults and final checked builds. Final additional
native failure-path tests pass both checked and unchecked typography runs;
portable checks also pass both modes. No new GPU path changed or ran for T112;
the previous T111 63-frame GPU evidence remains scoped to T111. No window,
surface, presentation, real clipboard operation or input injection ran.

The planner adapts selected pinned GPUI rules over copied clusters; its geometry
is not the entire upstream per-glyph layout and does not establish full bidi,
fallback, shaping, language or pixel equivalence. Responsive measurement/painting,
hard-line paragraphs, wrapped editor geometry, start/end/middle/custom-affix
truncation, other platforms and broad IME/accessibility/performance qualification
remain. **TEXT-05 stays unearned: 51% overall / 57% Windows (51/90)**, Kit excluded.
Audited exported API coverage remains unset.


## validation-t113

### T113: original-shape wrapped mono/font-run raster

Executed 2026-11-11 on Windows x64. The atlas now rasterizes selected original
glyph clusters into planned visual rows. It adds no native dependency or shader.
Responsive Element layout, rich paragraphs and truncation remain separate work.

Checked and optimized unchecked actual DirectWrite typography checks verify that
two AB ligatures paint once each in two rows: **114,240** coverage units versus
**57,120** for one independently prepared ligature. Each integer-height row matches
that original whole-ligature mask pixel for pixel. Explicit liga=0 produces four
painted rows. Mixed font/feature spans, word-space opportunities, line height,
zero-width/empty measurement, explicit clamp/overflow and exact cache reuse execute.
Raster-height overflow preserves placement/cache and cached masks do not bypass
stale source checks. Native layout/font/glyph-analysis references balance.

Review found that reusing original whole-line overhang can crop a negative-bearing
glyph moved to a new row start. The adapter now measures every selected row's
actual ink bounds before placement. A new original reproducible font gives B a
−200-unit left bearing. The moved B retains its left ink and matches an independent
single-line B mask across the complete tested row. Earlier fixture bytes remain
unchanged and all whole-font checksums reproduce.

Private callback fixtures validate cluster-map expansion to every glyph in a
selected cluster; partial UTF16 cluster selection, bad maps/source ranges, nonfinite
advances/offsets and native glyph capacity reject. Captured fake native analyses
verify original glyph IDs/offsets, advance-prefix origins with both RTL signs and
disjoint selected groups. These are private adapter tests, not native RTL shaping
or language qualification. Eight new independent SDK/C3 facts cover glyph offset
and glyph-description layouts, bringing the DirectWrite comparison to **79 facts**.

Portable synthetic tests fail the second staged row and verify every atlas pixel,
string/cache entry and placement remains unchanged. Success publishes all rows
together. Width/clamp keys, exact reuse, cache-full rejection, measurement and reset
execute. These use an explicitly named fake font provider and are not native raster
evidence. Shared admission guards also run checked and optimized unchecked.

Actual offscreen GPU execution passes both modes: **2 frames / 61,440 channel
comparisons**, zero envelope violations, maximum ideal error **1/255** per run.
Expected rows use independently prepared unwrapped glyph masks, with clipping,
translucent tint and moved negative-bearing ink on transparent clear. NVIDIA
GeForce RTX 5090, driver 621.14, Vulkan enum 6. The existing T103 half-UNORM8
source-alpha envelope and 2 RGB/1 alpha output-code allowances are unchanged.
This focused run is separate from the previous T111 63-frame suite; counts are
not combined. No window, surface, presentation or input injection occurred.

The full headless suite passes **18 tooling tests**, 50 intended compile-time
rejections, checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts,
288 wgpu initializer defaults and final checked builds. Focused native and
portable checks pass both modes. Full native IME/accessibility/performance, broad
language/bidi, DPI, other platforms and release qualification remain unexecuted.

**TEXT-05 remains unearned: 51% overall / 57% Windows (51/90)**, Kit excluded.
Audited API coverage remains unset. This milestone supplies the raster operation
needed for responsive wrapped content; it does not close the paragraph/truncation
capability or enable automatic wrapping in Element.


## validation-t114

### T114: responsive shaped static labels

Executed 2026-11-11 on Windows x64. Opt-in `Element.text_wrap` now connects the
T112 planner/T113 original-shape raster to measured Taffy layout. The selected
known-width/definite-available-width decision follows pinned GPUI TextLayout;
copied descriptor storage and transactional Frame integration are original.

Portable checked and optimized unchecked tests verify explicit enable/disable,
static-only admission, bitmap reset and captured Frame/erased descriptions after
caller mutation. Unsupported bitmap/editable/rich/row-alignment combinations
reject before publication.

Actual DirectWrite/Taffy checks execute both modes. ABAB using the original
ligature font measures **19×40** in a 19px viewport and **40×20** after a 40px
resize; its natural advance remains 36px. Percentage width and 2px padding yield
a **20×44** box with **16×40** logical wrapped text. Known zero width preserves two
complete clusters. Natural self alignment measures 36×20. Mixed feature spans
produce three rows. Flex shrink resolves 30px text width before the 40px row height.
Own text plus child flow measures a 23×44 panel with a 19px content width. A 25px
scroll viewport gets the expected 15px extent for a 40px label and inherited clip.

Measurements publish no raster entries; final bounds create one wrapped cache
entry. A separate measurement-only tree computes the same responsive height with
no raster pixels/cache publication. Final geometry reaches following-sibling
flow, ordinary Scene paint, hit bounds and scroll clipping. Resize keeps keyed
identity. A request needing more than 64 rows fails honestly and preserves the
previous committed identity, paint and input geometry. Native references balance
across resize, measurements, raster and failure.

The focused actual offscreen GPU suite passes both modes: **4 frames / 122,880
channel comparisons**, zero envelope violations, maximum ideal error **1/255** per
run. Two earlier direct-atlas cases remain; two new cases render a committed Frame
before/after resize and compare against independently prepared unwrapped original
glyph masks. NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. The existing
half-UNORM8 source-alpha envelope with 2 RGB/1 alpha output-code allowances is
unchanged. No window, surface, presentation, input injection or real clipboard
operation ran.

Full headless checks pass **19 tooling tests**, 50 intended compile-time rejections,
checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts, 288 wgpu default
fields and final checked builds. Focused typography and portable checks pass both
modes. There is no new dependency, SDK declaration, renderer packet or shader.

Hard-line paragraphs, rich wrapping/row alignment, truncation and wrapped editing
remain; native text geometry work is repeated across probes, so performance is
unqualified. Broad language/bidi, DPI, IME, accessibility, other platforms and
release qualification remain unexecuted. **TEXT-05 stays unearned: 51% overall /
57% Windows (51/90)**, Kit excluded. Audited exported API coverage remains unset.


## validation-t115

### T115: aligned rich wrapped text

Executed 2026-11-11 on Windows x64. Selected per-row alignment and partial-glyph
style behavior follow pinned GPUI text_system/line.rs. The C3 copied style/cache,
row/source selection and private effect-plus-cluster filtering are original.

Checked and optimized unchecked native checks execute two rows with four original
narrow/wide-font effects, four backgrounds, four strikes and two continuous wavy
underlines. Each isolated effect matches an independently prepared original
single-glyph coverage exactly once. Matching explicit wave style spans both fonts
and foregrounds within each row, without merging rows. Fractional alignment changes
geometry/cache identity. Sixteen effects execute across eight rows. Native paint
size alternation introduces ULP-scale metric deltas; geometry checks allow 0.0001px
for those deltas while the pure alignment anchors remain exact.

An original AB ligature exposed a native partial-hit-range mismatch: DirectWrite
assigned its advance to trailing B, while GPUI paints the style at leading A and
ignores partial-glyph-only style runs. Cluster-leading selection now retains two
red AB backgrounds across the wrapped rows, and the ordinary unwrapped painter
uses the same rule. Background-only changes preserve one glyph group and the two
complete ligatures. This fixes product behavior rather than splitting the glyphs
or accepting trailing-character styling.

Rich measurement returns no pixels/paint rectangles. Exact cache reuse and stale
source rejection execute. A 50-row background/underline/strike request exceeds the
128-rectangle budget and leaves atlas placement/cache unchanged. A later Frame
geometry fault preserves committed identity, paint and atlas state. Native
references balance. Responsive END-aligned rich labels reflow from two 20px rows
at 32px width to one at 64px; authored line_height(20) keeps exact layout boxes.
Natural metrics remain unrounded at the text boundary and existing measurement
ceil behavior is unchanged; full TextStyle default fidelity is not claimed.

Portable checks cover exact fractional and negative oversized alignment offsets,
malformed enum/metric guards and copied rich Frame values. An explicitly synthetic
provider fails the first row of a later glyph layer after earlier row masks finish;
every atlas pixel, string/cache count and placement remains unchanged. Success,
alignment/background cache keys, measurement, cache capacity and reset execute.
These provider checks are not native raster evidence.

The focused offscreen GPU suite passes both modes: **8 frames / 245,760 channel
comparisons**, zero envelope violations, maximum ideal error **1/255** per run.
New cases include START/CENTER/END rich Frames with independent original glyph
masks, authored background/strike geometry and a standalone analytic wave formula,
plus a negatively aligned oversized ligature row. The existing full offscreen
suite also passes both modes: **63 frames / 1,905,024 comparisons**, zero envelope
violations, maximum ideal error 6/255 within the unchanged T103 source-alpha
half-UNORM8 envelope and 2 RGB/1 alpha output-code allowances. Counts describe
separate suites. NVIDIA GeForce RTX 5090, driver 621.14, Vulkan enum 6. No window,
surface, presentation, input injection or real clipboard operation ran.

Full headless checks pass **20 tooling tests**, 50 intended compile-time rejections,
checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts, 288 wgpu default
fields and final checked builds. No new dependency, SDK structure, packet or shader
is added. Hard-line paragraphs, truncation, wrapped editing, complete facades and
broad IME/accessibility/language/bidi/DPI/performance/other-platform qualification
remain. **TEXT-05 stays unearned: 51% overall / 57% Windows (51/90)**, Kit excluded;
audited API coverage remains unset.


## validation-t116

### T116: hard-line paragraphs and bounded staging

Executed 2026-11-11 on Windows x64. Selected LF splitting/style-run consumption
follows pinned GPUI text_system.rs `shape_text`; existing attribution remains.
Copied source spans, flattened mask staging and static Frame integration are
original C3 code.

Portable checks cover exact leading/consecutive/trailing/empty line offsets,
strict UTF8/control scope, 64/65 physical-line capacity and scalar-safe font/style
clipping. Source lengths include LF bytes while native line ranges exclude them.
An explicitly synthetic provider fails on a later hard line after earlier line
pixels stage, preserving every destination pixel and all metadata. Success,
exact cache reuse, pixel-free measurement, wrap keys, cache capacity and reset
execute. These provider checks are not native raster evidence.

Actual DirectWrite checks run both checked and optimized unchecked. `AB\n\nABAB\n`
at 19px width has four physical/five visual rows and a 100px box with explicit
20px line height. Its flattened mask has **171,360 coverage units**, exactly three
independently prepared AB ligatures, with blank rows matching zero. Original UTF8
source starts and row positions are retained. Disabling soft wrapping gives four
rows and preserves a 36px line advance with a −17px END offset. Distinct font-file
spans crossing LF preserve 12px/18px glyphs in one mask. Sixty-four blank rows keep
1280px logical height without allocating an oversized bitmap. LF-only rich styles
consume source bytes but create no glyph layers; other colors/decorations map to
their physical lines.

At 25.5px line height, `A\nB\nA` preserves 0/25.5/51px row origins and a 76.5px
logical box. Every pixel of its flattened mask matches an independent direct
native glyph draw at those global fractional positions. Cache hits still reject
stale source owners. Native line/font/analysis references balance.

Static labels detect LF and resize from four 20px rows at 19px width to three at
40px, retaining keyed identity, following-sibling flow and blank-line hit bounds.
Erased descriptions retain original LF text/styles after caller mutation. A
failed over-capacity Frame preserves committed identity, paint and atlas cache.
Measurement-only paragraph trees compute height without publishing raster data.

The new nested rich Frame regression exposed normal-stack exhaustion from large
shaped snapshot copies. Wrapping now validates in place and uses explicitly freed
heap scratch for internal snapshots. A maximum-depth follow-up exposed large text
result locals in each recursive finisher; an intentional non-inlined text helper
keeps them outside traversal recursion. The full depth-16 rich paragraph now runs
under normal checked/unchecked stack limits. An ASAN diagnostic build was canceled
after the ordinary native trace identified the cause; no ASAN qualification is
claimed.

Actual offscreen GPU checks pass both modes: **11 frames / 337,920 channel
comparisons**, zero envelope violations and maximum ideal error **1/255** per run.
New cases cover a blank middle hard line, fractional physical-line phase against
direct native reference draws, and END-aligned rich paragraphs with independent
glyph masks/backgrounds/strike/analytic-wave references. NVIDIA GeForce RTX 5090,
driver 621.14, Vulkan enum 6. Existing half-UNORM8 source-alpha and 2 RGB/1 alpha
output-code allowances remain unchanged. No project window, surface, presentation,
input injection or real clipboard operation ran.

Full headless checks pass **21 tooling tests**, 50 intended compile-time rejections,
checked/unchecked runtime suites, 79 DirectWrite/951 wgpu facts, 288 wgpu default
fields and final checked builds. Focused typography and portable checks pass both
modes. No new dependency, SDK structure, renderer packet or shader is added.

Truncation, CR/tab/other paragraph controls, wrapped editing, full TextStyle defaults
and broad language/bidi/DPI/IME/accessibility/performance/other-platform/release
qualification remain. **TEXT-05 stays unearned: 51% overall / 57% Windows (51/90)**,
Kit excluded; audited exported API coverage remains unset.


## validation-t117

### T117 single-line truncation foundation

The selected Start/End/Middle, custom-affix and style-remapping contracts follow
the pinned GPUI LineWrapper and TextLayout shaped-fit guard. This increment adds
copied measurement/output APIs, not a new responsive label option or multiline
line clamp. TEXT-05 remains unearned: 51/100 overall, 51/90 Windows (57% rounded).
The grouped API audit remains incomplete and its coverage percentage unset.

Pure checks execute pinned strict-affix thresholds, floor-based overflow,
Unicode whitespace/ASCII punctuation trimming, 2:1 middle budgets, empty and
overwide affixes, exact scalar boundaries including multibyte/supplementary text,
forged enum/plan rejection, finite width validation and explicit output capacity.
Copied font/style checks cover exact run-boundary inheritance in all directions,
foreground/font/background/underline preservation, zero-span omission and output
canonicalization.

Actual DirectWrite checks use original generated rectangle/GSUB fonts. The AB
ligature fits exactly at 18px and is not truncated despite its isolated A+B
advances summing to 24px. For ABABAB, a 31px budget and A affix give End=AA and
Start=AB; a 48px middle budget gives ABAB. Mixed-font and rich input shape the
actual full runs, then use the first run's wrapper font for cut decisions. At an
exact boundary the affix receives the next wide font and its color/background;
the returned rich text renders through production glyph/decorations preparation.
Disabling `liga` reaches both shaping and cut decisions. All native font/layout
references return to baseline, and released source selectors reject even on a
nominally fitting request or pure span remap.

Successful native truncation preserves every prior atlas pixel, cache/string
count and placement. A separate synthetic provider can open AB but rejects an
isolated A: a later measurement failure preserves every pixel and metadata of
an already prepared wrapped result, which remains reusable. Its honest whole-line
fit shortcut succeeds without opening unsupported isolated characters. This
provider is explicitly synthetic, not native raster evidence.

Verification commands are `tools/check-typography.ps1` and
`tools/check-portable.ps1`, each checked and `-Unchecked`, plus
`tools/check.ps1 -Headless`. The latter includes 22 tooling checks, the existing
50 intended compile failures, checked/unchecked runtime checks, pinned ABI/default
facts and final checked builds. No project window, surface, clipboard/input
injection or interactive desktop review is used. No new GPU rendering behavior,
dependency or ABI fact is introduced; no new GPU qualification is claimed.

Multiline/line-clamp/Element integration, full TextStyle/Window controls and broad
Unicode/bidi, DPI, performance, IME, accessibility and other-platform qualification
remain open.


## validation-t118

### T118 wrapped/LF truncation output

T118 adds copied wrapped truncation decisions/output and font/style remapping.
It does not yet add responsive Element options or a visible painting clamp.
TEXT-05 remains unearned: 51% overall and 57% Windows, fixed denominator unchanged.
Audited API coverage remains unset.

Pure cases execute pinned ICU word boundaries, a two-line word-budget example,
exact fits without affixes, final-line `<=` affix decisions, emergency wraps,
source continuation indentation, consecutive empty lines, LF on the last line,
trailing whitespace-only lines and START/MIDDLE fallback budgets. Multibyte and
supplementary scalar offsets remain exact. LF advances must be zero, budgets
must be 1..64, and unsupported controls/invalid metrics reject. The original
single-line apply method still rejects LF. A removed LF style run can supply the
affix font/background while the surviving source prefix retains its styles.

Actual DirectWrite checks use the original GSUB/rectangle fonts. At 36px with a
two-line budget and A affix, `A\nABAB\nB` returns `A\nABA`, which prepares as a
two-row/40px paragraph. Mixed-font and rich variants preserve the exact source
cut and affix inheritance; the rich output prepares with its mapped glyph colors,
background and underline. `A\nB\n` remains unchanged without an affix. A one-line
wrapped AB ligature request reduces to A according to the isolated-character
wrapper, whereas the ordinary honest-fit path retains AB at 18px. This difference
is tested and documented rather than hidden.

Wrapped native measurement preserves every pixel, paragraph cache count, source
string count and placement of an existing paragraph. Native font/layout owners
balance after successful output and rich paragraph raster; stale source selectors
reject freshly. The existing explicitly synthetic truncation provider now also
rejects an isolated scalar in an LF wrapped request, preserving the earlier
wrapped mask/cache/placement. It is not native raster evidence.

Checks: `tools/check-typography.ps1` and `tools/check-portable.ps1`, both checked
and `-Unchecked`; `tools/check.ps1 -Headless` includes 23 tooling checks, the
existing 50 intended compile failures, checked/unchecked runtime, pinned ABI and
descriptor-default facts, and final checked builds. No new ABI or dependency is
introduced. No GPU device/surface, project window, live input or clipboard is
requested by these new checks, and no new GPU qualification is claimed.

Visible line clamps, responsive/erased Element capture and full inherited
TextStyle/Window integration remain. Broad language/bidi, DPI, performance, IME,
accessibility, other-platform and release qualification remain separate.


## validation-t119

### T119 responsive static overflow/clamp integration

T119 completes the stated bounded static wrapping/truncation/paragraph category
with copied descriptor controls, actual-width native decisions, pixel-free probes
and final styled paragraph paint. TEXT-05 now earns one fixed-baseline point: 52/100 overall, 52/90 Windows
(58% rounded). Full TextStyle/Window facades and broad qualification remain separate; this is not complete GPUI text/API coverage.

Pure tests validate copied 128-byte affix storage/directions, empty/default UTF8
affixes, malformed/control/capacity rejection, forged values, bitmap/editable
exclusion, Frame capture and label-factory reset. Physical-prefix checks retain
the original total while limiting stored lines; 65 LFs can clamp to two rows,
while the ordinary unlimited request keeps its explicit capacity fault.

Actual DirectWrite checks execute a global hard/soft clamp over AB ligatures.
At 19px, a two-row result retains exactly two independently prepared ligature
masks, and a one-row result retains both original glyphs as horizontal overflow
in the final row. Cache keys distinguish the limits. Sixty-six physical blank
source lines yield two visible/40px rows without glyph masks. Hidden physical
styles emit no glyph groups or decoration rectangles. The non-wrapped LF honest
fit guard preserves separately fitting 18px ligatures and uses the flat source
decision only when a physical line fails to fit.

Responsive labels resize 31px to 60px and back, restoring original source text
between truncated results. A non-soft-wrapped LF/limit case checks that final known
width and sibling height agree after the available-budget probe. START/MIDDLE/custom
affixes, explicit line counts,
LF word truncation, blank tails, padding, known zero width and empty output execute.
Empty output retains the original font line box without glyph pixels. Mixed-font
and rich results inherit source affix styles and paint with aligned colors,
backgrounds and decorations. Owned heterogeneous descriptions retain original
bytes/styles/affix after caller mutation. Following siblings use the measured
height. Measurement-only sample trees publish no raster entries.

A later oversized tile fails after earlier limited text has staged, preserving
the committed identity, paint/cache and every prior atlas pixel. An exact clamped
cache hit still rejects an expired source selector present only in hidden lines.
Depth-16 rich overflow/clamp executes under the normal process stack. Native
font/layout references return to baseline.

The expanded offscreen suite adds five cases: narrow/wide restoration against
independent whole-string masks, a hidden LF paragraph after a blank row, wrapped
LF truncation against independent per-line glyphs, and a rich negative-alignment
overflow whose wider affix inherits background/font/strike while the prefix
retains its underline. Expected paint uses standalone masks and authored geometry,
not the final paragraph cache as an oracle. The unchanged half-UNORM8 source-alpha
envelope and 2 RGB/1 alpha code allowances apply.

Expanding one large lexical GPU fixture initially exhausted the normal stack in
native rich canonicalization. A debugger confirmed `0xc00000fd`/`__chkstk` rather
than relying on the ordinary access-violation exit. The fixture now runs baseline
and new overflow cases in sequential noinline scopes/devices, preserving every
comparison without increasing stack limits. This diagnostic is not ASAN evidence.

Verification uses focused typography and portable checks, each checked and
optimized unchecked; `tools/check-wrapped-pixels.ps1` in both modes; and
`tools/check.ps1 -Headless`, including 24 tooling checks, 50 intended compile
failures, checked/unchecked runtime, 79 DirectWrite/951 wgpu ABI facts, 288 wgpu
defaults and final checked builds. GPU evidence: NVIDIA RTX 5090, driver 621.14,
Vulkan backend enum 6; 16 frames/491,520 channel comparisons, zero violations,
maximum ideal error 1/255. No project window, surface/presentation, live clipboard
or input injection is used.

Broad language/bidi, control characters beyond strict LF, grapheme-aware cuts,
wrapped editing, full inherited TextStyle/Window controls, DPI, IME, accessibility,
performance/release and other-platform qualification remain open.


## validation-t120

### T120 selected native COLR text

This increment adds explicit static COLR v0 text with palette/current-foreground
layers and ordinary outline fallback. It keeps the existing grayscale texture
and default grayscale label path. Copied responsive mono/font-run/rich labels
share LF, wrapping, alignment, line height, tracking, overflow and clamp controls.
See [API and deliberate source differences](color-glyphs.md).

The original generated color font contains authored A and AB ligature outlines,
three ordered components per color base glyph, two CPAL palettes with alpha,
and a current-foreground component. Its structure, component extents and checksum
are independently checked. Actual native glyph masks match direct authored
component glyph draws exactly. Cropped atlas planes also match independent
custom native Draw calls at aligned global origins and fractional line heights;
the oracle bypasses COLR enumeration and atlas cropping. DirectWrite's actual
snapped baseline, rather than an assumed metric baseline, supplies placement.

Native discovery checks both palettes, linear conversion, current foreground,
ordinary glyphs in mixed runs, undersized output atomicity and native cleanup.
The independent C++ probe now verifies 99 DirectWrite facts, including selected
color structures, offsets, formats and interface identities. Private generated
slots remain tied to pinned SDK header hashes.

A real DirectWrite failure exposed that outer Draw can return success after a
renderer callback fails. All native whole/row/bounds/color completion now checks
the first callback error independently. An actual two-effect draw deliberately
fails its second native glyph analysis after the first private mask exists;
whole/row raster and bounds reject the result. Bounds and color metadata/count
retain caller sentinels. Scoped objects return to baseline.

The deterministic fake provider separately fails a later layer after earlier
mask staging. Every old atlas byte, source count, placement and identity remains
unchanged. It checks exact cache hits, palette capacity, copied snapshots,
forged/foreign/moved/reset handles and ordered background/glyph/decoration alpha.
These fake-provider checks establish publication/lifetime behavior, not native
font or GPU qualification.

Actual native cache checks include fresh-source admission before hits, continued
use of admitted pixels after source release, epoch expiry, exact source geometry
and palette identity. Frames exercise resize, original ligatures, global limits,
overflow, separate-file color/ordinary font spans, copied rich erased elements,
measurement-only trees and later 64-layer capacity failure. Committed identity,
color handles, quads and every prior atlas pixel survive the failed Frame.
Depth-16 rich color paragraphs retain fractional height under the normal process
stack. Debugger-confirmed stack exhaustion during development was corrected by
splitting large request branches and sharing the pixel-free color row planner;
no increased stack limit or ASAN qualification is claimed.

The separate offscreen suite compares ordered native color output against direct
authored component glyphs, authored palette bytes and independent linear
compositing intervals. Cases cover two palettes, current foreground, ordinary
mixed glyphs, distinct color/ordinary font files, per-paint opacity, START/CENTER/
negative END placement, clip, wrapping, LF/blank rows, fractional and half-pixel
baseline phases, clamped overflow, exact source-truncated AA output, and rich
background/underline/strike paint. The reference does not read final color-cache
pixels as expected output. The half-UNORM8 source-alpha interval is propagated
through each ordered layer; output allowances remain 2 RGB / 1 alpha code.

Verification commands (checked and optimized unchecked unless stated):

- `tools/check-color-text.ps1`: actual native/color Frame checks and 99 SDK facts.
- `tools/check-typography.ps1`: complete focused native typography regression.
- `tools/check-portable.ps1`: shared core/UI and synthetic color failure checks.
- `tools/check-color-pixels.ps1`: 14 frames / 430,080 channel comparisons per mode.
- `tools/check-wrapped-pixels.ps1`: 16 frames / 491,520 comparisons per mode.
- `tools/check.ps1 -Headless`: 25 tooling tests, 50 intended compile failures,
  checked/unchecked runtime, 99 DirectWrite / 951 wgpu ABI facts, 288 wgpu defaults
  and final checked build.

GPU runs use NVIDIA RTX 5090, driver 621.14, Vulkan backend enum 6. Both suites
report zero tolerance violations and maximum ideal error 1/255. No project
window, surface presentation, live clipboard or input injection is used.

One final checked GPU launch raised native `C0000008` before adapter discovery.
Its cause was not reproduced: the identical final binary completed all 14 cases
under diagnostic tracing, then completed an ordinary launch with the same zero
violations. No source code or comparison allowance changed in response. This
record does not establish broad driver/startup qualification.

Full encoded-bitmap/gamma/rendering policy, bitmap/SVG emoji, COLRv1, editable
color text, inherited TextStyle/Window services, broad language/bidi/DPI/IME/
accessibility/performance/release and macOS/Linux qualification remain open.
TEXT-07 also requires expanded raster options and remains unearned. The fixed
estimate stays 52/100 overall and 52/90 Windows (58% rounded), excluding Kit;
the 55 grouped audit contracts are not an API denominator.


## validation-t121

### T121 explicit fallback ownership and native mappings

T121 adds bounded ordered named/bundled fallback policies with explicit owner
clone/take/release, checked weak Font selectors and scoped native layout pins.
The policy pins target FontFiles and captures copied names/source identities.
Primary-face metrics keep their existing missing-glyph diagnostics. The first
layout font supplies the policy, following the selected pinned Windows contract.
See [API and C3 differences](font-fallbacks.md).

Three original sparse TrueType fixtures provide a primary with A but no B and
two same-family B targets with 900/600-unit advances. Tooling independently checks
cmap mappings, advances, exact generated bytes and checksums. Actual native
coverage separately confirms the primary excludes B. At 20px, explicit fallback
produces 12px A plus 18px B: 30px total. Every combined atlas mask pixel matches
separately prepared original A/B glyphs. Reversing same-family target priority
selects the 12px B instead, giving 24px total and a distinct cache key. A missing
named target still reaches the appended system tail; actual native callbacks
contain nonzero mapped glyphs. Both created format and layout retain fallback.

An independent direct SDK C++ diagnostic isolated a native registration-context
problem: disk targets resolved, while in-memory targets registered on isolated
factories produced glyph zero despite valid coverage and a retained fallback.
Using a shared factory context restored 30px resolution in that direct test and
in C3. FontCollection now uses that compatible shared text/loader context.
Each resource still owns its own registration, collection and factory reference,
unregistering its own loader after file/layout/fallback pins end. No system font
is installed; native factory isolation is not claimed. The diagnostic is not
ASAN or broad Windows font qualification.

The fake provider checks copied caller bytes/order, short-output atomicity,
clone versus assignment, take, weak expiry, closed/moved/foreign/thread guards,
nested-policy/face-property rejection, backend construction failure and cleanup
when native construction succeeds but policy lease admission is full. All
synthetic resources close exactly once; these are not native parsing claims.

Native failure checks complete actual Unicode coverage/face/mapping work before
an injected system-tail failure. No fallback is published and tracked native
owners return to baseline. A separate file-lease boundary fails the third target
pin after two succeeded: both earlier pins roll back, native/lazy policy admission
does not occur, and exactly the original two spare file leases remain available.

Actual Frames exercise mono/rich wrapping, deep LF text under the normal stack,
editor geometry, and a policy retired after descriptor capture. That last failure
occurs after an earlier native mask stages; committed identity, quads and every
prior atlas byte remain unchanged. A policy present only in hidden clamped source
is checked again before an exact paragraph cache hit. Native layout pins keep
policy/target files alive after caller owners release; final layout closure retires
the policy. Admitted copied pixels remain usable without native font ownership.

Native COLR checks also use a color A supplied by fallback alongside an ordinary
primary B, retaining three palette/current-foreground A layers plus the B plane.
Moved rows preserve the original clusters and reach ordinary Scene paint.
These new fallback-specific checks are CPU/native; the GPU suites below cover
the existing mask/color pipeline and separate-file text regressions.

Verification commands, checked and optimized unchecked unless stated:

- `tools/check-font-fallbacks.ps1`: native policies/Frames/failures and 105 SDK facts.
- `tools/check-typography.ps1`: complete focused native typography regression.
- `tools/check-portable.ps1`: shared core/UI plus fake fallback ownership/failures.
- `tools/check-color-pixels.ps1`: 14 frames / 430,080 comparisons per mode.
- `tools/check-wrapped-pixels.ps1`: 16 frames / 491,520 comparisons per mode.
- `tools/check.ps1 -Headless`: 26 tooling tests, 50 intended compile failures,
  checked/unchecked runtime, 105 DirectWrite / 951 wgpu ABI facts, 288 wgpu defaults
  and final checked build.

After that complete run, the new `font_fallback_resource_copy.c3` fixture was
compiled separately with the same production sources and produced its intended
generic entity-read ownership diagnostic. It is now registered in the main
suite, bringing the compile-fail total to 51. Assignment itself remains a C3
lease alias; this check only rejects generic entity-read copying of an owner.

GPU regression runs use NVIDIA RTX 5090, driver 621.14, Vulkan backend enum 6.
Each reports zero tolerance violations and maximum ideal error 1/255. No project
window, presentation, clipboard mutation or input injection is used.

Full retained text/metrics/cache services, primary-resolution stacks, aliases,
missing-glyph reporting and broad language/bidi/DPI/IME/accessibility/performance/
other-platform qualification remain. The TEXT-08 category stays unearned:
52/100 overall and 52/90 Windows (58% rounded), excluding Kit. The audit grows
to 56 grouped partial contracts with no exported-symbol coverage percentage.


## validation-t122

### T122 retained primary-face metric/query cache

T122 adapts selected pinned TextSystem/FontMetrics/glyph helper contracts into an
address-stable main-thread C3 service. FontId/GlyphId are checked copied values;
the private face, primary-file owner and fallback-policy owner remain in the
service. Existing Atlas selectors and renderer paths remain available through
`get_font_for_id`. See [API and limits](text-system.md).

An original metric font encodes `m` and `0` with deliberately different contours
and advances: at 20px, m bounds/advance are 18/20px and zero bounds/advance are
8/10px. A dedicated original OS/2 v2 table declares cap/x heights of 700/500
units; this avoids native heuristics for fields absent from earlier OS/2 versions.
Tooling independently checks table values, cmap deltas, glyph counts, advances,
extents, exact bytes and whole-font checksums. No external font is redistributed.

Actual native tests verify one retained face per admitted selector, exact hits
without another native face, source design values, signed/fractional scaling and
matching copied glyph output from the earlier scoped native query path. Private
native face shims forward the first real scalar/design requests and count them;
repeated/scaled queries run each native operation once. Injected native scalar
and design failures admit no failed corresponding query result. Real glyph-count
bounds reject an out-of-range ID before native access. Missing native family
admission leaves service count and tracked native references unchanged.

Primary ideal A advance remains 12px while actual calt shaping is 18px; disabling
calt yields a distinct selector/FontId and 12px shaped width. A missing primary B
still reports .notdef diagnostics while actual fallback width is 18px. Service
file/policy pins keep all sources live after the caller releases every owner.
The copied metric-font selector paints an ordinary responsive `m0m` Frame as
three rows at 22px. Parent registry close observes the service's explicit pins.
Clear invalidates previous IDs, closes faces before pins and retires now-unowned
sources. No atlas bytes/run entries are published by metric/shaping queries.

The fake provider separately tests constructor metric failure cleanup, immutable
snapshots, exact cache hits, fractional/em/ch/baseline helpers, primary missing
diagnostics, invalid scalar/ID/size admission, isolated-width options and later
configuration failure. Each scalar/design/width cache replaces entries at 64
without invalidating an earlier GlyphId. Closed/moved/foreign/thread/epoch guards
and 64-font pre-native capacity checks execute in optimized builds. Primary/policy
pins and every staged/retained face/layout close explicitly. These synthetic
counts establish cache/lifetime behavior, not native parsing or performance.

Verification commands, checked and optimized unchecked unless stated:

- `tools/check-text-system.ps1`: actual retained/native/failure queries and
  106 independent DirectWrite facts, including the ushort glyph-count return.
- `tools/check-portable.ps1`: shared core/UI and synthetic service cache/lifetimes.
- `tools/check-typography.ps1`: complete focused actual native typography.
- `tools/check.ps1 -Headless`: 27 tooling tests, 51 intended compile failures,
  checked/unchecked runtime, 106 DirectWrite / 951 wgpu facts, 288 wgpu defaults
  and final checked build.

No shader or row-raster behavior changes. Prior T121 color/wrapped GPU evidence
remains recorded separately; this increment adds CPU/native service evidence.
No project window, presentation, clipboard mutation or input injection is used.

Full retained line-cache/wrapper services, primary-resolution stacks/aliases,
global providers, missing-glyph reporting and Window/TextStyle/broad language/
DPI/IME/accessibility/performance/other-platform qualification remain. The wider
TEXT-08 category stays unearned: 52/100 overall, 52/90 Windows (58% rounded),
Kit excluded. Grouped audit contracts remain a partial ledger with coverage unset.


## validation-t123

### T123 checked primary-font resolution

T123 adapts pinned GPUI's ten-font default order and direct/missing/fallback
cache distinctions. Full fallback selectors retain their own properties.
`font_id` stays strict; `resolve_font` returns the actual retained face identity.
See [API and C3 policy differences](text-system.md#primary-font-resolution).

Actual DirectWrite tests use original bundled metric/sparse fonts. Confirmed
family absence is distinguished from successful face construction. A private
injected failing HRESULT with zero exists output is explicitly not absence.
Resolved hits share the strict direct FontId and keep native owner counts stable;
the returned regular selector differs from the missing bold/italic request.
Metrics and a responsive `m0m` Frame use that actual selector. Empty-stack failure
does not invalidate an earlier face ID.

A configured stack explicitly pins its primary file and per-character fallback
policy before resolution. Caller source/policy owners can all be released; actual
B shaping still uses the fallback's 18px advance while primary B remains missing.
Clear expires face/cache epochs but retains stack pins. A cached resolved request
with an expired weak primary source rejects before the cache hit. Clearing faces
then replacing the stack releases the final policy/source resources; all tracked
native owners return to baseline.

The fake backend counts real cache admissions and attempts independently of
native font availability. Checks cover full-selector ordering, direct versus
resolved fallback candidate distinction, repeated negative/hit reuse, all-missing
faults, FIFO replacement at 64 entries, and 64-face capacity before native work.
Native infrastructure and metric-construction failures propagate without
negative-cache publication. Wrong-thread, copied-owner and closed guards execute.

Configuration tests cover a late stale selector, oversized lists and separate
primary-file/per-character-policy lease exhaustion after a first candidate was
staged. Failed replacement preserves prior configuration, releases staged pins
and leaves the final available lease reusable. Successful replacement preserves
issued FontIds while invalidating resolution mappings. These synthetic tests
establish ownership/cache behavior, not native parsing or performance.

Verification commands completed in both checked and optimized unchecked builds:

- `tools/check-text-system.ps1`: native retained/resolution ownership and 106
  independent Windows SDK facts.
- `tools/check-portable.ps1`: complete portable core/UI and synthetic resolution
  cache, failure and staged ownership checks.
- `tools/check-typography.ps1`: broader actual native typography regression.

Project-wide `tools/check.ps1 -Headless` completed in PowerShell 7.6.9: 27 tooling
tests, 51 intended compile failures, checked/unchecked runtime, 106 DirectWrite /
951 wgpu ABI facts, 288 wgpu defaults and final checked build.
The first attempt used legacy Windows PowerShell 5.1: checked runtime/tooling
passed, then Stop handling treated intended compiler stderr as a terminating
shell error before rejection assertions. No product change was made for that
host difference. The complete PowerShell 7 rerun exited successfully.

No shader, row-raster algorithm, runtime dependency or font fixture changes.
This increment performs CPU/native service checks; prior GPU evidence remains
recorded separately. No project window, presentation, input injection or clipboard
mutation is used. Family aliases, retained line/wrapper/provider services,
missing-glyph reporting, full TextStyle/Window and broad font/language/DPI/IME/
accessibility/performance/non-Windows qualification remain. TEXT-08 stays unearned:
52/100 overall and 52/90 Windows (58% rounded), Kit excluded. The 57 grouped audit
contracts remain partial; audited API coverage is unset.


## validation-t124

### T124 exact family aliases and Windows UI-font snapshot

The public borrowed-string helper matches pinned GPUI's exact current/legacy
virtual-family mapping. Windows expands those logical strings through a single
private conversion for file membership, primary face/metrics, whole/range layout
and per-character fallback mappings. Logical Font/cache identities remain copied
C3 values. Alias and concrete spellings may have separate cached IDs.
See [API and documented differences](text-system.md#family-aliases-and-windows-ui-font).

Actual read-only Windows UI discovery matches the concrete installed family's
metrics/advance. An injected private read-only query then supplies the original
project metric family. File membership accepts the logical selector, retained
em bounds/advance remain 18/20px at 20px, and actual shaping agrees. Whole-label
and mixed-font-range raster geometry and every coverage byte match an
independently selected concrete family. Range caret geometry and a responsive
three-row Frame agree. All membership/face/layout/metric/Frame uses share one
copied snapshot query.

An original sparse B source selected through the UI alias also supplies actual
native per-character fallback mapping and the expected AB width of 30px. Alias
selection, cached queries and every staged native owner return to baseline.
No external font is redistributed.

Failure probes cover read-only query failure, empty family, malformed UTF16 and
control characters, all producing a stable copied Segoe UI snapshot. A complete
32-unit native field is bounded without a trailing read. Valid Unicode converts
to copied UTF8. Six independent SDK facts add LOGFONT size/alignment/family
location/field size, query action and strict conversion flag: 112 text/Windows
facts now execute. Pure tests cover both current/legacy alias pairs, supplied
system name, empty supplied system and exact unchanged/case-sensitive names.

Verification completed successfully:

- `tools/check-text-system.ps1`, checked/unchecked: actual aliases, native
  ownership/resolution/metrics and 112 independent text/Windows SDK facts.
- `tools/check-portable.ps1`, checked/unchecked: complete portable core/UI,
  pure aliases and synthetic cache/lifetime regressions.
- `tools/check-typography.ps1`, checked/unchecked: actual broader typography,
  original fonts/features/fallbacks/wrap/paragraph/color/overflow regressions.
- `tools/check-runtime.ps1`, checked/unchecked: complete manifest runtime entry,
  112 text/Windows / 951 wgpu ABI facts and 288 wgpu defaults.
- All 27 tooling tests and `tools/bindings/dwrite.py --check`.

`tools/check-runtime.ps1` runs the complete manifest C3 test entry with private
native packet mocks and SDK facts, without rebuilding the example application.
Checked/unchecked outputs are separate. It does not run tooling or intended
compiler rejections; the complete `tools/check.ps1 -Headless` T123 run records
those unchanged ownership rejection checks separately. Native window/input and
GPU smoke remain separate. No shader or row-raster algorithm changes, and no new
GPU evidence is inferred for this increment.

The process snapshot does not track live font/preference changes. Strict malformed
family handling differs from pinned Rust's lossy conversion. Retained line/
wrapper/provider/generation/reporting services, Window/TextStyle and broad
language/DPI/IME/accessibility/performance/non-Windows qualification remain.
TEXT-08 stays unearned: 52/100 overall and 52/90 Windows (58% rounded), Kit excluded.
The 57 grouped contracts remain partial; audited API coverage is unset.


## validation-t125

### T125 explicitly retained original text layouts

TextLine owns an original private native layout through explicit C3 leases.
Copied source/fonts/options/cluster metadata support stable geometry and wrapper
queries. Font IDs can clear independently; outstanding line owners reject
service closure before mutation. See [API, limits and differences](retained-lines.md).

Actual native checks compare every original m/zero cluster boundary/position/
advance with independent scoped shaping. Caller source mutation changes no
retained bytes. Configured line metrics, caret, hit and selection agree with
independent native queries, while the retained native layout pointer and tracked
owner count remain stable. Original-cluster wrapping runs at normal depth 16.
Typed font-ID runs preserve different calt settings and expected 12/18px advances.
Empty layout and explicit empty-font runs have no fabricated cluster/run. A
supplementary scalar preserves UTF8 boundaries and rejects split-scalar caret
queries. Bad run coverage and hard lines reject before owner publication.

Filling 256 line leases then attempting a fresh native layout exercises actual
successful native staging followed by failed owner admission: every staged
reference closes, and the earlier line remains usable. Explicit primary/policy
pins survive release of every caller source owner and font-cache clear. Original
fallback B geometry remains 18px while AB is 30px. Registry close observes those
line owners. Final line release expires line/source/policy weak identities and
returns tracked native owners to baseline. Borrowed selector copies then expire.

The fake backend independently counts one layout across repeated queries and
checks exact copied source/metadata, alias versus clone/take, weak expiry, foreign/
thread/moved/closed guards, atomic service close and independent font-ID epochs.
Configure and later cluster failures publish no owner. All 64 resource slots and
256 leases are exercised; failed staging closes once and lease reuse recovers.
These synthetic counts establish ownership/query behavior, not native fidelity
or performance. A new compiler fixture rejects generic entity.read copying of
TextLine; ordinary C3 assignment still aliases a lease.

Checked/unchecked focused native and portable suites and 27 tooling tests passed.
The new intended compiler rejection was checked independently and registered as
the 52nd fixture in check.ps1. The complete checked and unchecked runtime entries passed with
112 text/Windows / 951 wgpu ABI facts and 288 defaults. No full 52-fixture
compiler-rejection rerun is claimed: the prior T123 complete 51-fixture pass and
the new isolated rejection remain separately recorded.

No shader/raster algorithm or runtime dependency changes. No new GPU evidence is
claimed, and no project window, presentation, input injection or clipboard
mutation occurs. Frame cache/reuse indices and retained-line painting, full raw
shaped glyph/font facade, provider/generation/reporting/Window services and broad
language/DPI/IME/accessibility/performance/non-Windows qualification remain.
TEXT-08 stays unearned: 52/100 overall, 52/90 Windows (58% rounded), Kit excluded.
The 57 grouped contracts remain partial; audited API coverage is unset.


## validation-t126

### T126 explicit unwrapped frame line cache

The LineCache owner adapts selected pinned current/previous map and usage rules,
with independent TextLine clones, bounded storage and typed cache/font/frame
indices. See [API, ownership and source differences](line-cache.md).

Actual native checks identify the exact original retained resource across
current and previous hits, without another native reference set. Original calt
feature selectors retain separate 18/12px results; C3 line options produce a
separate 53px/30px line. Range reuse promotes unused feature lines and appends
already promoted usage; truncation affects usage rather than map ownership.
An external original line remains usable after cache closure.

After all caller font owners release and the parent font epoch clears, lazy
cache refresh retires cache-only line weak identities while an external original
line still supplies native geometry. Old indices and FontIds reject. A selector
pinned by an old independent line can admit a fresh font epoch and new cached
native layout. Final cache/line/service releases return every tracked native
owner to baseline.

The fake backend independently counts two native-layout admissions across exact,
canonical-run, previous and repeated range hits. It exercises usage truncation,
unused retirement, independent cache closure and parent close rejection. Foreign/
stale/font-epoch/thread/moved/closed guards execute. Both 32-entry frame maps and
all 128 usage positions reach inclusive bounds. Usage/entry capacity errors leave
maps/logs unchanged. A full usage log still permits a current hit.

Native configure failure publishes no entry. Exhausting line leases rejects a
previous promotion clone without moving its cache owner. With exactly one lease
left, new layout admission succeeds and return-clone allocation fails: staged
layout disposal preserves both maps and usage. No partial entry is published.
These synthetic counts establish cache/ownership behavior, not native fidelity
or measured performance.

Focused native/portable suites and complete manifest runtime entries passed in
checked and optimized unchecked builds, including 112 text/Windows / 951 wgpu ABI
facts and 288 defaults. All 27 tooling checks passed. The new LineCache generic
entity-read rejection was verified independently and registered as fixture 53.
No full 53-fixture rerun is claimed: prior complete 51-fixture T123 and isolated
TextLine T125 rejection evidence remain separately recorded.

No new native ABI, shader, raster algorithm or dependency changes. No new GPU
execution is claimed; no project window, presentation, clipboard mutation or input
injection occurs. Wrapped cache, force-width glyph adjustment, retained-line
paint, full glyph/provider/generation/reporting/Window services and broad language/
DPI/IME/accessibility/performance/non-Windows qualification remain. TEXT-08 stays
unearned: 52/100 overall, 52/90 Windows (58% rounded), Kit excluded. The 57 grouped
contracts remain partial; audited API coverage is unset.


## validation-t127

### T127 independent wrapped original lines

WrappedLine explicitly owns an original TextLine and copied original-cluster row
plan. Checked width/clamp metadata follows source min-width and row-count size.
See [API, limits and differences](wrapped-lines.md).

Actual original m/zero shaping produces one no-wrap/wide row, three 22px/zero-width
rows and a two-row clamp whose final row retains remaining 30px overflow. Copied
intrinsic width can be narrower than actual ink. Fractional 20.5px row sizing
produces 61.5px. Every wrapper resolves to the exact original retained native
resource with unchanged tracked native owners: no shaping reopens. Original GSUB
AB ligatures stay complete at 10px width. Empty input remains one empty row.

65 native clusters at width 1 fail the 64-row bound without publishing a wrapper
or changing native owners. An explicit 64-row clamp succeeds, preserving the
original. Caller source owners and font IDs release while the wrapper still
supplies original geometry; parent registry close observes the child pins.
Final release expires the wrapper weak identity and returns every tracked native
owner to baseline.

The fake backend separately verifies copied options/plan/source and original
metadata, source clipped-width versus overflowing row width, explicit alias/
clone/take/weak semantics, thread/foreign/moved/closed guards and atomic service
close. All 64 wrapper objects and 256 wrapper leases are exercised. Filling the
separate child-line lease pool also rejects wrapper construction and unwrapped
clone queries while independent wrapper cloning remains available. Every failure
releases staged ownership; all widths/plans use one original backend layout,
which closes once. These synthetic checks are not native fidelity/performance.

Focused native/portable suites and complete manifest runtime entries passed in
checked and optimized unchecked builds, including 112 text/Windows / 951 wgpu ABI
facts and 288 defaults. All 27 tooling tests passed. The new WrappedLine generic
entity-read rejection passed independently and is registered as fixture 54.
Prior complete 51-fixture and isolated 52/53 rejection evidence remain separately
recorded; no full 54-fixture rerun is inferred.

No ABI/shader/raster/dependency change or new GPU evidence. No project window,
presentation, clipboard mutation or input injection is used. Wrapped frame cache,
full row/paint/glyph/provider/generation/reporting/Window services and broad
language/DPI/IME/accessibility/performance/non-Windows qualification remain.
TEXT-08 stays unearned: 52/100 overall, 52/90 Windows (58% rounded), Kit excluded.
The 57 grouped contracts remain partial; audited API coverage is unset.


## validation-t128

### T128 wrapped frame reuse and atomic original/wrapper publication

Wrapped cache entries use exact original request keys plus canonical enabled
width and clamp values. Dual frame indices cover unwrapped/wrapped usage. Pending
original owners stage before either map commits. See [API and C3 differences](line-cache.md).

Native checks request original m/zero text with absent width, unclamped width 22
and one/two-line clamps. Plans remain distinct (one/two/three rows), with one shared
native original. Current and previous wrapped hits retain the exact wrapper
resource; previous promotion leaves the base map alone. Bad wrapped ranges reject
before a valid unwrapped move. Valid dual reuse promotes both maps and records
already promoted usage; truncation affects both logs while retaining maps.

A 65-cluster native line is cached previous. Width-1 plan failure leaves that
base previous and both current maps/logs empty, with unchanged tracked native
owners. A 64-row clamp then commits both layers over the same original. Font-epoch
refresh retires cache-only wrappers while an external old wrapper keeps original
source geometry alive. Final release returns every tracked native owner to baseline.

The fake backend separately checks canonical run hits and distinct clamp keys,
current/previous usage rules, complete dual-range preflight and independent old
wrapped lifetime. Both wrapped maps hold 32 entries while one original native
layout remains. Both usage logs reach 128; current hits still succeed.
Exhausted wrapper leases reject previous-hit cloning and staged previous-base
promotion without mutation. New-base shaping followed by wrapper-owner failure
closes the staged original. With one wrapper lease left, wrapper admission succeeds
but caller-clone allocation fails: both cache layers and usage remain unchanged.
These synthetic counts establish transactional ownership, not native fidelity or
measured performance.

Focused native/portable suites and complete manifest runtime entries passed in
checked and optimized unchecked builds, with 112 text/Windows / 951 wgpu ABI facts
and 288 defaults. All 27 tooling tests passed. No new disposable public owner type
is introduced; prior compiler-rejection evidence remains separately recorded.

No new ABI/shader/raster algorithm/dependency or GPU execution. No project window,
presentation, clipboard mutation or input injection occurs. Force-width glyph
adjustment, full row geometry/paint/glyph/provider/generation/reporting/Window
services and broad language/DPI/IME/accessibility/performance/non-Windows
qualification remain. TEXT-08 stays unearned: 52/100 overall, 52/90 Windows (58%
rounded), Kit excluded. The 57 grouped contracts remain partial; API coverage unset.


## validation-t129

### T129 immutable font collections and typed source ownership

FontSet combines files through a private native font set, with explicit file pins
and weak collection selectors. A read-only installed collection uses the same
copied enum/select interface. SourcePin integrates file/set ownership throughout
existing text paths. See [API, limits and C3 policies](font-sets.md).

Actual native checks combine five original files into four families. Regular and
bold files share one family; requested 400/700 weights select actual 12/18px glyph
advances. Aggregate bold masks and raster geometry match independent selection
of the original bold file byte for byte. Mixed retained ranges give 30px AB and
12px first caret; a MetricFont aggregate selector paints the normal responsive
m0m Frame. Equivalent independently owned sets retain distinct cache IDs.

The new original bold fixture independently encodes OS/2 weight 700/selection
32, head bold style, Bold family subnames and 900-unit advances. Table/name/whole
checksum/reproduction tooling checks it. All previous fixtures reproduce unchanged.
No external font is redistributed.

Native installed-family discovery is read-only and its SystemUIFont alias produces
actual metrics. Aggregate OnlyA/OnlyB coverage maps keep primary missing-glyph
diagnostics separate from the actual 30px fallback line. Every caller file/set/
policy owner can release and font IDs can clear while a retained aggregate line
keeps the final B geometry/source files live. Final line release expires collection,
policy and constituent weak identities; tracked native owners return to baseline.

A private failure probe successfully appends the first actual native set, then
injects a second collection-query failure. Partial factory/builder/set references
and staged file pins must return to baseline. The fake backend separately covers
empty/system/copied enumeration, file versus set identity, equivalent independent
sets, alias/clone/take/weak, constituent/metric/fallback pins, thread/foreign/moved/
closed guards, late source-pin failure and native-success/object/lease exhaustion.
Every admitted or rejected synthetic collection closes once.

Verification completed in checked and optimized unchecked builds:

- Focused native and portable suites, including actual native partial-append
  failure and complete existing ownership/typeface regressions.
- Complete manifest runtime entries: 113 text/Windows / 951 wgpu ABI facts,
  288 wgpu defaults and normal-stack deep typography checks.
- Color offscreen GPU: 14 frames / 430,080 channel comparisons per mode.
- Wrapped offscreen GPU: 16 frames / 491,520 channel comparisons per mode.
  Both suites have zero mismatches and maximum ideal error 1/255 on the RTX 5090,
  driver 621.14, backend enum 6; no window or presentation.
- All 28 tooling tests, original fixture reproduction and SDK slot checks.

The FontSet entity-read rejection passed independently and is registered as
fixture 55. Prior compiler-rejection runs remain separately recorded; no full
55-fixture rerun is inferred.

No shader change or project window/presentation/input injection/clipboard mutation.
Global mutable font providers/add-fonts generation, force-width/full row/glyph/
paint/reporting/Window and broad language/DPI/IME/accessibility/performance/other
platform qualification remain. TEXT-08 stays unearned: 52/100 overall, 52/90 Windows
(58% rounded), Kit excluded. The 57 grouped contracts remain partial; API coverage
is unset.


## validation-t130

### T130 configured font provider evidence

V165 adds an explicitly owned, immutable per-TextSystem FontSet provider.
Unsourced names resolve provider-first with the installed-family tail. Explicit
file/set selectors bypass it. A checked membership operation distinguishes actual
absence from failed native HRESULTs. Same-set replacement preserves the epoch;
different-set replacement stages a clone before discarding font/resolution caches.

The native probe uses original regular/bold, sparse A/B, wide and metric fonts.
It checks provider-backed 12/18 pixel style selection, alternative explicit source
priority, copied resolved selectors and installed-family lookup after confirmed
absence. A private collection shim injects a failed FindFamilyName HRESULT with
exists zero. Resolution must propagate TEXT_FAILED without admitting a face or
resolution entry; explicit file lookup still succeeds while the shim is active.

An actual line cache holds original 24-pixel AB and a two-row wrapper. Replacing
the provider produces a new 36-pixel AB while old independent owners remain usable.
Lazy epoch refresh drops old cache pins. A provider-aware sparse fallback policy
keeps its original 30-pixel AB layout and immutable source snapshot. The last old
line release expires old collection/file weak identities. A copied replacement
selector passes an ordinary Frame layout/paint/commit path. Clear retains the
provider; explicit unset releases it. Native object tracking returns to baseline.

Synthetic ownership checks cover unset/getter semantics, checked present/absent
queries, source priority, independent getter ownership, same-set no-op, membership
failure without negative caching, replacement clone-capacity and epoch-exhaustion
rollback, immutable fallback snapshots, clear and final registry cleanup.

Verification completed: focused checked DirectWrite suite, complete manifest
runtime entry and portable suite in checked and optimized unchecked builds, and
all 28 tooling tests passed.
The runtime checks include 113 text/Windows and 951 wgpu ABI facts plus 288
descriptor defaults. Optimized runtime lifetime guards remain enabled.

No shader change, project window, presentation, input injection or clipboard
mutation. Existing offscreen GPU evidence remains T129; this provider change adds
native CPU/Frame evidence and does not claim another GPU run. Registered compiler
rejections remain 55; no new owner type or rejection fixture is introduced.

Mutable add-fonts, full name reporting, physical glyph/row/paint services and wider
Window integration remain. Broad platform/language/DPI/IME/accessibility/performance
qualification is deferred. TEXT-08 stays unearned: 52/100 overall and 52/90 Windows
(58% rounded), Kit excluded, 57 partial grouped contracts and API coverage unset.


## validation-t131

### T131 transactional font additions

V166 adds TextSystem.add_fonts with borrowed FontBytes slices, and add_font_files
with existing explicit file owners. A complete batch stages copied byte resources,
flattened original/addition file pins and native aggregation before provider
publication. Successful publication uses the existing checked font-epoch change.
The new provider owns no recursive chain of previous collections.

The native test overwrites its original caller byte storage immediately after
addition, then resolves the authored regular face at 12 pixels. A later batch
contains a valid bold font followed by malformed bytes; failure must preserve the
provider epoch/FontId and native reference baseline. A second probe appends the
actual original collection successfully, then injects a failed native query on
the added file; partial builder/set/file references must close without publication.

Appending bold bytes preserves regular 12-pixel and adds bold 18-pixel advances.
Old 24-pixel AB and its two-row wrapper remain usable. Lazy cache refresh produces
the new 36-pixel bold AB. After obsolete independent line/wrapper owners release,
the old collection expires while its original file remains alive through flattened
replacement pins. Adding the metric family feeds an ordinary Frame layout/paint/
commit. Final unset retires that original file. An installed-family snapshot plus
64 repeated file additions exercises all 65 private native sources and preserves
installed/custom families. The cumulative 65th file rejects without mutation.
All tracked native references return to baseline.

Synthetic checks add empty-input no-op, valid-then-invalid byte staging, stale
later files, native extension failure, collection-object exhaustion, one-free-lease
late publication failure, epoch exhaustion, exact flattened file count, original
weak retirement, installed snapshot and every staged/admitted backend close.

Focused checked native, checked/optimized portable, complete checked/optimized
manifest runtime and 28 tooling tests passed. Runtime verification includes 113
text/Windows and 951 wgpu ABI facts plus 288 descriptor defaults.

Existing offscreen color-text regressions passed in both modes: 14 frames and
430,080 channel comparisons per mode, zero mismatches, maximum ideal error 1/255.
Wrapped-text regressions passed in both modes: 16 frames and 491,520 comparisons
per mode, zero mismatches, maximum ideal error 1/255.
Adapter: RTX 5090, driver 621.14, backend enum 6. These are focused
existing rendering cases, not broad driver qualification or a new font-addition
GPU oracle.

No shader, project window, presentation, input injection or clipboard mutation.
No new owning public type or compiler-rejection fixture; the registered rejection
count remains 55, with prior runs separately recorded. Broad platform/language/
DPI/IME/accessibility/performance qualification remains deferred. Full name,
physical glyph/row/paint/Window services remain; TEXT-08 stays unearned at
52/100 overall and 52/90 Windows (58% rounded), Kit excluded, 57 partial grouped
contracts and API coverage unset.


## validation-t132

### T132 copied available-family snapshot evidence

V167 adds explicit FontNames/WeakFontNames snapshot resources. A private installed
snapshot and current provider feed a sorted, duplicate-free copied union. Sorting
scratch is temporary; persistent storage contains packed actual UTF8 bytes and
index spans. No native collection, file, provider or service owner is retained.

The native test independently enumerates installed FontSet families, extends an
installed provider with original regular/bold, sparse A/B and metric fonts, and
requires every installed family plus exactly four new families in the copied
union. It checks strict ordering, regular/bold and repeated-installed deduplication.
A private provider shim reports a family but fails its GetFontFamily HRESULT after
installed enumeration succeeds. Staged native references/buffers must close while
epoch/resolution entries and the original FontId remain valid. After provider
unset, native references return to baseline while the copied catalog still lists
the original families. A new snapshot reflects removal; the old one remains
readable after service close and owns only its explicit registry resource.

Synthetic tests use exact independent expected ordering for case-sensitive ASCII,
duplicates and UTF8 names. They check compact byte counts, bounded failure-atomic
copies, malformed/control names, source/union bounds, an exact 4096-name output
and 511/512-byte family-name boundaries.
They also cover empty results, native/enumeration failure, object/lease admission
cleanup, immutable old/new snapshots, alias/clone/take/weak and thread/foreign/
moved/closed parent guards. Every temporary native system snapshot closes once.

Fixture 56 independently rejects entity reads that copy FontNames, and is
registered in the complete compiler-rejection suite. All 28 tooling tests, focused
checked native, final checked/optimized portable and complete checked/optimized
runtime checks passed. Runtime includes 113 text/Windows and 951 wgpu ABI facts
plus 288 descriptor defaults. Prior compiler-rejection runs remain separately
recorded; no full 56-fixture sweep is inferred.
No new GPU run is required for copied family
enumeration; focused offscreen rendering evidence remains T131. No project window,
presentation, input injection or clipboard mutation.

Full physical glyph/row/paint/reporting/Window services and broad platform/language/
DPI/IME/accessibility/performance qualification remain. TEXT-08 stays unearned:
52/100 overall and 52/90 Windows (58% rounded), Kit excluded. The 57 grouped
contracts remain partial and audited API coverage stays unset.


## validation-t133

### T133 original retained-layout atlas painting

V168 connects explicit TextLine full/cropped painting and WrappedLine original-plan
painting to the existing monochrome atlas. Original native layouts are borrowed;
owned fallback layouts remain scoped to ordinary atlas calls. Retained wrappers
borrow their stored source snapshot and plan. Cache keys and atomic raster admission
use the existing bounded atlas contracts.

The native probe replaces only the original layout's Draw entry with a forwarding
shim. Full/crop and wrapped bounds/raster must reach that exact original native
object. Independently reopened layouts in a second atlas supply geometry and every
coverage byte for comparison. Cases include metric m/zero text with tracking and
line height, original ligatures, negative bearing, mixed regular/bold runs and all
three row alignments and a half-pixel vertical phase. Cache hits invoke no Draw.
An injected first Draw failure
and a later wrapped-row failure after successful bounds/first-row staging must
leave pixels, copied strings, caches and shelf cursors untouched. Native references
return to baseline. Original source release plus font clear preserves retained
painting; the last original-line owner expires the source. Disabled wrapping, empty original height
and normal depth-16 painting also execute.

The fake backend disables open/configure/cluster queries after line creation.
Retained full/crop/wrapped painting must still succeed without another layout open
or close. It covers exact hits, clear, late raster/row failure, wrapped cache
capacity, invalid crop and stale/thread guards. Fake masks are ownership/flow
evidence only.

Two new offscreen GPU frames paint retained ligature and negative-bearing wrappers
after font-cache clear, comparing against independently rasterized original glyph
masks through the existing clipped Scene path.

Verification completed:

- Focused checked native, final checked/optimized portable, and complete checked/
  optimized manifest runtime passed, including 113 text/Windows and 951 wgpu ABI
  facts, 288 descriptor defaults and normal-depth ownership/typography checks.
- Expanded wrapped GPU: 18 frames / 552,960 channel comparisons per mode.
- Color GPU regression: 14 frames / 430,080 comparisons per mode.
  All four offscreen runs have zero mismatches and maximum ideal error 1/255 on
  RTX 5090, driver 621.14, backend enum 6. No window or presentation.
- All 28 tooling tests and diff whitespace checks passed.

No new owner type, compiler-rejection fixture, shader, project window, presentation,
input injection or clipboard mutation. Registered compiler-rejection count remains
56; previous runs remain separately recorded. Retained style/color, full physical
glyph/row/reporting/Window services and broad platform/language/DPI/IME/accessibility/
performance qualification remain. TEXT-08 stays unearned at 52/100 overall and
52/90 Windows (58% rounded), Kit excluded; 57 partial grouped contracts, audited API
coverage unset.


## validation-t134

### T134 original wrapped geometry evidence

V169 adds WrappedLine.caret with explicit logical affinity, hit_text and
selection_regions. Queries use the original native UTF8 geometry and stored visual
row plan. Row origins and signed alignment offsets agree with retained painting;
selection intersects native rectangles before translation. Public outputs are
copied bounded geometry. No new native ABI or owner type is introduced.

The native probe forwards original HitTestTextPosition/Point/Range calls through a
private vtable shim. Authored m/zero advances provide exact caret, alignment and
selection row oracles. Outside and very large finite hits clamp before integer/
native conversion. Injected position/point/range HRESULT failures must propagate
without changing owners. Font clear preserves those original queries. Clamped
overflow rows, signed alignment, partial ligatures, mixed regular/bold ranges,
supplementary UTF8 boundaries, empty/no-wrap/zero-width and focused RTL visual-row
projection execute. Original native owner/source counts must return to baseline.

Synthetic tests check exact ASCII row/affinity/hit/selection geometry, alignments,
outside/empty/no-wrap/zero/clamp behavior, invalid offsets/enums/nonfinite input,
native-query faults and cross-row 64-region overflow. Open/configure/cluster calls
are disabled/count-checked after original creation. Font clear and original caller
release preserve wrapper geometry; depth16, stale and thread guards execute.

Review found a fractional-row index bug before publication. An independent C3
float32 probe reproduces a point immediately before the painted 3x20.1px boundary
dividing/casting to row 3, which can exceed a three-row plan. B377 records the fix:
compare exact painted row origins. Native/synthetic adjacent-float and final-row
regressions cover the corrected lookup; V169 now states that invariant explicitly.

Focused checked native/portable suites and all 28 tooling tests passed. Final
complete checked/optimized runtime and checked/optimized portable checks passed,
including native/synthetic fractional-row correction regressions. Runtime includes
113 text/Windows and 951 wgpu ABI facts plus 288 descriptor defaults. Optimized
lifetime checks remain enabled.
No shader/GPU raster change or new compiler-rejection fixture; prior T133 offscreen
evidence and registered 56 rejection fixtures remain separately recorded. No
project window, presentation, input injection or clipboard mutation.

Full physical glyph/force-width/styled-color/missing-glyph reporting/Window/editor
services and broad platform/language/DPI/IME/accessibility/performance qualification
remain. TEXT-08 stays unearned at 52/100 overall and 52/90 Windows (58% rounded), Kit
excluded; 57 partial grouped contracts, audited API coverage unset.


## validation-t135

### T135 retained shaped glyphs and physical fonts

V170 exposes chunked copied runs/glyphs and weak line-scoped physical-font views
from the original retained layout. Lazy native Draw capture stages bounded actual
Face3 references, actual em sizes/visual positions/UTF8 cluster provenance and
physical metrics/family/color-font metadata before publication. Failed Draw,
ignored callback errors, malformed data and capacity overflow discard staged data;
the original line remains usable and retryable. Raw native ABI remains private.

Focused native evidence covers authored m/zero glyph IDs/advances/design metrics,
mixed regular/bold ranges, ligatures, actual sparse fallback faces, supplementary
UTF8, source lifetime after clear, chunk guards and weak/foreign/stale font views.
An independent callback observes original native glyph data. A focused RTL oracle
replays copied public glyph IDs/origins on retained actual faces and compares all
32,768 coverage bytes with the original native run. Temporary oracle face pointers
receive explicit AddRef/release; final native references return to baseline.

The synthetic backend checks lazy failure/retry/full cleanup, no reopen, exact
256-run boundaries, Unicode chunk indices, design scaling, invalid copied data,
per-selected-face glyph bounds/one metadata lookup, atomic chunk/family copies,
source release before first capture, clone/alias/take/weak/clear/thread/foreign and
stale lifetime checks. Focused checked/unchecked tests passed. The focused native
suite passed with 114 SDK facts. The final 531-input frozen wave
`displays-integrated-20261111a` passed complete Windows runtime and portable core
checks in both checked and optimized modes. The preceding glyph/context/focus
wave also passed checked/optimized offscreen color and wrapped-text comparisons:
14 frames/430,080 channels and 18 frames/552,960 channels per mode respectively,
zero mismatches and maximum ideal error 1/255.

This does not implement per-glyph color-image classification, positioned/forced
raster, missing-glyph reporting or complete Window text integration. Broad text/
language/DPI/IME/accessibility/performance/other-platform qualification remains.
The registered rejection count remains 56 for this feature; the new AppContext
rejection is separately recorded. Fixed planning score remains 52/100 overall and
52/90 Windows (58% rounded), Kit excluded; API coverage remains unset.


## validation-t136

### T136 pinned method inventory evidence

The source index pins all 96 Rust files under `crates/gpui/src` at commit
`f0d896f2c18a543335eb155f729d36b624695591`, with Git blob and SHA256 identities.
The deterministic lexical ledger contains 5,177 items, 4,166 ordinary-route
candidates, nine reviewed partial mappings, 1,579 skipped records and 2,156
unresolved records. These overlapping extraction categories are not a completion
denominator. Semantic/transitive API coverage remains unset.

Eight inventory fixtures passed comment/string/lifetime/generic parsing,
trait/owner visibility, grouped exports, inherited conditions, deterministic
output, pinned hashes and mapping validation. Eighteen source-cache fixtures
passed without network, including containment, symlink/junction, exact pinned
URLs, redirect refusal, both hashes, bounded transport/cache bytes, missing-only
fetching, explicit repair and atomic cleanup. The real offline cache check
verified 96 entries with zero fetches/repairs. Generation followed by no-write
`--check` passed. See [source provisioning](api-source-cache.md).

The combined tooling discovery ran 64 tests successfully after the six-lane
integration. No downloaded source is executed by the cache tool. Fresh clones
must explicitly provision the ignored cache before the inventory check.

Root wildcard/external/macro/type resolution and conditional compilation still
need semantic review. The seed map deliberately assigns no complete items.
The 57 older grouped contracts and fixed 52% overall / 58% Windows estimate are
unchanged; Kit is excluded.


## validation-t137

### T137 common scoped application context evidence

V172 adds a reusable generic facade over existing checked App/entity/global/
construction/window origins. One-shot self construction owns only its private
reservation; publication consumes it and every unconsumed exit cancels it. B383
records the normal-early-return cleanup correction and regression.

Focused tests cover origin expression evaluated once, stale saved scopes,
thread/anchor/app identity, foreign targets before mutation, explicit owned
adoption/insertion/construction, callback failure, capacity cleanup, early return,
read/update conflicts, notifications and retained render dependency capture.
The checked focused runtime and final frozen Windows/portable runtime checks in
both checked and optimized modes passed (`displays-integrated-20261111a`, 531
inputs). The isolated compiler-rejection fixture 57 rejects disposable
state through the copy facade; it is registered in the complete suite. No full
57-fixture sweep is inferred.

Three deterministic generator tests and no-write --check passed. Generated code
is limited to simple forwarding; lifecycle logic remains handwritten. No new
native window/presentation/input/clipboard work. CORE-08 remains partial; fixed
planning score stays 52% overall / 58% Windows, Kit excluded.


## validation-t138

### T138 committed focus scope evidence

V173 adds action-independent focus eligibility, checked element-bound views and
nested subtree traps. The implementation reuses the ordinary ordered Hit list;
B386 records the overlap bug found when an independent lookup could focus a node
behind the actual topmost target. Both overlap directions now have regressions.

Focused checked/unchecked O1 runs passed new focus tests and existing input tests.
Cases include actionless pointer/keyboard/focus ring, namespaced containment,
nested forward/reverse wrapping, empty traps, restoration, outside focus rejection
with separate outside actions, LIFO/stale/foreign tokens, component namespace
replacement, saved-target disabling, commit removal/disable/clipping repair,
failed-frame rollback, real two-stroke chord cancellation and stale/layout/phase/
moved/closed/thread guards. The final 531-input frozen wave
`displays-integrated-20261111a` passed combined Windows runtime and portable core
checks in checked and optimized modes. No native window, surface, presentation, input injection or clipboard
mutation was used.

ElementFocusHandle is a non-owning checked view. It does not imply completed
owned/unbound GPUI FocusHandle behavior. Those handles, tab properties/listeners and
accessibility remain; INPUT-08 stays partial. Fixed score remains 52% overall /
58% Windows, Kit excluded.


## validation-t139

### T139 read-only display snapshot evidence

V174 adds copied display snapshots and private Windows enumeration, monitor info,
resource scale and current-awareness queries. It never sets DPI awareness or
creates windows. The native adapter latches callback errors even when an injected
enumerator ignores a stop request; partial snapshots never publish.

Focused native checked/unchecked runs passed 39 independent SDK facts, fake native
callback/HRESULT/UTF16/scale/enum/capacity failures and actual read-only enumeration
compared against independent native queries. The observed desktop had two monitors
and awareness tag zero, unchanged before/after capture. This is focused evidence,
not broad topology/hotplug/Window-DPI qualification. A selected synthetic-provider
checked run also passed. Final integrated Windows runtime and portable core
checks passed in both checked and optimized modes against the 531-input frozen
wave `displays-integrated-20261111a`.

Value tests cover negative coordinates, bounds/work areas, exact/overflow monitor
capacity, empty/missing/duplicate primary, names/scales, stale/foreign snapshot IDs,
atomic chunks/name copies and value copies surviving later captures. The new
shcore link is explicit. No native window/presentation/input/clipboard mutation.
WINDOW-03 remains partial and the fixed planning score stays 52% overall /
58% Windows, Kit excluded.


## validation-t140

### T140 frozen verification wave evidence

Seven fixture tests passed safe fresh-name admission, path/link containment,
existing-wave refusal, source membership/hash drift, frozen inputs independent
of later live additions, output isolation and scoped compiler-directory cleanup
on both success and failure. A 600-source fixture reproduced the Windows command
limit: absolute paths exceed 32,767 characters while relative arguments stay
under 30,000. B388 records the actual integration launch failure and correction.
All seven changed PowerShell files parsed successfully.

The final `displays-integrated-20261111a` wave froze 531 project inputs. Complete
Windows runtime and portable core suites passed in checked and optimized modes
against that wave, including native packet tests, 114 DirectWrite facts, 39
display facts, 951 wgpu ABI facts and 288 descriptor defaults. Optimized runtime
ownership guards remain enabled. The earlier 526-input
`glyph-context-focus-20261111a` wave passed checked/optimized offscreen color and
wrapped-text comparisons: respectively 14 frames/430,080 channels and 18
frames/552,960 channels per mode, zero mismatches and maximum ideal error 1/255.
The earlier wave's runtime/portable launch attempts failed before compiler
startup; their success is not inferred from the later wave.

Combined tooling discovery passed 64 tests. Project source/config/native/header/
embed bytes are frozen; compiler, SDK, native kernel dependency builds and OS are
external. The feature is not a hermetic build or OS sandbox. Native window/input,
IME, accessibility, broad GPU/platform and performance qualification remain
deferred. Fixed progress stays 52% overall / 58% Windows, Kit excluded.


## validation-t141

### T141 retained glyph image diagnostics evidence

V176 exposes copied per-glyph format flags, glyph-zero missing status and an
independent color-translation observation. Focused native and synthetic checks
passed at `-O1` with checks enabled and disabled. The final 545-input frozen wave
`owned-focus-images-20261111a` also passed complete Windows runtime and portable
core suites in both modes. Combined tooling discovery passed 64 tests; generated
DirectWrite declarations and the method inventory pass no-write checks.

The SDK probe now verifies 127 facts. Independent compiled SDK virtual dispatch
proved that MSVC places the two same-interface Face4 overloads in a different
order from their declarations: per-glyph slot49 and font-wide slot50. B395
records the failed initial query, corrected generator and both independent slot
facts. A sentinel detects success that never writes the format result. The
selected-interface audit found no other affected same-class overload group.

The actual fixture's per-glyph SDK query returned no advertised image formats at
the selected sizes while color A translated successfully; same-face B returned
NOCOLOR. Tests compare flags with an independent SDK oracle and deliberately do
not infer color from flags or IsColorFont. Injected native and synthetic queries
cover all nine bits, exact size forwarding, bitmap size sensitivity, malformed
results and unknown bits, unavailable interfaces, HRESULT/enum cleanup and retry.
Original ligature/space/zero/fallback, clear/clone/source release, stale/foreign/
thread checks and unchanged original Draw/capture lifetimes also execute.

No rasterization or semantic emoji classification is claimed. Missing-grapheme
reporting, wider physical raster, force-width, Window text services and broad
font/platform qualification remain. Fixed progress stays 52% overall / 58%
Windows, Kit excluded; API coverage remains unset.


## validation-t142

### T142 common-context window access evidence

V177 adds UI-side `@update_window` and typed `@read_window` to the common checked
context facade. Existing erased/typed window scopes perform the actual work;
the core facade gains no UI imports or public owning type.

Final focused checked and optimized `-O1` runs passed from identical immutable
`build/t142-inputs/manifest.json`: 238 compiler inputs, 250 hashed files, compiler
and four CPU-kernel link identities. Five origin kinds execute both operations.
The counter matrix verifies ten origin evaluations, ten target evaluations and
ten bodies. It does not claim delayed evaluation of target expressions.

Stale/foreign/moved/thread/root-type/replaced/removed guards, same-window busy
rejection, cross-window nesting, saved scope expiry, fault/normal-return/capacity
cleanup, exact temporary owner counts and retained dependency invalidation pass.
B391/B392/B393/B396 record isolated harness/import/expression-helper corrections.
The final 545-input `owned-focus-images-20261111a` wave passed complete Windows
runtime and portable core checks in checked and optimized modes. All 64 tooling
tests passed.

Entity-to-current-window lookup, background/common borrow breadth and complete
Window services remain separate work. No native window/input/GPU execution is
implied. CORE-08 remains partial; fixed progress stays 52% overall / 58% Windows,
Kit excluded and API coverage unset.


## validation-t143

### T143 explicit focus ownership and tracking evidence

V178 adds lazy App-owned focus leases, weak IDs, transactional element/description
pins, logical unbound/remount focus and stable signed tab-stop traversal. Existing
ElementFocusHandle remains a non-owning keyed view. No implicit copy retention or
compiler-enforced move is claimed.

Final source-stable focused runs passed at `-O1` in native and portable modes,
each checked and optimized, executing new ownership/tracking plus existing focus
scope/input suites. The final 545-input `owned-focus-images-20261111a` wave passed
both complete runtime suites in both modes. Combined tooling passed 64 tests.
Isolated compiler rejection 58 rejects copying a FocusHandle through entity
read; it is registered. This does not imply a complete 58-fixture sweep.

Cases cover aliases/clones/take/weak expiry, object/lease exhaustion without dirty/
resource/generation changes, App closure and thread/move guards; creation before
Tree, unbound focus, remount under another key, independent same-App Trees and
final binding pins; duplicate/foreign/admission capacity and aborted-frame
rollback; erased caller release and failed attach; negative/tied tab indices,
default non-stop targets, both pointer overlap directions and containment;
disabled/clipped logical focus, initial/remount editable selection/caret in the
first frame; nested/empty trap repair, exact saved owned identity after keyed
replacement, unbound restoration and real chord cancellation on retirement.

B394 fixes unpublished constructor cleanup invalidating App. B397 fixes an empty
trap retaining logical focus when ElementId zero appeared unchanged. B401 retains
current focus when no tab stop exists, matching the pinned source. B402 prevents
restoring a replacement owner through the old keyed element identity. Each has a
targeted regression; the existing V178 contract covers or explicitly clarifies it.

Tab-group path ordering, typed focus listeners, common visual-context forwarding,
native OS focus and accessibility remain. Broad IME/platform/performance work is
deferred. INPUT-08 stays partial; fixed progress remains 52% overall / 58% Windows,
Kit excluded; audited API coverage remains unset.


## validation-t145

### T145 independent physical-glyph raster evidence

V179 adds exact-capacity query/fill of caller-owned A8 masks and ordered copied
linear-color/foreground layers. The implementation reuses original physical
Face3 references and new Factory3 grayscale analysis without another layout Draw,
reopening or reshaping. Public and native staging use scoped heap scratch; no
owning/native pointers escape in output.

Focused synthetic checks passed checked and optimized `-O1`. An independently
written native oracle also passed checked and optimized runs. It uses its own
SDK structs, GUID, literal method slots, recommendation/analysis calls and color
transfer, comparing every returned layer bound/color/mask byte. The fixture
matrix covers original COLR A/AB, both palettes and current foreground, same-face
mono B, space/.notdef/fallback/negative bearing, four horizontal phases and
fractional scale. Fourteen injected native failures and a 65-layer stream preserve
caller output and native reference balance. Exact/short output capacities, late
alpha failure, malformed metadata, 64-layer/2048×1024/8MiB limits, clear/clone/
source/thread/stale lifetimes and copied output after line closure execute.

Independent SDK C++ compilation with warnings as errors and 139 C/C3 facts pass,
including the inherited-overload dispatches for Face3 recommendation and Factory3
analysis. Generated declarations pass no-write verification. B403/B405 record
mechanical typing/fixture fixes. B408 records clearing packet receiver storage
through `*self` so transferred/closed buffers clear exactly once.

The 553-input frozen `glyph-raster-routing-20261111a` wave passed complete Windows
and portable suites in both checked and optimized modes.
All 64 tooling tests and the complete 58-fixture frozen compiler-rejection section
passed. No native window, input injection or clipboard mutation was used.

This uses the established C3 linear-color/A8 model. Source BGRA/system gamma,
ClearType RGB, dilation, bitmap/SVG/COLR paint-tree raster, typed atlas upload,
force-width, Window text services and broad platform/font/GPU qualification remain.
Fixed progress remains 52% overall / 58% Windows, Kit excluded; API coverage unset.


## validation-t146

### T146 explicit current-window route evidence

V180 adds direct App-private entity/window associations, scoped active routes,
successful-publication seeding and post-commit render updates. The core stores
private checked identities without UI types; the UI bridge resolves an existing
window update scope. Lookup never searches retained dependency lists and closing
the newest target does not select an older one.

Final focused `-O1` checked and optimized runs passed from identical immutable
`build/t146-inputs/manifest.json`: 245 compiler inputs, 257 hashes, original HEAD
and compiler/four CPU-kernel link identities. Both execute V180 and prior V172/
V177. New tests cover render ordering and abort preservation, direct lookup even
when dependency records differ, pre-render creation and reservations, synchronous
publication surviving a later failed render, new/adopt/insert/constructor capacity
with source preservation, active stack/nesting/fault/normal-return restoration,
entity retirement during render and prepared-batch cleanup, current root
replacement, busy registry/desktop/target, closed/moved/thread/foreign identities,
slot reuse and teardown.

Runtime exposed a bug that semantic checks missed: successful publication cleared
a reservation before its defer read `reservation.store.app`. B407 captures the fix
to retain the authoritative App pointer before transfer; successful insertion and
cleanup regressions exercise it. B404/B406 record mechanical syntax/harness fixes.
Read-only review is supplementary evidence, not proof of absence of defects.

The 553-input frozen `glyph-raster-routing-20261111a` wave passed complete Windows
and portable suites in both checked and optimized modes.
All 64 tooling tests and the complete 58-fixture frozen compiler-rejection section
passed. C3 seeds synchronously on successful READY creation/insertion, an explicit
adaptation from the source's queued new-entity effect. No native windows, input,
clipboard or broad platform qualification is implied.

Background/common mutable-borrow and VisualContext breadth remain. CORE-08 stays
partial; fixed progress remains 52% overall / 58% Windows, Kit excluded and audited
API coverage unset.


## validation-t148

### T148 scoped visual-context evidence

V181 adds registration-resolved non-owning VisualOrigin and five scoped visual
operations. Target-entity update uses the target's current window. Construction,
root replacement and focus use the origin's associated window. A live Window
Context grants scoped reuse; copied origins enter fresh scopes and reject busy
windows. A closed/freed/reused associated registry cannot redirect lookup.

Final focused checked/optimized O1 runs passed from identical
`build/t148-inputs/manifest.json` (252 compiler inputs, 264 file hashes, committed
553-input baseline plus four new files). Root's 572-input frozen
`visual-glyph-borrow-20261111a` wave passed complete Windows and portable suites
in both modes. All 64 tooling tests and all 61 compiler-rejection fixtures passed.

Cases cover A-associated/B-target and closed-A/live-B routing, missing/busy/stale/
foreign/thread guards, scoped reuse versus copied-origin authority, nested route
restoration, new-model construction, fault/normal-return/capacity cleanup and
caller-candidate preservation. Root replacement stages reserved entity/View/
erasure owners before transfer, revalidates old-root authority after builder
effects and preserves independent installed/returned owners. Focus upgrades a
projected weak owner while the model read pin is live, then focuses the associated
Tree without accidentally releasing a model-owned alias. Registration free/reuse,
focus trap/capacity and final-model-pin cases execute.

B409/B410 record mechanical declaration/import and shared-lease fixture fixes;
the only first runtime failure was the fixture's per-object lease assumption.
No core/Tree edits or native windows/input/GPU execution were needed by this lane.
Common durable-origin creation fallback and queued creation effects remain
separate. Fixed progress remains 52% overall / 58% Windows; API coverage unset.


## validation-t149

### T149 immutable glyph snapshots and checked sprites

V182 adds explicitly leased immutable raster snapshots, atomic Atlas upload and
separate checked Scene painting. Atlas pixels and metadata retain no source owner;
sprites survive line/font/snapshot-registry closure until reset. Copied sprite
handles validate atlas identity/epoch/index even for empty or clipped output.

Focused native and portable O1 runs passed checked and optimized. Independent
offscreen runs also passed both modes: 108 frames and 3,317,760 channel
comparisons per mode, zero mismatches, maximum ideal error 1/255, RTX5090/D3D12.
The oracle declares its own native SDK structures/slots, performs its own grayscale
analyses/color translation/linear decoding, and never samples production atlas
pixels for expectations. Nine samples × four phases × three scales include
outline/COLR palettes/foreground, mono, ligatures, .notdef/space, fallback and
negative bearings, opacity/clips and relocated/recolored output after sources
close. Root repeated both GPU modes on the frozen 572-input integration wave with
the same exact results; complete checked/optimized Windows/portable suites passed.

Ownership tests cover copy/clone/take/weak/dispose, registry/thread/move/closure,
source/options copying, late native capture and owner admission cleanup, immutable
identity, chunk copies and unchanged caller inputs. Atlas/Scene tests cover cache
hits, late-layer shelf and quad admission failure, pixel/cache/cursor rollback,
reset preflight, foreign/stale/moved handles, phase/scale checks, canonical empty
output and clipped ordered linear-color/late foreground paint. Default stack
settings remain. All 64 tooling tests and the full 61 compiler rejections passed.
B414 records the missing explicit dispose marker caught in review; snapshot
entity-read copy now rejects through the registered resource guard.

Placement is explicit Scene/device coordinates. Positive quantization follows
the pinned four-by-one policy; negative X uses a documented C3 floor split instead
of claiming the source's truncation/cast behavior. Upload and painting are separate
transactions. This is no force-width, Window DPI, source BGRA/gamma or broad GPU/
font/platform qualification claim. Fixed progress stays 52% / 58%; Kit excluded.


## validation-t150

### T150 notifying mutable-borrow evidence

V183 adds a distinct checked non-owning MutableBorrow view. Silent value/resource
edits finish with one revision increment and one notification operation even when
unchanged, faulting or returning early. Fresh pending/effect authority is reserved
before mutable access; all nested producers account for that hold. Body effects
precede fresh exit notification. App.flush remains explicit.

Four focused O1 modes passed: native and portable, each checked/optimized. The
`build/t150-checks/manifest.json` records eight owned files, compiler/link hashes
and four binaries. Root's 572-input frozen integration wave passed both complete
runtime suites in both modes. All 64 tooling tests and the full 61 compiler
rejections passed, including both new disposable mutable-read/set rejections.

Tests cover unchanged/multiple-set exact revision, body defers, fault/nonlocal
return, queued-target deduplication/full queue, actual nested notifications/events
and exit order, capacity holds against global/deferred/task work, revision/scope/
pin pressure, resource clone/adopt/take and source alias preservation, dispose
reentry guard, final caller-owner release, one borrow invalidation, observer
reborrow after exclusivity/pin release, next-wave notification and five origin
kinds including retained windows. White-box near-effect-limit tests are labeled
and restore valid counters before cleanup. Ordinary Context behavior remains.

B412/B413 record harness scope and mechanical fixture corrections. The narrowed
harness also moved to frozen relative inputs after unfinished probe imports and
Windows argument length; production behavior did not fail its runtime checks.
No entity.c3 refactor, UI mutation, native window/input or clipboard work occurred.
The public view has no notify/close/Context/raw pointer escape API. Assignment
copies an expiring view; it does not retain. Final entity retirement can separately
invalidate state. No implicit destructor/move/memory-safety claim is implied.

Full common constructors/background/effects and broader qualification remain;
fixed progress stays 52% overall / 58% Windows, Kit excluded; API coverage unset.


## validation-t151

### T151 construction and background adapters

Focused checked and unchecked O1 runs passed for existing-reservation construction
and actual background callback/future execution. Cases include ownership transfer,
fault and early-return preservation, provenance, capacity, worker execution,
priority, wake, cancellation and disposal. Both disposable-input copy routes
reject at compile time in both modes. The immutable worker input manifest is
`build/t151-inputs/manifest.json` (252 compiler inputs, 269 project file hashes).

The background adapter validates its origin once before transfer and uses the
existing background engine. It does not capture the origin. The insertion builder
does not cancel a caller reservation. Explicit candidate edits survive failure.
B416/B417/B419 record fixture corrections; no broader qualification is inferred.

Combined T151-T154 integration passed as recorded below.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.


## validation-t152

### T152 forced-width glyph lines

Focused native and portable O1 runs passed checked and unchecked. They cover
source-rule positions, raw/projected geometry, cache identity, independent retained
lifetimes, the 64-key cache bound, glyph identity exhaustion and atomic late
rollback for line cache, atlas and caller output. Existing glyph snapshot checks
also passed with ordinary stack settings.

Independent offscreen GPU comparisons passed both modes: 109 frames and
3,348,480 compared channels per mode, zero mismatches. The oracle captures its own
native layout and masks and independently applies position and quantization rules.
It does not consume production effective positions or atlas samples. Source lines,
caches and font owners close before painting retained instances.

The oracle models correlated floor/ceil UNORM8 incoming color/alpha bounds and
per-draw attachment conversion, with no fixed final tolerance padding. Maximum
distance from the unquantized ideal was 2/255; maximum propagated interval span
was nine codes. B420 records why an earlier, narrower precision model failed.
This is fixed-format Windows GPU evidence, not broad GPU or performance qualification.

Final focused source membership excludes only the then-unfinished T154 constructor
files. The combined integration snapshot includes those files; its checks passed as recorded below. B418/B422 record mechanical name/fixture corrections. The final planning score after integration is recorded below.

The first combined native run failed its existing depth-16 rich overflow check.
A hidden debugger run identified stack exhaustion (`0xc00000fd`) while paragraph
font selection copied complete FontRuns/TextRuns tables. B423 changes that private
selector to borrow span slices, including paragraph, truncation and color callers.
The regression retains the original depth and default stack. The initial wave
`construct-force-created-20261111a` is failed native evidence; the replacement
snapshot is `construct-force-created-20261111b`. Passing checks from the first
snapshot do not turn its native failure into a pass.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.


## validation-t153

### T153 queued creation observers

Expanded focused portable checked O1 tests passed for creation observations and
the migrated common/VisualContext consumers. Public unprivileged use and the
existing disposable-copy rejection passed. Final combined native/portable checked
and unchecked integration passed as recorded below.

Cases cover strong retention without listeners, registration before flush,
per-packet activation, cancellation and self-cancellation, callback-fault
continuation, effect/queue/lease/generation pressure, child-before-parent ordering,
body defers, creation in A followed by rendering in B, pending and in-flight route
retirement, registry storage retirement, VisualContext constructors and explicit
discard. Raw Store creation and reserved insertion emit no creation effect.

Creation admission shares effect capacity with held mutable-borrow notifications.
Successful high-level publication owns an independent queued lease. Explicit
flush/discard and teardown order are part of the public C3 adaptation. Broad
platform, native input, IME, accessibility and performance qualification remain
deferred. The final planning score after integration is recorded below.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.


## validation-t154

### T154 associated-window constructor fallback

The frozen checked O1 focused suite passed both the associated-window adapter
tests and the complete creation-observation suite. Immutable inputs are recorded
by `build/t154-inputs/manifest.json` (264 compiler inputs, 282 project file hashes).
Unchecked and combined integration verification passed as recorded below.

Each constructor attempts fresh associated-window entry. Only entry unavailability
(stale, closed or busy) enables App-only fallback. App/thread/source validation,
callback faults and publication faults propagate. The callback runs at most once.
Fallback preserves an existing ambient route. New queues a creation event;
reserved insertion does not. Failure preserves caller-owned candidates and
external reservations; private new reservations cancel during cleanup.

B421 records a mechanical C3 catch-expression correction. No project window or
input injection was used. The final planning score is recorded below; broad qualification remains deferred.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.


## validation-t155

### T155 fractional shaping

Draft native checked tests passed with an authored 15.5px font. Known m/zero
advances produce a 38.75px line width, 15.5px first caret and 46.5px three-row
height. Original DirectWrite Draw runs report 15.5px em. Mixed calt-on/off runs
produce 23.25px width and 13.95px first caret using the original GSUB fixture.

The retained tests cover neighboring-float cache separation, exact repeat reuse,
isolated scalar widths, wrapped metadata/selection, invalid-size admission and
actual full/cropped/wrapped raster output after caller font release and font-cache
clear. Public Atlas tests cover ordinary/styled/paragraph/wrapped/COLR output and
truncation. A synthetic backend separately covers failed native configuration,
previous-frame promotion and balanced owner cleanup. The complete portable draft
suite passed, including existing ownership regressions.

The expanded checked offscreen comparison passed 133 frames / 4,085,760 channels
with zero mismatches. It adds 15.5px monochrome and COLR cases at four horizontal
phases and three scales. The existing independent SDK position/mask/color oracle
and fixed-format precision interval remain unchanged: maximum ideal distance
2/255, maximum propagated interval span nine codes, no fixed final padding.

B424/B425 record fixture import/counter corrections. B426 replaces a metrics-only
fixture with the actual GSUB font for the feature test; the authored expected
fractional advances remain unchanged. B427 corrects temporary harness relocation.
No product runtime defect was found in these draft tests.

Final integration passed from the 597-input `fractional-text-20261111a` snapshot:
complete native and portable O1 suites, each checked and unchecked, plus both
133-frame GPU runs with zero mismatches. Manifest SHA256:
`4d8a91e7b78bc2f67d4c978d6d2d9ff68fe569df3a6ab97d049eac1095f8cbe5`.
The API ledger generation/check and eight inventory tests passed. The full
tooling and compiler-rejection suites were not rerun. Broad platform, IME,
accessibility and performance qualification remain deferred. Fixed progress
stays 53% overall / 59% Windows; Kit is excluded.


## validation-t156-t159

### T156–T159 text-service integration

The immutable `text-services-20261111a` wave captures 627 project inputs after
all three workers published stable source and the primary agent integrated shared
parent lifecycle, source membership and runners. Complete native and portable
O1 suites pass with compiler safety enabled and disabled. All eight live compiled
input sets remain byte-identical to the snapshot. Manifest SHA256:
`4d46e6cb7d71516ab7262fda7b4c9319de4900e09a5aaaaf52f488ac3d4b3ad7`.

T156 covers retained single-line styled owners, resolved font/shaping-boundary
keys, paint coalescing, frame-cache admission and transactional original-layout
painting. The independent GPU fixture covers 16 frames / 491,520 channels with
authored advances and direct SDK glyph masks, including fractional sizes,
backgrounds, solid/wavy underlines and clipping after source/service owners close.
Both O1 modes passed with zero mismatches, maximum ideal distance 1/255 and
maximum propagated interval span five codes. The precision envelope was not
widened. The oracle models enabled baseline snapping at identity scale.

T157 has separate frozen focused evidence in
`window-paragraph-focused-20261111b`: native and portable each pass O0 checked,
O1 checked and O1 unchecked. All eight worker-owned live source hashes match the
snapshot. These tests cover LF style consumption/empty lines, fractional and
custom heights, fonts/fallback, optional global soft-boundary clamps, different
background shaping semantics, original caret/selection, ownership and staged
raw/wrapped cache rollback. Retained styled wrapped paint packets remain uncached;
the single-line GPU oracle does not independently qualify that paint route.

T158 focused native/portable O1 checked/unchecked runs passed before integration.
Exact pinned wrapper tables cover fragment/grapheme/inline-element/indentation and
scalar truncation/run splices. Independent Windows SDK Draw/HitTest oracles cover
ordinary scalars and NUL/tab/CR/LF/VT/FF/NEL/U2028/U2029. Pool tests cover exact
fractional keys, bounded eviction, alias expiry, failed-width retry, font clear,
refused close and native object balance.

T159 focused native/portable O1 checked/unchecked runs passed before integration.
The source-backed Windows prewarm hook is empty; tested work is sequential
resolution, deduplication, checked face borrowing, failure effects, lifetime and
native object balance. No measured font-warming benefit is claimed.

B428–B438 record compiler/harness issues and actual defects. In particular, the
retained full/crop/wrapped cache keys now include shaping boundaries; joined and
style-split ligatures cannot exchange raster geometry. The wrapper idle transfer
clears the actual slot and excludes the terminal grapheme boundary. The optimized
styled painter borrows its immutable snapshot rather than triggering pathological
compiler lowering of a large conditional aggregate copy.

Both existing forced-line GPU modes also pass 133 frames / 4,085,760 channels
with zero mismatches, maximum ideal distance 2/255 and maximum propagated interval
span nine codes. The existing independent SDK/blend precision oracle is unchanged.
All 64 intentional compiler-rejection fixtures pass, including the new styled
line ownership-copy rejection. All six generated binding/fixture checks pass.

The full 65-test tooling run exposed one test-registration substring collision.
B439/B440 record its complete-module-token correction. All58 tests outside the
unchanged verification-wave module then pass in a final run; its seven tests
already passed in the original run. All65 tooling checks therefore have passing
evidence, with no repeated expensive wave-fixture run. API inventory generation/no-write verification and all
eight inventory tests pass after accepting the source-backed operation review.
The ledger now has 47 scoped records: 45 adapted and two partial reporting gaps.
These selected labels are not a global API denominator.

Broad platform, performance, IME and accessibility qualification remains deferred.
No native project window, input injection or clipboard mutation is part of these
checks. Fixed planning estimates remain 53% overall / 59% Windows, Kit excluded;
audited API coverage remains unset.


## validation-t160-t162

### T160–T162 verification

Final combined verification passes from the642-input immutable
`text-queries-reporting-20261111a` wave: complete native and portable O1 suites,
each with compiler safety enabled and disabled. All65 intentional compiler
rejections pass, including exclusive receiver-copy rejection. All58 relevant
tooling tests pass; the seven unchanged verification-wave fixtures were not rerun.
Manifest SHA256:
`8cac1e456a30c0d3e6763d1b4c50ffe541007e49da4628c058c041c5e4e8593c`.
API inventory generation/no-write verification and all eight inventory tests pass.
The selected map has51 scoped adapted records; other lexical items remain
unreviewed, with global coverage unset. All642 live compiled input hashes match
the immutable wave.

T160 focused native and portable O0 checked plus O1 checked/unchecked runs pass.
Source-order query tests cover RTL/mixed and duplicate origins, midpoint ties,
empty/single-byte/multibyte text, ligature interiors, arbitrary byte offsets,
forced positions, weak physical-font lifetimes and failed original capture/retry.
Native instrumentation confirms queries do not call native caret/hit operations
and reuse a successful original Draw capture.

T161 focused native/portable O1 checked/unchecked runs pass. Tests cover value-copy
admission, queue/history limits, first-seen/FIFO class-sensitive deduplication,
stale physical queue capacity, bounded polls, explicit exclusive receiver/alias
lifecycle, provider/reset failure atomicity and independent fake service sinks.
Native CPU checks preserve the source Windows no-op hook and native object balance;
private injected reports are distinguished from ordinary shaping.

T162 focused native O0 checked tests pass. Public shaped/styled/text-field sizes
and both Element/committed editor fields now retain floats. The authored15.5px
font yields a38.75px `m0m` line, rounded39-by16 intrinsic label bounds, a matching
fractional editor caret/hit, independent erased-description copies and actual
native glyph paint. Invalid float admission preserves prior identities, geometry
and atlas bytes. Kit theme fields/catalog are unchanged.

B441/B442 record mechanical worker harness/parser issues. B443/B444 correct the
new UI fixture's flex alignment and text length; they do not change the authored
font advances or production layout behavior.

No shader or GPU pipeline change is included. No new independent pixel oracle,
native project window, input injection or clipboard mutation is claimed by this
batch. Broad platform, performance, IME and accessibility qualification remains
deferred. TEXT-08 now earns its existing point: the metrics, fallback and cache
facade is implemented and executed within the bounded Windows C3 profile.
Independent source review confirms current/previous raw and wrapped maps, exact
keys, promotion/usage/truncation/retirement, frame hooks, provider generations,
source lifetimes and scalar caches. Cache frame hooks remain caller-driven;
current UI Frame/Window uses Scene.Atlas without automatic WindowTextSystem hook
integration. That integration, App delivery and full paint/cursor services remain
TEXT-09 work; wider raster and qualification remain TEXT-07/TEXT-10 work.
The criterion and denominator are unchanged. Fixed planning estimates are now
54% overall /60% Windows, Kit excluded;
global API coverage remains unset.


## validation-t163

### T163 retained styled glyph rendering

The650-input immutable `styled-glyph-line-20261111a` wave passes complete native
and portable O1 suites with compiler safety enabled and disabled. Both independent
GPU runs pass12 representative frames /368,640 channels with zero mismatches,
maximum ideal distance1/255 and propagated interval span7; the established
precision oracle is unchanged. Manifest SHA256:
`c64ba7942ec2f5d467cdce27bb6cdd6d3e09ab8613ff5ddd54c90d26aab3c315`.

Copied styled operations combine original/forced glyphs, per-glyph foreground,
backgrounds, underline/strike and existing flat-COLR layers. Paint-time line height,
alignment/reference width and source partial-ligature/zero-width/background
endpoint arithmetic have authored native/synthetic cases. Packets survive source
closure; glyph handles remain Atlas identity/epoch checked. Background-only
preparation avoids raster/upload and remains usable after Atlas reset.

Raster-cache/Atlas/caller publication and Scene visible-count changes are staged.
Existing lazy original Draw/font metadata caches may populate independently.
Focused optimized native/synthetic and independent SDK mask/origin GPU evidence
covers representative fractional, forced, fallback, features, combining, palette,
recolor/translation/clip and late-failure/lifetime cases. The changed verification
script entrypoint tooling test and all58 relevant tooling tests pass. The
compiler-rejection suite was not rerun for these copied values; previous ownership
guards remain unchanged.

Wrapping, custom underline callbacks, broader color formats and exhaustive
phase/scale/platform matrices remain. No window/input/clipboard interaction or
broad IME/accessibility/performance qualification is claimed. Fixed planning
progress remains54% overall /60% Windows, Kit excluded; API coverage remains unset.


## validation-t164-t166

### Windows prototype, controls and desktop services

T164–T166 deliver the core-only Waypoint workbench, checked window options and
controls, and copied native dialog/prompt/open/reveal services. The prototype has
four screens, two palettes, responsive layout, editing/navigation, embedded assets
and background checksum/progress/cancellation. It does not install or launch games.

The optimized checked prototype passed 74 production headless frames with no Kit
inputs. Binary SHA256: `ac207945915e2c01ddb5520ba2433560e312b6e40398f96686a4a1acbf6c19fc`.
Actual offscreen GPU captures of Overview and Library were visually inspected.

Frozen wave `windows-prototype-20261111a` passes complete optimized native suites
with compiler safety enabled and disabled, plus 66 compiler-rejection fixtures.
Its manifest SHA256 is
`1d24f6c9e92e1d9dce2618a4ad195ffdbc1c5cbeac9f923981fb0304386781de`.
The first portable attempt exposed omitted common windowing membership.
Corrected wave `windows-prototype-20261111b` passes both complete optimized
portable suites; manifest SHA256 is
`a04589bda6d9832716d9009a688e1889d37f849f5b3da6c75476b59d3072867e`.
Both 671-input snapshots have identical runtime memberships and source hashes;
the sole changed input is config/targets.json adding portable windowing membership.
Native and rejection results therefore remain applicable. All 58 relevant tooling
checks pass.

Focused checks cover actual native adapters through fake Win32/COM calls, copied
SDK facts, lifetime/thread/owner guards, cancellation, failures and cleanup.
Desktop services are synchronous; per-call active owned-window selection falls
back to no parent. Window coordinates follow caller Win32 coordinates. Activation
respects Windows foreground policy. Popup and titlebar behavior are bounded
adaptations rather than full custom chrome parity.

Live dialog/window interaction, cross-monitor scaling, broad IME/accessibility,
performance and other platforms remain unqualified. DPI integration, animation
and expanded pointer handling are separate subsequent tasks. Fixed planning
progress remains 54% overall / 60% Windows; these tasks do not independently close
an entire remaining capability milestone. API coverage remains unset.


## validation-t167-t169

### Density, animation and expanded pointer transport

The 697-input frozen `dpi-frames-pointer-20261111a` wave passes complete native
and portable O1 suites with compiler safety enabled and disabled. Its manifest
SHA256 is `11d01ca975f133217992605660eff2f11be9549ff70bfa7d52ce399811e34336`.
All 69 compiler-rejection fixtures pass, including resource-capture schedule,
read and set restrictions. All 65 tooling tests pass.

T167 introduces explicit logical-layout/device-raster boundaries, density-aware
Atlas resets, fresh DirectWrite masks and a PMv2 prototype startup manifest.
Independent typed Windows SDK glyph-run analyses match complete mask bytes at
1×, 1.5×, 2× and return to 1×. Actual nonzero ink grows from 280 to 588 to 1,064
pixels, returning exactly to 280. Tests include fractional font/paragraph phase,
styled text, flat COLR layers, logical 128-unit fonts at 2×, stable editor
metrics/caret/hits and balanced native owners. Fake native transitions exercise
suggested rectangles, client-size changes and dirtying without WM_SIZE.

The optimized checked prototype passes 90 production headless frames and reports
actual PMv2 awareness. Its binary SHA256 is
`0cc18001104713d57b1a654aebe5586e9cd0616f3d8ca754ec67dd4a2a480697`.
Actual GPU previews at 96/144/192 DPI were inspected for both palettes. Return
to 96 DPI is pixel-exact. Different tile origins agree within one channel step
for text and geometry; recorded nearest-image integer-UV sampling ties retain
both images and pixel diagnostics rather than claiming strict image equality.
Preview manifest SHA256:
`88b0550166e71ccf8e79c1cfddd3a512b222fe00a6c6e8fc7bd57b7af6beaf64`.

T168 adds finite copied easing/timeline values and checked App-owned frame
requests. Tests cover explicit capture adoption/cancellation, callback faults,
reentrancy, reduced motion, idle behavior and real Host success-only delivery
through an in-memory driver. App-global timer pacing remains an adaptation;
native display links and operating-system motion preferences remain separate.

T169 adds five native pointer buttons, click/pressed metadata, leave events,
21 requested cursor styles and semantic-barrier coalescing. Actual native adapter
tests use fake Win32 calls; existing multi-window and window-control regressions
also pass. Generic listeners, gestures, OLE drops and explicit per-element cursor
stacks remain outside this increment.

No desktop input, live monitor dragging or dialogs were exercised. Broad
IME/accessibility/performance and cross-platform qualification remain open.
Fixed checklist progress remains 54% overall / 60% Windows, excluding Kit; API
coverage is unset. See [API conventions](dpi-animation-input.md).


## validation-t170-t173

### Application, style and motion services

Frozen wave `application-style-spring-20261112a` contains 720 inputs and passes
all four complete optimized native/portable runtime modes. Manifest SHA256:
`4ae22636727655363cda339fe0ba28d242fd0247615b520ca7d42fd97e765ba5`.
All 72 compiler-rejection fixtures pass, including application runtime copying
and resource-capture admission/read restrictions. All 58 relevant tooling checks
pass; seven unchanged wave-helper fixtures retain their preceding 65-test result.

T170 adds checked copied menu/command models, scoped typed callback ownership and
launch/deferred-quit/finish lifecycle around the caller's existing loop. Native
posting is injected in tests; no actual quit message or desktop mutation occurs.
Replacement, stale views/tokens, disabled ancestors, callback faults and cleanup
are exercised. Native menu UI, restart and power notification breadth remain.

T171 adds 50 copied style fields, optional refinement merging and explicit
typography inheritance mapped to real Element layout/paint. Tests exercise zero,
false, clear and per-edge/corner overrides, rich/non-style preservation and stale
borrowed font rejection. It does not add an automatic cascade or new layout engine.

T172 demonstrates finite navigation/selection/progress transitions and static
reduced-motion fallback. The optimized checked prototype passes 97 production
headless frames, including deterministic presentation/readiness/idle/cancellation
checks and existing DPI/controller flows. Binary SHA256:
`7572fba17e5edd8978bd123881d853cc7a0da6f4213b40fa92aed05e18f33fa7`.
Build manifest SHA256:
`33973ffeaf3d64e540613d97fee1df3e915a29034d4889b0b98a35e431b6cca2`.
The updated live-source GPU preview also passes both palettes at 96/144/192 DPI
and exact return to 96 DPI; the prior documented image-UV tie policy is unchanged.
Its 374-input manifest SHA256 is
`796ef632473eff7320ba6dc3558bc5e3748172829e53d68c558737c9a458b9f6`.

T173 adds analytic spring propagation, ramp targets, conservative settling,
playback/retarget/reduced-motion policy and scalar phase interpolation.
An independent double-precision differential-equation integrator checks all
damping regimes. Additional checks cover frame partition, determinant, steady
moving-target lag, settlement envelopes, overshoot and atomic clock/config faults.
Caller-owned SpringMotion is distinct from a retained animated Element wrapper.

These are bounded framework capabilities. Native display-link scheduling,
generic spring projections, full Style surface, live DPI/IME/accessibility,
performance and other-platform qualification remain. Fixed progress stays
54% overall / 60% Windows, Kit excluded; API coverage is unset.


## validation-t174-t175

### Arc/dash paths and anchored/deferred elements

The 733-input frozen `path-overlays-20261112a` wave passes complete native and
portable O1 suites with compiler safety enabled and disabled. Manifest SHA256:
`a1dd4dc87a6fd6a23a7cb02817e8b66a2e8a0c79931566f8ccaed1bf1ec9fbae`.
All 73 compiler-rejection fixtures and 58 relevant tooling checks pass.

T174 adds elliptical/relative SVG arcs and copied dash patterns through pinned
Lyon measurement/tessellation. Tests include source arc flags/rotation/signs,
degenerate cap behavior, odd/global/transformed/zero dash patterns, bounded work,
atomic admission and existing path ownership/paint regressions. Independent C
packet facts verify ABI2 sizes/offsets and rejection of an old four-byte version
packet before reading the larger structure. Four optimized Rust tests pass.

The pinned arc builder inserts a zero-length line which can cause the pinned
measurement sampler to emit NaN for an ordinary dashed arc. An independent
upstream reproducer demonstrates the defect. Dash measurement now removes only
exact zero-length lines; actual curves, arclength and undashed cap behavior remain.
Actual optimized GPU checks pass 6,340 analytic comparisons across straight
dashes, ellipses and repaired curved dashes, after source owners are released.
Antialiasing remains a separate opt-in capability under development.

T175 adds measured absolute anchored placement, attached fitting/flips and
deferred subtrees with bounded prepaint rounds and stable priority paint.
Committed hit, paint, clip and wheel targeting agree, including nested overlays
and scroll parents. Canvas wrappers transfer typed prepaint results into paint
using existing checked custom-element ownership. Tests cover source placement
quirks, viewport clip escape, explicit masks, depth capacity, exactly-once
callbacks and failed staging preserving prior scene/hit/identity. Existing
custom-element, custom-children and scrolling regressions also pass in all four
focused optimized modes.

The anchored wrapper measures its styled container rather than GPUI's child
union. No native windows, broad performance/accessibility/platform qualification,
or complete window draw-queue/cache parity is claimed. Fixed progress remains
54% overall / 60% Windows, excluding Kit; API coverage is unset.


## validation-t176-t177

### Semantic snapshots and manual element phases

The 752-input `semantics-manual-20261112a` frozen wave passes all four complete
native/portable O1 runtime modes. Manifest SHA256:
`6b2bbf0fc449dc9bb0a5c94c4892823ac49fccd56a0ecbebb3dd03238739a992`.
All 77 compiler-rejection fixtures pass, including semantic Store/manual-owner
copying and owned accessibility callback admission/read restrictions. All 58
relevant tooling checks pass.

T176 supplies portable stable semantic nodes, copied properties/readers,
transactional snapshots/listeners and typed action dispatch. Independent pinned
facts cover AccessKit enum/payload identities. Tests cover optional states,
UTF8/NUL/emoji/CRLF units, geometry, active-descendant gating, stable/reintroduced
identities, snapshot reads after owner closure, capacity/rollback and callback
cleanup. Enabled activation/deactivation now requests a fresh App frame even
while idle; forced-disabled stores do not demand frames.

T177 adds a checked exclusive manual AnyElement phase owner with intrinsic
min/max/definite root measurement, repeated constraint layout, absolute offset,
prepaint/paint/commit and replacement rollback. Real tests demonstrate 10/80/25
root widths, unchanged-constraint caching, fractional origin with 1.5× drawing,
logical hits and phase/thread/alias/parent checks. Allocation tracking in both
guard modes verifies delayed owned shadow copies and failed full-registry
admission cleanup. Mutating the original shadow array no longer changes the
owned description. Existing dynamic/custom/layout regressions also pass.

The unchanged ELEMENT-09 criterion is now earned by T175's anchored/deferred
elements and complete typed canvas lifecycle within the checked Tree model.
Window draw-queue/cache and broader identity integration remain in ELEMENT-08/10.
T176 earns the unchanged A11Y-01 portable semantic-tree criterion. It does not
earn native action/provider or assistive-technology milestones. The manual
Window/global-focus facade and broader motion wrappers remain incomplete.

The fixed 100/90 denominators remain unchanged: 56% overall / 62% Windows
(56/90, rounded), Kit excluded. API and hours percentages remain unset.
Native UIA, broad IME/accessibility/performance and other platforms remain
unqualified.


## validation-t178-t187

### Retained rendering, Windows services and lifecycle integration

T178-T187 pass all four complete native/portable O1 runtime modes, with compiler
safety enabled and disabled, from the855-input `windows-breadth-20261112d` wave.
Manifest SHA256:
`e7a6531ff7b17d223bc6fb993e2de8d77b4e5d67adb79a2c0d65f6ef6cb02b6e`.
The source scope is412runtime C3 files plus228native runtime-test files and
567portable inputs. All83ownership/compiler-rejection fixtures pass against
the same frozen source. All67tooling tests pass, including actual frozen/live17/29
Rust DLL isolation for both path and layout kernels.

The wave captures project path/layout/accessibility manifests, locks, pins and
kernel sources. Each selected kernel builds into a separate wave output. OS,
compiler, SDK and registry caches remain external; this is not a hermetic build
or OS sandbox. Old named waves retain their original external-kernel scope.

T178 adds opt-in antialiased path masks with exact density/fractional-origin
keys, bounded CPU LRU and reset-aware Atlas placements. The independent focused
GPU checkpoint covers12cases: rectangle, hole, cubic and dashed arc at1x/1.5x/2x.
Each case compares36,864RGBA values. Straight/hole coverage is exact; curve/stroke
coverage differs at most3within the authored4budget. Color checks model incoming
source-alpha quantization and one attachment conversion step; maximum ideal RGB
difference4. These are actual offscreen GPU results, not live display/performance
qualification. Seven optimized Rust tests pass; the observational benchmark is
ignored in ordinary tests. Existing binary paths and ABI2 packet proofs remain.

T180 adds bounded opt-in retained view layout/paint/pixel reuse with dependency
capture, transactional commit and fresh hit/focus/caret publication. Supported
subtrees skip actual callback/layout work on reuse. Unsupported/volatile cases
fall back explicitly. Mask/image pixels, source retirement, ownership failures
and prior-scene rollback execute. Complete upstream Window cache parity and
performance qualification remain open.

T179/T184 add the pinned AccessKit Windows bridge and lazy installation before
a portable semantic Snapshot. Rust owns copied trees and a bounded native-thread
action queue; main-thread C3 explicitly drains/dispatches requests. Reentrant
UIA-capable publication reacquires authority before querying a provider that may
have retired. The old branch fails the focused retirement regression; the fixed
branch passes in both optimized guard modes. Eleven optimized Rust tests,
private ABI2/SDK packet facts and fake native lifetime/Host/Renderer tests pass.
No actual UIA provider or assistive technology is instantiated by these checks.
Compiled dependency notices retain23exact packages/46notice files and hashes.

T183/T185 add ordered pending subscription activation, typed Window observation,
reserved dying-state release and copied bounds/activation notices. Creation and
release registration remain immediate. Internal activation is excluded from
callback counts. Host capacity failure holds consumed input and key tickets for
retry before another poll. Weak targets, cancellation/reuse, scope cleanup and
failure handling execute without increasing the default process stack.

T182 adds copied grid tracks, implicit/dense flow, placement, containing-block
mapping and style refinement on private rich layout ABI2. Version admission
precedes pointer reads; malformed input preserves output. Three optimized Rust
tests and strict C/Rust packet probes pass. Richer Taffy tracks are explicit C3
extensions. Named/subgrid/auto-fit/writing-direction/full CSS are not claimed.

T186 adds opt-in copied client chrome/titlebar hit regions and per-window frame
appearance acceptance status. Strict SDK/fake-adapter tests cover exact client
extents, DPI invalidation, resize/maximize/minimize/fullscreen restore, native
button routing, snap hit facts and cleanup. Reapplying an identical layout now
preserves pressed/hover/dirty state and does not demand an idle presentation.
These tests do not qualify live Snap Layout or DWM appearance.

T187 adds a checks-only reusable CPU UI context with isolated foreground clocks,
real model/editor/events/background work, bounded stepping and copied committed
inspection. Failed renders preserve inspection and scene. External background
scheduling is real and explicitly awaited; no native window, clipboard or GPU
is implied. Production membership excludes the testing module.

Full integration caught a real normal-stack rich-text regression. Large copied
cache records and unused paint/snapshot value temporaries accumulated under a
supported Element frame. Checked pointers, scoped heap work and a private
snapshot output helper remove those copies. The unchanged rich overflow suite,
including depth16and failed-frame pixel/identity preservation, passes in both
optimized guard modes with the normal1MiB stack. The full four-mode wave also
passes. No stack-limit increase or test weakening is used.

The original ELEMENT-07 manual AnyElement root/layout/offset/phase criterion is
now recognized as earned by T177's executed facade, revalidated here. Manual
Window/global-focus integration remains under the separate ELEMENT-10/core
facade work. Criteria and100/90denominators are unchanged:57%overall/63%Windows
(57/90rounded), Kit excluded. Retained cache completeness, native provider/action
qualification, detailed API closure and other-platform work remain open. No
API-symbol or engineering-hours percentage is inferred.

API ownership and scope: [retained framework services](retained-framework-services.md).
