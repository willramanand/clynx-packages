# Windows continuation: assets, editing and lifecycle

## Frozen first milestone

`build/verification-waves/continuation-core-20261113a/manifest.json` captures
1,277 project inputs. The complete optimized Windows checked runtime and portable
unchecked runtime both pass, including the final modal extent-change regression.
This snapshot predates the subsequent visual-caret, device-recovery and generic
input-handler work; those changes require their own final evidence below.

- T275: owned decoded GIF/WebP frame resources, rational delays, frame-aware
  atlas/Element/Scene paths and production presentation-gated playback. Added
  atomic-admission, late/paused playback, replacement and cache-identity checks.
  Actual inactive windows pause playback and resume with a fresh time baseline.
- T276: grapheme-safe Ctrl+Left/Right, Shift selection and Ctrl+Backspace/Delete
  through the existing single-line Buffer/History. Explicit Unicode identifier,
  whitespace and symbol classes; no UAX29/dictionary word-breaking claim.
- T277: modal repaint respects explicitly paused logical windows even when the
  cached native extent remains positive. READY callbacks survive the pause,
  resume once on explicit bounds/native extent change, and do not create idle
  redraw demand. The original failing regression is recorded in `build/modal-red.log`.

The optimized production binary passes 100 headless workbench frames and the
hidden two-real-window close-either lifecycle check. Those runs include decoded
animation, failed/successful presentation, reduced-motion freeze, inactive-window
pause/resume and teardown. They do not open dialogs or claim visible review.

Independent animated-image GPU checks pass on Vulkan and D3D12: 8 captures and
64 authored channel comparisons per backend, zero mismatches. These check frame
selection, disposal/composition, source-owner retirement and clipping; they are
small independent probes, not exhaustive image coverage. All six native codec
release/offline tests pass.

The tooling suite reports 78 tests, OK with two explicit skips: the managed
execution environment denies temporary NTFS junction creation. Junction guard
code remains active; neither skipped fixture is reported as executed coverage.
Cleanup retention/WhatIf/cutoff/unknown-folder tests pass; the cleanup junction
fixture has the same explicit environment skip.

## Combined continuation checkpoint

`build/verification-waves/continuation-final-20261113c/manifest.json` captures
the subsequent generic input-handler, visual-caret and device-recovery work.
The complete optimized checked Windows runtime and optimized unchecked portable
runtime pass (`build/final-native-c.log`, `build/final-portable-c.log`).
The production workbench passes 114 injected frames, including generic
preedit/commit and single-step undo, keyboard/editor coexistence, animation and
checked teardown (`build/final-workbench.log`). Two real hidden, nonactivating
Host windows also pass close-either lifecycle checks (`build/final-hidden.log`).

- Generic input handlers use explicitly owned typed captures and checked UTF-16
  ranges, transactional frame publication, retained-cache identity and scoped
  query/replacement/composition delivery. Legacy geometry does not erase an
  application-owned handler's caret configuration. Native keyboard editing
  remains available alongside delegated text/composition requests.
- Visual Left/Right uses shaped primary caret positions at grapheme boundaries,
  with physical selection collapse and mixed-direction coverage. This is not
  exhaustive bidi caret-affinity or multiline navigation qualification.
- Existing renderers recover shared device resources after device loss while
  retaining their native window identity. Independent optimized Vulkan and
  D3D12 checks exercise actual DeviceDestroy plus injected loss notification,
  failed staging/retry, shared peers, close-either and ordinary-error separation
  (`build/final-device-recovery-{vulkan,dx12}.log`).

These recorded results apply to that frozen checkpoint. Later implementation
waves require new verification; visible interaction and final performance gates
remain open.

## Second frozen wave

`continuation-wave2-20261113b` captures 1,306 inputs, now including the workbench
sources, embedded assets and application manifest. Complete optimized checked
Windows and unchecked portable suites pass. The optimized production workbench
passes 114 frames and its injected clipboard success/failure/undo/window-isolation
checks. LF-only editing remains opt-in; default single-line admission is retained.
Generic IME geometry now anchors candidates at the marked range/current visual
line, with reversed-selection and missing-geometry regressions.

The frozen hidden D3D12-first idle probe passes with two Host windows sharing one
device. Over a seven-second settled interval it observes zero redraws, frames,
input batches or zero-timeout waits; sampled private memory peaks at 437,628,928
bytes and working set at 246,149,120 bytes. Sampled CPU is 0.046875 seconds over
6.899889 seconds (0.68% of one core). This short hidden sample is not a final
startup/idle/visible/GPU-memory budget result. Raw logs are `build/wave2-*.log`;
the detailed hashed report is in the wave's `results/prototype-idle/checked/`.

## Paragraph editing and follow-up checks

`continuation-wave3-20261113a` passes complete optimized checked Windows and
unchecked portable runtime suites. Its optimized workbench hits stack exhaustion
after the earlier editor checks, so it is **not** a passing application checkpoint.
Subsequent scenario/composition helper extraction fixes the deep call chain
without raising the stack reserve: the unoptimized `headless` frame falls from
303,008 to 688 bytes and `render_root` from 266,664 to 117,080 bytes. The later
checked O0 workbench passes 114 production frames, including notes.

The notes editor uses opt-in LF/history/composition values and copied native
paragraph geometry: grapheme destinations, preferred-X vertical movement,
visual row edges, hit tests, bidi selection fragments and explicit affinity.
Exact-key geometry reuse measures 96 C3 allocations / 8,466,176 bytes versus
3 allocations / 264,568 bytes for 32 identical queries (31 hits). Failed builds
and aborted-frame retries are checked. Injected 440-device-pixel windows at 2x
and 3x check horizontal caret scrolling, painted caret/provider/pointer agreement
and the 12-row admission policy. These are not real monitor or OS IME tests.

The private renderer now retains growable quad scratch instead of embedding
8,192 quads in every State. State shrinks from 1,081,904 to 576 bytes, plus
retained scratch (8,448 bytes for the minimum 64-quad allocation, at most
1,081,344 bytes). The independent checked pixel matrix passes 303 frames and
8,665,344 channel comparisons with zero mismatches under its existing tolerances.
Optimized Vulkan/D3D12 recovery tests additionally check old-scratch preservation
on failed replacement, retirement on success, independent peer capacities and
survivor storage after either peer closes. No process-memory saving is inferred
from struct sizes alone; idle reports now include dynamic staging separately.

Real hidden Win32 session probes pass two fresh-thread owner-release orders.
The optimized C3 Host/Runtime probe passes in fresh bounded processes when
either HWND receives synthetic confirmed session end: callbacks defer until
ordinary Host retirement and Runtime finish, and both HWNDs/shared-device owners
retire. No actual OS shutdown/logoff is requested. The real hidden text probe
passes checked O0 and O1 with WM_CHAR surrogate ordering, per-window isolation,
pending-key consumption/TranslateMessage and complete capture/window/device
cleanup. These target owned HWNDs and do not qualify actual keyboard/IME input.

Combined verification passes against `continuation-wave4-20261113a` (1,317
captured inputs): complete optimized checked Windows and unchecked portable
runtime suites, 114 production workbench frames and real hidden two-window
lifecycle checks. Later SVG and sleep/wake work is separate from that checkpoint.
Tooling also passes 79 tests with two explicit junction-creation skips; the added
SVG frozen-kernel isolation probe separately passes (11 verification-wave tests,
one junction skip). That probe proves mutable SVG source changes do not alter
newly captured frozen native kernels; older waves retain their external SVG scope.

## Later Windows checkpoints

Frozen waves 5 through 8 pass complete optimized checked Windows and unchecked
portable runtime suites, 114 production headless frames and hidden two-window
lifecycle checks. Wave 5 captures 1,329 inputs, wave 6 1,334, wave 7 1,337 and
wave 8 1,341. Their `build/waveN-*.log` results apply to those snapshots.

These checkpoints add 4,096-pixel SVG admission with independent Vulkan/D3D12
pixel checks, deferred sleep/wake callbacks with receiver retirement, copied
multiline editor semantics, named actionable workbench controls, and checked
App window enumeration. Real SDK UIA reads pass against owned hidden HWNDs in
wave 7; action transport is a later change requiring its own checkpoint.
An actual Win32 Ctrl-number regression found that successful zero-text
ToUnicodeEx results were losing preview authority. Wave 8 checks the correction
with native keyboard state, message translation and unconsumed-key cases.

Wave 8's hidden D3D12-first timing probe uses one shared device on the RTX 5090.
Startup to the first accepted backend frame measures 683.392 ms in one process.
Across 32 samples after eight warmups, forced build/layout median/p95 is
5.415/5.679 ms; submission is 1.268/1.485 ms; combined time for two windows is
6.719/7.043 ms. A copied F6 theme action measures 8.539/8.910 ms combined.
The final four idle turns submit no frames. These CPU elapsed intervals can
include blocking; they do not measure GPU completion or physical display latency.
The hashed report is `results/prototype-timing/checked/timing-report-d3d12first.json`
inside that wave. The earlier wave 7 timing attempt failed and is not evidence.

A narrow visible review of frozen wave 5 confirms multiline typing, library
search, item preparation, maximize/restore and an About prompt. It also exposed
the Ctrl-number issue and incomplete button semantics corrected afterward.
Visible folder cancellation, real IME, monitor transitions and broad assistive
technology qualification were not completed. The workbench was left open when
the user resumed interacting with it.

The wave 8 internal test package passes a fresh staged headless launch and checks
221 file hashes / 222 archive entries. Packaging explicitly requires
`-InternalTestOnly`: complete pinned wgpu binary/transitive notices and clean-host
dependency qualification remain open. This is not a redistributable release.

Wave 9 captures 1,357 inputs including owned async prompts and the production
About caller, typed processors and the production density action, and actual SDK
UIA action transport. Complete optimized checked Windows and unchecked portable
runtime suites, the 116-frame production workbench and hidden two-window
lifecycle checks pass. Actual SDK MTA UIA reads, SetValue, Select and Invoke pass
against two hidden inactive HWNDs, including Unicode model/history/selection,
stale/read-only/retired rejection, peer isolation and complete cleanup
(`build/wave9-{native,portable,workbench,hidden,uia}.log`). Async single-path dialogs
and fixed-window observers land after this snapshot and require the next gate.

Current tooling verification passes 87 tests with two explicit junction-creation
environment skips (`build/wave10-tooling.log`). The async folder/export production
callers pass the checked Debug workbench build and 116-frame headless run,
including pending/deduplicated requests, copied accepted paths, cancellation,
completion/admission failures and teardown before Host destruction
(`build/path-integration/{build-debug,headless-debug}.log`). Fixed-window entity
and event observers pass focused checked Debug lifecycle/routing checks and two
disposable-capture compiler rejections. These focused results are not a substitute
for the next optimized combined snapshot.

Wave 10 captures 1,375 inputs. Its optimized production workbench passes 116
headless frames and hidden two-window lifecycle checks; native prompt/path SDK
adapters also pass. Both complete runtime suites stop at an older typography
test's exact `FIELD_COUNT==75` assertion after display-none appended a style
field. This is **not** a passing complete-runtime checkpoint. The following
source revision checks the typography-owned field positions and low-word mask
instead of freezing the total count of unrelated styles; the next full gate
must verify that correction and the new features together.

Wave 11 captures 1,383 inputs and passes complete optimized checked Windows and
unchecked portable runtime suites, 116 production headless frames and hidden
two-window lifecycle checks (`build/wave11-*.log`). The complete suites include
the corrected typography invariant, fixed-window observations, single/multiple
path Tasks, display-none, Hidden and typed close callbacks. The workbench now
uses display-none for its keyed empty-history placeholder and accepting typed
close callbacks for native/capable injected drivers. Its injected close proof
checks both orders, exact Window/model routing and acknowledgement retry without
callback replay. Disposable close-capture rejection also passes.

Multiple-path results use explicit main-thread `PathResults`/`Paths` leases;
pending Tasks and surviving results block registry close. Native fake COM checks
exercise 40 ordered Unicode selections, late failure and cancellation. Hidden
retains layout/prepaint, accessibility descriptions and programmatic focus while
suppressing paint-time interaction registration; display-none removes allocation
and prepaint publication. These are distinct pinned GPUI behaviors.

An additional checked O0/O1 probe over frozen wave 11 production posts real
`WM_CLOSE` only to its two owned hidden inactive HWNDs. Normal `Host.next`
delivers typed callbacks after WndProc unwinds; refusal, acceptance, duplicate
coalescing, request identities, both close orders and cleanup pass. Its report
explicitly labels the hashed live test-fixture overlay over frozen production
(`results/native-close-callback-o{0,1}/checked/close-callback-report.json`). Later
layout changes remain separate.

## Repository cleanup

156 numbered historical validation documents are consolidated without dropping
recorded results into [one history](validation-history.md). Markdown targets and
JSON evidence paths/line references were rebased. The root README now exposes
setup, build/run/check commands and the [documentation guide](README.md).

Removed 108 stale verification snapshots and 180 stale generated build folders;
retained two recent snapshots, canonical prototype/preview output and native
build caches. The measured remaining build tree was 1.96 GiB / 7,037 files before
subsequent work began. Source, pinned dependencies, attribution and unknown data
folders remain. `tools/clean.ps1` supports preview, retention and a modification
cutoff; it validates absolute build paths and rejects redirected directories.
An additional opt-in legacy-artifact pass removed 5,075 compiled files from
numbered historical experiments, freeing 7.62 GiB. Their source probes, upstream
references, logs and manifests remain; pinned dependency/toolchain directories
are excluded. Cleanup tests cover opt-in, WhatIf, cutoff and source/pin retention.

## Scope limits

Broader visible compositor/DPI/input review, real IME/clipboard interoperability,
assistive-technology qualification, broad typography/platform qualification and final
startup/idle/frame/memory budgets remain open. No new whole planning criterion
was earned: fixed estimates remain 62% overall / 69% Windows. A passing earlier
snapshot does not qualify later edits automatically.
