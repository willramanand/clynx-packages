# Windows interaction and paint integration

T188, T189, T190 and T192 pass all four complete native/portable O1 runtime
modes with compiler safety enabled and disabled. The886-input
`density-listeners-modal-opacity-20261112c` wave has manifest SHA256
`dfbf484a4fd7be065859c3663392700977ff03319f1885d62aaddf502ae1a7a1`.
It contains431production C3 files,233native test files and584portable inputs.
All87compiler-rejection fixtures pass against that same source. All67tooling
checks pass for the interaction integration tools; later SDK link additions are
also exercised by the successful native runtime build/probes.

T188 makes Host client extent and pointer input logical exactly once using a
checked captured density. Text-input/caret remain device coordinates. A held
native batch retains its geometry through capacity/render failure and retries
before another poll or ticket publication. Actual font/geometry/editor tests
cover1x/1.5x/2x/return1,128logical fonts, independent windows and mixed resize→move
or resize→click batches. Minimize retains the last usable Tree while focus,
cancel and key input proceed. An explicit zero logical viewport also remains
paused when old native geometry is unchanged, including ordinary idle polls;
real native extent/density change or explicit nonzero bounds resumes it. The
unchanged frame scheduler integration probe now verifies no callback delivery or
ready-frame spin during that pause. These are fake-driver/CPU tests, not actual
monitor dragging qualification.

T189 adds typed generic Element listeners with explicit resource/capture
ownership, frame/dynamic pins and transactional committed listener banks.
Tests execute capture/bubble order, clipping, focused key ancestry, source click
button quirks, current target geometry, retirement/reentry, cache fallback and
actual editor/default behavior. One-use default tokens prevent replaying or
bypassing listener interception; the no-listener route preserves its old API.
Four new ownership admission/read rejection fixtures extend the previous83.
See [listener contracts](../src/input/listeners/README.md).

T190 adds scoped main-thread redraws while a native move/resize/menu loop is
inside an owning poll. A16ms timer is a fallback, not native vsync. Public Host
busy/retirement checks remain active; a checked private permit admits the
specific nested render/update. Native/client extent refresh happens before GPU
surface configuration. Only actual successful presentation delivers callbacks.
Faults retain the captured batch/ticket for retry. SDK fake helpers and the
actual window adapter exercise400adjacent resize events, input barriers,
reentry, callback/timer faults, minimized/hidden/closed windows and cleanup.
The same permit must pass both current-Window and observer-transport admission;
the old second gate failed its focused observer regression and is corrected.
No real window or live GPU modal presentation is qualified by these fixtures.

T192 adds optional Element/refinement opacity and scoped Scene draw opacity.
Own primitive ranges use full path ancestry so deferred/custom/focus output is
scaled once. Gradient endpoint alpha scales; inset-shadow geometry fields stay
unchanged. Zero opacity keeps layout/hits. Cache keys include ancestor opacity;
replay does not apply the factor again. Tests execute nested, early-return/fault,
style zero/clear/invalid admission, deferred output and actual retained cache
miss/reuse/ancestor-change paths. This is per-primitive opacity, not an isolated
offscreen group/blend/transform layer.

Both optimized offscreen GPU modes independently compare4,096RGBA channels
against authored nested/source-over rectangles. Maximum ideal-byte error is1;
allowed format precision is2RGB/1alpha bytes for the two RGBA8/sRGB draws.
Captured fixture SHA256:
`e6d12b55de9c5346f5a52b44a49c7f839da8d8f3326ffe273d13c14fc4b94a5a`.
These runs use the earlier886-input base plus that separately captured fixture;
public opacity code is unchanged in the final wave. No native window/surface or
presentation is created.

The larger Element descriptors exposed another normal-stack rich paragraph
boundary. Six private text files now use pointer/output transports and existing
scoped workspaces, preserving public copied APIs and validation/publication
order. Combined private paragraph/wrap stack reservation falls by149,792bytes.
The unchanged overflow/depth16/pixel-preservation/native-balance test and all
four complete suites pass with the normal1MiB stack; no linker stack increase or
test weakening is used.

T195 connects the actual prototype native poll to the scoped modal adapter.
Headless checks call the same scene-preparation callback at1x/1.5x/2x, checking
fresh logical geometry, unchanged idle and minimized behavior. The versioned
prototype also executes100production frames across screens, skins, input,
background work and finite motion. Its exact separately captured example/asset
and embedded PMv2/CommonControls manifest records accompany the binary. This
connects the feature but does not qualify live dragging/display behavior.

List behavior, committed Element semantics, external file drops and focus/system
preference APIs continue in separate batches. Fixed planning progress remains
57%overall/63%Windows, Kit excluded. Native display/IME/AT/performance/release and
other-platform qualification, full rendering layers and global API closure remain
open. API-symbol and engineering-hours percentages are unset.
