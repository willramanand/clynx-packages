# Windows completion and framework pivot

User priority, 2026-11-12: finish a fully working Windows core prototype before
pursuing other OS parity. Keep platform interfaces separate throughout. The
eventual cross-platform objective remains; it does not block the first Windows
framework implementation.

The current 69% Windows figure is a fixed capability-checklist estimate. It is
not a framework-readiness percentage or an estimate of hours remaining.
The current execution target is48hours, ending2026-11-14 23:22UTC. This target
changes priority and batching, not the completion criteria or evidence required.
Use the first24hours for required feature closure/integration, the next16 for
candidate verification and fixes, and the final8 for regression fixes and the
pivot decision. Actual Windows interaction checks need an available desktop.
The [source-backed closure work](windows-feature-closure.md) now separates actual
implementation gaps from existing engines and unexecuted Windows qualification.

| Stage | Exit evidence |
| --- | --- |
| Windows core feature closure | Implement and connect the remaining core application/window, input/editing, text, layout, rendering, scheduling and native-service behaviors in one runnable application. No disconnected helper counts as an integrated feature. |
| Windows working-prototype gate | Exercise real resize/DPI/multiple windows, keyboard/pointer/text input, clipboard/IME, native services and application lifecycle; check basic accessibility delivery, cleanup, failure paths and regressions. Record startup, idle wakes/CPU, private/working-set/GPU memory and frame/interaction timing. Unexecuted broad qualification stays explicit. |
| First framework vertical slice | A versioned C API loads a hand-authored bundle, defines typed store slots, evaluates native binding bytecode, and incrementally updates text, conditional content and a keyed list. Native handlers work without loading a script engine. |
| Authoring and design proofs | Compile single-file components/styles into bundles, preserve compatible state on reload, add optional scripting, tokens/transitions and ordered dynamic backdrop blur. Reproduce representative VeryaOS and Vortex screens on Windows with their own assets and design systems. |
| Other OS parity | Implement and execute remaining native adapters against the same contracts after the Windows gate and first framework slice. Retain the complete core/API backlog and report remaining gaps. |

The renderer, text engine, retained elements, layout, state/effects, input and
window foundations already support the first two phases of the supplied design.
Their full Windows feature/performance exit criteria remain open. Typed dynamic
schemas/slots, bundle loader/template interpreter, native expression VM, versioned
C API, component compiler, hot reload and optional script integration are still
product-layer work; existing typed entities are not that runtime.

Freeze the boundaries between engine, platform, host embedding and future bundle
runtime now. Do not build the authoring layer around temporary platform pointers,
whole-frame rebuilding or unmeasured ownership simplifications. Keep engine
resource lifetimes explicit and runtime checks active in optimized builds.

The first framework slice is an implementation gate, not permission to call the
Windows port complete early. Conversely, full macOS/Linux parity and an exhaustive
symbol-by-symbol global audit are not prerequisites for starting it once the
Windows behavior gate is met. See [product direction](product-direction.md) and
the [fixed progress ledger](port-progress.json).
