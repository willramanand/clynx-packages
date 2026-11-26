# Precedents: native markup DSL + C ABI (research 2026-11-13)

Input to FW-A (ABI) and FW-B (language spec) in [framework-direction.md](../architecture/framework-direction.md).
Numbers re-checked against sources by the research lead unless marked *(unverified)*. Original brief assumed C/C#
hosts; user's first hosts are C++ and C3 — C# notes kept for later.

## Lessons per precedent

- **Slint** (closest analog). One front end, two back ends: AOT codegen per language + interpreter for dynamic
  languages [S1][S2]. Live preview swaps in the interpreter; renaming a property used from native code → app "may
  terminate" [S3] → we check a schema hash and reject. No public C API: C++ = cbindgen headers + hand wrappers over
  internal FFI [S4] → a stable C ABI is our differentiator. Model = row_count/row_data + notify added/removed/changed/
  reset, main thread only [S5]; ListView instantiates visible rows only [S6]. Lazy dirty-marking, deps tracked at
  runtime; assigning a bound property breaks the binding [S7]. Purity compiler-enforced [S8]; statements = assign,
  let, if/else, call, no loops [S9]. `invoke_from_event_loop` thread-safe [S11]. License GPLv3 / royalty-free (badge,
  no embedded) / commercial [S12]. Footprint "<300K RAM" only in forks *(unverified)*.
- **QML** (expression-creep warning). Any JS expression allowed in bindings [Q1]; JS assignment silently removes
  bindings [Q2]. Typed compilation came late, partial: qmlsc commercial-only [Q3], untyped functions not compiled [Q4],
  duck typing blocks it [Q5], qmltc tech preview [Q6]. AOT payoff = startup, not frames: iMX6ULL boot 682.76 ms →
  428.04 (qmlsc) → 346.74 (qmltc), FPS ~50.3 → 50.8 [Q7]. QAbstractItemModel begin/end bracketing or "invalid state"
  [Q9]; ListView reuseItems off by default [Q10]. Qt Bridges (2025) retrofits C#/Kotlin/Python/Rust/Swift [Q11].
- **XAML family**. Compiled bindings win: MAUI ~8x (OneWay/TwoWay), ~20x (OneTime), required for NativeAOT [X2];
  x:Bind codegen, OneTime default [X1]. MAUI XAML source gen: inflation 100x faster Debug, 25% Release [X3] → don't
  ship a slow reflective dev path. Creep: .NET 11 preview adds C# expressions + x:Code in XAML [X3]; Avalonia 12
  compiles every Binding [X4].
- **Razor/Blazor**. Copy syntax, not perf model: `.razor` → C# class, code-behind partial [R1]; coarse subtree
  re-render, ~0.06 ms/component instance, 4,000 cells × 10 params ≈ 150 ms; Virtualize renders 20 of 100,000 [R2].
- **C-ABI toolkits**. Sciter: single `SciterAPI()` function table with version first [C1]; mixed AddRef rules, "not
  recommended to store HELEMENT" [C2] → use generational IDs; virtual list = sliding window ~2x visible, filled on
  `contentrequired {where,start,length}` [C3]. libui-ng: `(fn, void* data)` callbacks, host-pulled table model,
  "@todo Document ownership" [C4]. Flutter embedder: `size_t struct_size` first in every ABI struct, version macro,
  result enum, platform-thread rule, user_data last [C5]. webgpu.h: `{data,length}` UTF-8 string views, chained
  structs, callback-info with userdata1/2, explicit callback mode [C6]. dear_bindings: C API + JSON metadata for other
  generators [C7]. .NET: LibraryImport source-gen [N1]; UnmanagedCallersOnly static + blittable [N2]; bool marshals as
  Win32 BOOL by default [N3].

## ABI recommendations (deltas on contract draft §C ABI)

1. Generic, component-agnostic ABI (`mount(component_id)`, `set_<type>(inst, slot, v)`, `get_*`, batch begin/commit,
   `on(inst, event_id, cb)`, list ops). Compiler emits per-component metadata JSON + schema hash; generators (C header,
   C3 module, C++ wrappers, later C#/Rust/Python) build typed veneers from it. ABI never grows per component.
2. Handles `u64` kind|generation|slot. Owned vs borrowed in function names (`_create`/`_clone` owned, `_get` borrowed
   for the call). Stale → `STALE_HANDLE`.
3. Schema hash passed at mount/reload; mismatch → `SCHEMA_MISMATCH` naming the slot.
4. Callbacks `{struct_size, fn, userdata1, userdata2, drop}`; `drop` exactly once after unregister/unmount and after any
   in-flight call; dispatch only on main thread inside the pump.
5. Main-thread rule; only `ui_post(fn, userdata, drop)` thread-safe. Wrong thread → `WRONG_THREAD`.
6. Strings/slices `{ptr,len}` UTF-8 both ways; inputs copied; outputs to caller buffer or epoch-scoped view. Bool = u8.
7. Lists: (a) engine-owned keyed list pushed by host (< ~1k rows); (b) host-pulled virtual list: `count`, `key_at(i)`,
   `fill(range, row_writer)` once per newly visible range; notifies carry ranges + post-change count
   (`inserted(i,n,new_count)`, removed, changed, moved, reset), engine rejects inconsistent counts. Uniform heights
   first (`src/ui/elements/uniform_list.c3`), ~2x overscan.
8. Status enum + per-instance diagnostic query; no global last-error.
9. `struct_size` first in every in/out struct; append-only within a major; capability bits; expression ISA versioned.

## DSL recommendations

- Templates: elements, components, `@if/@else`, `@foreach (x in list) key=x.id` (key mandatory), slots, `@onclick` →
  code-behind event ID. No `@code` blocks. Docs must say `@(...)` is our expression language, not C++/C3.
- Expressions pure, total, typed: literals, slot/field reads, arithmetic, comparison, logic, ternary, `??`,
  interpolation with format specs, fixed builtins (min/max/clamp/len/format).
- Inline handler statements only: `slot = expr`, `if`, `emit event(args)`. No loops.
- Slot kinds fixed at compile time: `state`, `derived` (read-only), `prop`. Writing derived = compile/ABI error
  (removes Slint/QML silent binding breakage).
- Creep escape valve: host-computed state slot. Host-pure calls in bindings only by later evidence-backed decision.
- Static DAG is an untested bet (precedents track at runtime) → slice counts evaluations.
- Bytecode in dev and release first; AOT later, gated on measurement (QML: startup −38..−49%, FPS ≈ same [Q7]). AOT
  needs a toolchain decision (users never touch C3: emit C, or ship c3c inside the tool).

## Risks

N generators (metadata contract + golden tests each); GC hosts (delegate lifetime, reentrant set from handlers);
renamed slots under hot reload (schema hash → diagnostic); static DAG across `@foreach` row scopes (per-row slot
arrays); virtual list variable heights / anchoring / focus on recycled rows; expression creep; unmeasured FFI cost;
decide our compiler/runtime license early (Slint badge + embedded fee, qmlsc commercial).

## Slice proposal (adapted to C++ + C3 hosts)

One markup file, driven from a C3 host and a C++ host: counter (state, derived label, click → host → set) + 10,000-row
host-pulled virtual list (uniform height, keyed, fill(range), insert/remove/move notifies, row click). Tests: stale
handle, wrong thread, schema mismatch, drop exactly once, notify count mismatch rejected, reentrant set in handler.
Measure (record, not claim): binding evals per click, FFI crossings per scroll frame (~1 fill per new range), startup,
private bytes, frame-time distribution per host.

## Sources

- [S1] https://github.com/slint-ui/slint · [S2] https://docs.slint.dev/latest/docs/python/api/functions/load_file/ ·
  [S3] https://docs.slint.dev/latest/docs/slint/guide/tooling/live-preview/ ·
  [S4] https://cdn.jsdelivr.net/gh/slint-ui/slint@1.16.0/docs/development/ffi-language-bindings.md ·
  [S5] https://docs.slint.dev/latest/docs/cpp/api/slint/model/ ·
  [S6] https://docs.slint.dev/latest/docs/slint/reference/std-widgets/views/listview/ ·
  [S7] https://docs.slint.dev/latest/docs/slint/guide/language/concepts/reactivity/ ·
  [S8] https://cdn.jsdelivr.net/gh/slint-ui/slint@1.3.1/docs/reference/src/language/concepts/purity.md ·
  [S9] https://docs.slint.dev/latest/docs/slint/guide/language/coding/expressions-and-statements/ ·
  [S10] https://github.com/slint-ui/slint/discussions/1818 ·
  [S11] https://docs.slint.dev/latest/docs/rust/slint/fn.invoke_from_event_loop ·
  [S12] https://github.com/slint-ui/slint/blob/master/LICENSES/LicenseRef-Slint-Royalty-free-2.0.md
- [Q1] https://doc.qt.io/qt-6/qtqml-javascript-expressions.html · [Q2] https://doc.qt.io/qt-6/qtqml-syntax-propertybinding.html ·
  [Q3] https://doc.qt.io/qt-6/qtqml-qml-script-compiler.html ·
  [Q4] https://www.qt.io/blog/optimizing-your-qml-application-for-compilation-to-c ·
  [Q5] https://www.qt.io/blog/compiling-qml-to-c-avoiding-duck-typing · [Q6] https://doc.qt.io/qt-6/qtqml-qml-type-compiler.html ·
  [Q7] https://qt.io/blog/benchmark-of-qtquickcompiler-on-low-end-embedded-linux ·
  [Q8] https://www.qt.io/blog/compiling-qml-to-c-a-4x-speedup · [Q9] https://doc.qt.io/qt-6/qabstractitemmodel.html ·
  [Q10] https://doc.qt.io/qt-6/qml-qtquick-listview.html · [Q11] https://www.qt.io/blog/about-the-new-qt-bridging-technology
- [X1] https://learn.microsoft.com/en-us/windows/apps/develop/platform/xaml/x-bind-markup-extension ·
  [X2] https://learn.microsoft.com/en-us/dotnet/maui/fundamentals/data-binding/compiled-bindings ·
  [X3] https://learn.microsoft.com/en-us/dotnet/maui/xaml/xamlc · [X4] https://docs.avaloniaui.net/docs/avalonia12-breaking-changes
- [R1] https://learn.microsoft.com/en-us/aspnet/core/blazor/components/?view=aspnetcore-10.0 ·
  [R2] https://learn.microsoft.com/en-us/aspnet/core/blazor/performance/rendering?view=aspnetcore-10.0
- [C1] https://raw.githubusercontent.com/c-smile/sciter-sdk/master/include/sciter-x-api.h ·
  [C2] https://raw.githubusercontent.com/c-smile/sciter-sdk/master/include/sciter-x-dom.h ·
  [C3] https://docs.sciter.com/docs/behaviors/behavior-virtual-list · [C4] https://raw.githubusercontent.com/libui-ng/libui-ng/master/ui.h ·
  [C5] https://raw.githubusercontent.com/flutter/engine/main/shell/platform/embedder/embedder.h ·
  [C6] https://raw.githubusercontent.com/webgpu-native/webgpu-headers/main/webgpu.h · [C7] https://github.com/dearimgui/dear_bindings
- [N1] https://learn.microsoft.com/en-us/dotnet/standard/native-interop/pinvoke-source-generation ·
  [N2] https://learn.microsoft.com/en-us/dotnet/api/system.runtime.interopservices.unmanagedcallersonlyattribute ·
  [N3] https://learn.microsoft.com/en-us/dotnet/standard/native-interop/type-marshalling

Not re-checked by research lead (reader-supplied): X1 wording, X4, S7/S8 quotes, C2/C4 header quotes, C6 field names.
