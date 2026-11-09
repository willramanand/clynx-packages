# GPUI C3 experiment

## §G

Explore idiomatic C3 native UI: wgpu-native binding/ownership layer + incremental
GPUI architecture/behavior port; small working demos before broad parity.

## §C

- Separate project; Helios/Vortex unchanged.
- User authorizes fast experimental iteration; broad qualification deferred.
- C3 compiler v0.8.5_1 + wgpu-native v29.0.1.1 pinned locally; no global installs.
- GPU implementation reused as native binary, not rewritten. No browser.
- First executed platform Windows x64; macOS/Linux adapters pending.
- Bootstrap private C bridge constructs pinned wgpu descriptors + Win32 window;
  C3 owns public API, scene/layout/events/state. Bridge ≠ complete C3 wgpu binding.
- C3 no implicit destructor/copy hook; scoped cleanup ≠ compiler-enforced RAII.
- First UI borrows GPUI architecture; no GPUI source/API/component parity claim.
- First text bitmap ASCII; shaping/Unicode/IME/accessibility deferred.
- No runtime network services, telemetry, package fetching or incidental downloads.

## §I

- I.build: `./tools/build.ps1` → local pinned native executable.
- I.run: `./tools/run.ps1` → interactive native demo; `-Smoke` → bounded real GPU frames then exit.
- I.check: `./tools/check.ps1` → focused C3 ownership/scene checks + native smoke.
- I.ownership: typed `Owner{T}`/`Weak{T}` + explicit clone/take/release/upgrade;
  registry owns stable slots + independent lease tokens; assignment aliases lease.
- I.gpu: typed renderer wrapper, C3 quad slices, explicit close + scoped cleanup.
- I.ui: retained typed state + transient element descriptions → layout/scene/hit testing.

## §V

V1: every completion claim ! executed evidence; bootstrap ≠ full port.
V2: ordinary handle copy aliases lease; only clone allocates independent lease/ref.
V3: expired/foreign/released lease ! reject before payload/native access; final release destroys once.
V4: weak handles never extend payload lifetime; upgrade validates generation + creates own lease.
V5: registry ! outlive handles; registry objects address-stable; UI/registry/GPU API main-thread only.
V6: cleanup ! reverse ownership order on normal/error exits; take clears source; no panic cleanup guarantee.
V7: native bridge ! checked lengths, partial-init cleanup, balanced frame resource release; surface resize/minimize supported.
V8: normal demo ! demand-driven redraw; smoke ! three presented frames or10s timeout; real GPU render/present/error status.
V9: required lifetime checks ! normal runtime branches; release/safe-mode switches cannot remove them.
V10: public generic read/write ! reject disposable payloads at call site; typed resource adapters use private validated access.

## §T

id|status|task|cites
T1|x|Pin local tools/dependencies; architecture/API/provenance + build scripts|V1,I.build
T2|x|Typed ownership/weak lease prototype; safe+unchecked runtime checks pass; disposable payload copy rejected at compile time|V2,V3,V4,V5,V6,V9,V10,I.ownership,I.check
T3|x|C3 scene/state/layout/click demo through real wgpu-native window;3frames/0GPUerrors + native increment/reset/maximize/Escape observed|V1,V6,V7,V8,I.gpu,I.ui,I.run
T4|.|Replace bootstrap descriptor bridge with generated raw C3 wgpu bindings; keep public ownership API|V1,V3,I.gpu
T5|.|Port selected GPUI entity/context/element behavior with pinned upstream mapping; text shaping/focus/input|V1,V4,V5,I.ui
T6|.|Port selected GPUI Kit components; macOS/Linux adapters; broaden qualification after useful slice|V1,I.ui

## §B

id|date|cause|fix
B1|2026-11-09|wgpu INIT macro already compound literal; extra C cast rejected by MSVC|remove redundant cast; mechanical, no new invariant
B2|2026-11-09|catch used as expression; assertion-based checks disappear in unchecked builds|conditional macro + ordinary check branches; V9
B3|2026-11-09|C3 multiline control bodies require braces; method privacy attributes ignored|braces + private free functions; mechanical, no new invariant
B4|2026-11-09|C3 rejects zero-sized opaque marker struct|private nonempty pointer-only marker; mechanical, no new invariant
B5|2026-11-09|large scene exceeds default stack limit; obsolete formatter; call-form defined probe unsuitable|heap scene + bprintf + method-existence probe; V6
B6|2026-11-09|generic write function constraint instantiated for unused resource types|write becomes call-site checked macro; no new invariant
B7|2026-11-09|C3 appends executable extension to output basename|pass build/gpui-c3 basename; mechanical, no new invariant
B8|2026-11-09|frame-count-only smoke could spin indefinitely without acquisition|10s monotonic deadline; V8
B9|2026-11-09|foreach reference binding assigned value without dereference|explicit pointer assignment in capacity check; mechanical, no new invariant
B10|2026-11-09|generic state read exposed disposable payload copy|call-site resource rejection + private adapter accessor; V10
B11|2026-11-09|negative fixture used var outside permitted inference context|explicit types in fixture/example; intended constraint diagnostic required
