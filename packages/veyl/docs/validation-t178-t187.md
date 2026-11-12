# Retained rendering, Windows services and lifecycle integration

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
