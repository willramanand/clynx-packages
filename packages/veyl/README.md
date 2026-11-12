# GPUI C3 experiment

Independent C3 native UI experiment: checked ownership APIs, a GPUI-style state /
element / scene model, and wgpu-native rendering. Windows x64 first.

The target is a fast, lightweight cross-platform C3 framework with a C API,
Svelte-style compiled bundles, native reactive bindings and optional scripting.
[Product direction](docs/product-direction.md) records the supplied framework
design and the VeryaOS/Lumen and Vortex/Ember & Ash proof targets. GPUI core
porting continues; GPUI Kit is outside current scope except justified reuse.
[Progress estimates](docs/port-progress.md) use a fixed GPUI-core capability
checklist with evidence; they do not claim audited API coverage or release readiness.

The core-only [Windows workbench](examples/windows-prototype/README.md) exercises
four screens, two palettes, editing, background work and native desktop controls.
Build with `./tools/build-prototype.ps1`; use `./tools/run-prototype.ps1` to open it.
[Prototype validation](docs/validation-t164-t166.md) records the verified scope.
[Density, animation and pointer APIs](docs/dpi-animation-input.md) now have
[optimized native/portable validation](docs/validation-t167-t169.md), including
fresh text masks and GPU previews at 100%, 150% and 200% display scaling.
[Application lifecycle](docs/application-lifecycle.md), [style refinement](docs/styles.md)
and spring/motion services have [combined validation](docs/validation-t170-t173.md).
[Anchored overlays and canvas](docs/anchored-elements.md), plus elliptical/dashed
paths, have [optimized integration evidence](docs/validation-t174-t175.md).
[Portable accessibility](docs/accessibility.md) and manual element phases have
[combined ownership/phase validation](docs/validation-t176-t177.md).

Static [SVG assets](docs/svg-assets.md) now parse once into checked owned documents
and rasterize color or tinted alpha icons through the existing image renderer.
CPU ownership/geometry and explicit offscreen GPU fixture checks execute;
[named SVG caching](docs/svg-cache.md) reuses parsed assets and independently owned
image snapshots. Full SVG/DPI/platform qualification remains open.

[Named asset sources](docs/asset-sources.md) now support copied embedded bytes,
empty sources and typed custom load/list providers with scoped output and explicit
resource ownership. The broader asynchronous asset facade remains.

```powershell
./tools/bootstrap.ps1   # explicit development downloads, pinned SHA256
./tools/bootstrap-unicode.ps1 # pinned text data for regeneration/checking
./tools/bootstrap-layout.ps1 # locked Taffy dependency; installed Rust MSVC toolchain
./tools/bootstrap-path.ps1 # locked Lyon path dependency, same local Rust cache
./tools/bootstrap-svg.ps1 # locked resvg/usvg static SVG dependency, same local Rust cache
./tools/run.ps1         # build and open the interactive counter
./tools/run.ps1 -Smoke  # render three actual GPU frames, then close
./tools/run.ps1 -Multi  # open the two-window example (live review pending)
./tools/check.ps1       # focused API/input checks and native smoke
./tools/check.ps1 -Headless # focused checks without opening windows
./tools/check-portable.ps1 # core/UI with CPU Taffy and stdlib threads; no project window/graphics backend
./tools/check-path-shader.ps1 # explicit headless GPU pipeline check; no window/presentation
./tools/check-typography.ps1 # actual fonts/rich paint/line options/underlines; no window/GPU device
./tools/check-text-system.ps1 # retained typed font/glyph metrics/cache and source lifetimes; no window/GPU
./tools/check-font-fallbacks.ps1 # ordered native named/bundled fallback, checked lifetimes; no window/GPU
./tools/check-color-text.ps1 # actual native COLR/cache/Frame/failure and 106 SDK facts; no window/GPU
./tools/check-color-pixels.ps1 # explicit offscreen ordered color-layer comparisons; no presentation
./tools/check-renderer-pixels.ps1 # explicit offscreen GPU drawing/readback against CPU expectations
./tools/check-renderer-pixels.ps1 -Unchecked # same pixels and runtime guards in optimized unchecked build
```

Requires Visual Studio C++ x64 build tools, pinned Windows SDK 10.0.26100.0 and
an already-installed x64 MSVC Rust toolchain for the layout dependency.
Toolchain and GPU
binaries stay under `.local`; build output stays under `build`. Application
startup does not fetch dependencies or contact services. Python 3 and the Visual
Studio LLVM component are needed to regenerate/check the committed raw bindings:

```powershell
python tools/bindings/wgpu.py          # regenerate from pinned local headers
python tools/bindings/wgpu.py --check  # detect generated-source drift
python tools/bindings/dwrite.py --check # verify pinned SDK method slots
python tools/bindings/wic.py --check    # verify pinned image codec ABI facts
python tools/fixtures/images.py --check # verify original image fixtures/sample
python tools/bindings/unicode.py --check # verify pinned Unicode tables/fixtures
```

Read [API design](docs/api-design.md), [SPEC.md](SPEC.md) and [ROADMAP.md](ROADMAP.md).
The accepted Windows-core-first plan and its first pinned API audit are in
[API audit](docs/api-audit.md). T86 adds a production typed C3 layout engine with
explicit leases, checked node identities and a private Taffy 0.15.0 backend in
the Windows build. Real headless flex/grid/intrinsic/measured geometry, root
fill and ownership/failure checks are in [T86 validation](docs/validation-t86.md).
T87 adds the pinned layout fields, copied Element style translation and
authored/measurement/absolute-edge device-pixel rules; see
[layout styles](docs/layout-style.md) and [T87 validation](docs/validation-t87.md).
T88 makes Taffy the default element-frame layout for text/images, mixed-content
containers, virtual-list viewports/rows and natural-width samples, preserving
staged input/scene publication. See [T88 validation](docs/validation-t88.md).
Frames currently use 1x logical coordinates; live DPI/render qualification remains.
T89 adds [typed custom leaf callbacks](docs/custom-elements.md) with owned phase
state, checked scope expiry and frame-fault cleanup. See [T89 evidence](docs/validation-t89.md).
T90 adds [consumed components and typed entity-backed views](docs/composition.md),
with scoped subtree construction, explicit leases and model/type identity boundaries.
See [T90 evidence](docs/validation-t90.md).
T91 adds [dynamic AnyView/AnyWeakView](docs/any-views.md), checked type conversion
and separate weak metadata ownership that never retains a model. See
[T91 evidence](docs/validation-t91.md).
T92 adds [prepared dynamic elements](docs/dynamic-elements.md) and custom child
graphs. T93 adds [retained window identities/dependencies](docs/windows.md).
T94 connects them to a [desktop Host](docs/desktop-windows.md) with private
per-window renderer ownership and a compiled two-window example. Fake transport
and CPU scene checks pass; live native multi-window/GPU review remains pending.
Normal builds use the locked dependency offline;
application startup does not fetch it. The experimental frontends still run
separately through `./tools/check-taffy.ps1` or `-Unchecked` against the same
kernel. Their original measurement boundary is recorded in
[T85 validation](docs/validation-t85.md).
See [project architecture](docs/architecture.md) for source groups, platform
contracts and adding a backend. Builds select sources from `config/targets.json`;
the counter lives in `examples/counter`, and tests have a separate executable.
Output is under `build/windows-x64/`. macOS/Linux targets reject explicitly until
their adapters are implemented and executed.
The reorganization's checks are recorded in [T13 validation](docs/validation-t13.md).
Executed checks are recorded in [validation](docs/validation.md); the incremental
upstream mapping is in [port boundaries](docs/port-map.md).
C3 has no implicit destructors or assignment hooks. Ownership is explicit and
checked through a registry; normal assignment aliases a lease. The registry must
remain address-stable, on the UI thread, and outlive all handles.

The current slice includes typed entities, checked contexts, weak observers,
keyed elements, ordered input, keyboard focus, shared clipping and nested scrolling.
Wheel
over the row list to scroll it, or over the surrounding panel to scroll the outer
container. Tab/Shift+Tab moves focus; Enter/Space activates the focused control.
Button identity/local counts survive swapping order. See
[API design](docs/api-design.md#element-descriptions-and-frame-phases),
[T7 validation](docs/validation-t7.md), [T8 validation](docs/validation-t8.md) and
[T9 validation](docs/validation-t9.md) and [T10 validation](docs/validation-t10.md).

The demo also contains an editable text field: click or Tab to focus, type, drag
to select, and use Ctrl+A/C/X/V/Z/Y. Its model, shaping geometry and component behavior
have headless regression coverage; basic live typing/selection/undo review has
also run. Broader input qualification remains pending. See
[T14](docs/validation-t14.md), [T15](docs/validation-t15.md),
[T16](docs/validation-t16.md), [T17](docs/validation-t17.md) and
[T18](docs/validation-t18.md). Clipboard checks use simulated services; real
clipboard interaction has not been exercised.
Logical editing now uses Unicode 17 extended grapheme clusters; all 766 official
boundary conformance cases pass. See [T19 validation](docs/validation-t19.md).
Typed app globals now provide checked value scopes and explicit service ownership
with deferred weak observation and reverse teardown. The demo stores its theme
there. See [T51 validation](docs/validation-t51.md).
Typed emitted events now carry distinct copied or explicitly owned payloads,
with weak subscribers, checked delivery views and ordered app effects. The demo
also counts counter events. Headless evidence is in [T52](docs/validation-t52.md).
Entities can now own declared resources through explicit adoption, scoped cloning
and state transfer. The demo image uses this lifecycle. Checked/unchecked
ownership evidence is in [T53](docs/validation-t53.md).
Typed reservations now establish identity before construction, with explicit
insertion/cancellation and checked builder scopes. See [T54](docs/validation-t54.md).
Typed deferred app/entity callbacks now support explicit capture ownership,
cancellation and checked delivery scopes. See [T55](docs/validation-t55.md).
Typed deadline/delay callbacks, waiting timer reset/cancel and native wait
composition now have headless checks. See [T56](docs/validation-t56.md); live
wakeup review and full task/future executors remain open.
Cooperative foreground tasks now provide checked poll state, explicit result
ownership and timer/dependency wakeups. See [T57](docs/validation-t57.md);
background CPU jobs now provide checked result handoff and joined cancellation.
See [T58](docs/validation-t58.md). Resumable background futures and checked weak
cross-thread wakes now have headless evidence in [T59](docs/validation-t59.md).
Independent background timers now have real/injected-clock headless checks in
[T60](docs/validation-t60.md). Weighted background priorities now have headless
dispatch/lifetime evidence in [T61](docs/validation-t61.md). Dedicated worker
sessions now have native affinity/ownership evidence in [T62](docs/validation-t62.md).
Managed worker-created session-local resources now have initializer/scope/
teardown evidence in [T63](docs/validation-t63.md). Delayed task rendezvous now
has cross-thread producer, result-forwarding and cancellation/detach evidence in
[T64](docs/validation-t64.md). Realtime/audio behavior and full scheduler parity
remain open.
Reversed rows/columns and signed vertical scroll ranges now have geometry,
input-order and rollback evidence in [T65](docs/validation-t65.md). Reversed
wrap-line direction, physical/flex-relative cross alignment and explicit no-wrap
now have headless evidence in [T66](docs/validation-t66.md). Wrapped-line edge/
center/stretch and spacing distribution now have evidence in
[T67](docs/validation-t67.md). Signed pixel/percentage and auto margin edges now
have sizing, placement, scroll/input and rollback evidence in
[T68](docs/validation-t68.md). Independent two-axis scrolling and Windows
horizontal-wheel transport now have nested routing, rendering/input geometry and
headless native evidence in [T69](docs/validation-t69.md). Owned scroll handles
now support queued prebind offsets/item requests and nested keyed reveal with
transactional lifetime/geometry evidence in [T70](docs/validation-t70.md). Local
visible-item/edge queries and logical anchor restoration now have both-axis
headless evidence in [T71](docs/validation-t71.md).
Fixed-height uniform lists now construct only visible/overscan rows, with full
logical index scrolling, flipped order, nested lists and transactional rollback.
Million-row and large-offset geometry checks are recorded in
[T72](docs/validation-t72.md). Representative row measurement now supports
responsive sizing through a shared sample/visible builder, with isolated layout
and rollback evidence in [T73](docs/validation-t73.md). Fit-list and unconstrained
natural-width modes now support horizontal scrolling, wide row queries and nested
reveal/input routing, with headless evidence in [T74](docs/validation-t74.md).
Uniform lists now expose upstream-default Auto and explicit Infer sizing, with
content caps, style precedence and responsive sample reconciliation checked in
[T75](docs/validation-t75.md). Content-sized callers select Infer explicitly.
Keyed list decorations now build from resolved visible-range context, with clipped
element overlays, nested lists and stable incremental frame IDs checked in
[T76](docs/validation-t76.md). Vertical-only uniform scroll strategies now support
strict/non-strict alignment and row offsets, with request/rollback evidence in
[T77](docs/validation-t77.md). Flipped lists now start at the logical beginning
and reflect the viewport on direction changes using committed layout history,
with identity/focus, rebinding and rollback evidence in
[T78](docs/validation-t78.md). Variable-height lists now have an owned measurement
index with cached heights, hints and stable insert/remove identities checked in
[T79](docs/validation-t79.md). Known or hinted variable-height models now render
cached or freshly measured visible rows, with logical anchoring through edits,
two-axis scrolling and commit-only cache feedback checked in
[T80](docs/validation-t80.md). Unknown rows now support lazy viewport/target/end
discovery or explicit all-item measurement, with estimated extent metadata and
rollback checks in [T81](docs/validation-t81.md). Scoped measurement readiness now
keeps unfinished sizes as retryable hints, and ALL mode reuses completed offscreen
measurements, checked in [T82](docs/validation-t82.md). Pending logical anchors now
survive unfinished/zero-size rows and end requests settle when ready, with live
input overrides checked in [T83](docs/validation-t83.md). Follow-tail and the full
list facade remain.
Contextual shortcuts now route through committed element scopes: Ctrl+I adds,
F5 resets outside the editor and swaps button order while editing. See
[T26 action routing](docs/validation-t26.md) and [T27 bindings](docs/validation-t27.md).
Composition now has owned Windows packets and provisional field presentation,
cancellation and one-step finalization/undo. Typed caret/target settings now
connect native candidate positioning and context association; real IME/language
review remains pending. See [T20](docs/validation-t20.md),
[T21](docs/validation-t21.md), [T22](docs/validation-t22.md) and
[T23 validation](docs/validation-t23.md).

Rows and columns support measured content, pixel/percentage sizes, min/max bounds,
weighted grow/shrink, wrapping, responsive intrinsic propagation, alignment and
relative/absolute edge anchors. See [T30–T31](docs/validation-t31.md) and
[T33 positioning](docs/validation-t33.md).

Drawing includes uniform rounded fills/inward borders and copied RGBA images
with contain/cover/stretch. QOI byte decoding is shared; bounded PNG/JPEG decoding
uses private Windows WIC interfaces. See [T32](docs/validation-t32.md),
[T34 images](docs/validation-t34.md), [T35](docs/validation-t35.md) and
[T36 codecs](docs/validation-t36.md). SVG, providers, paging and richer masks/color
management remain open.

Windows text uses DirectWrite shaping and a grayscale GPU atlas. Selected
[COLR color text](docs/color-glyphs.md) composes ordered palette/current-foreground
coverage planes through that same atlas, with copied static/rich paragraph
options and checked cache handles. Bitmap emoji and full raster policy remain. See
[T12 validation](docs/validation-t12.md) for the initial verified scope.
The latest live text/widget and color review is recorded in
[T22](docs/validation-t22.md) and [T24 validation](docs/validation-t24.md).
Packed UI colors are sRGB; shared floating colors and GPU blending are linear.

The framework includes bounded responsive static/rich text, measured layout,
keyed custom elements and virtual lists. Full context/Window/Style surfaces and
broad qualification remain. GPU descriptors, device setup,
pipelines, frame submission and cleanup now run in C3 through generated bindings.
The native C adapter handles only Win32 windows/input; generated C verification
code independently checks ABI layouts/defaults. This is a renderer-sized wgpu
subset, not a complete C3 wgpu binding or GPUI-compatible port. Broader editing,
IME, full keyboard/input, accessibility and macOS/Linux
adapters remain
follow-up work. See [T4 validation](docs/validation-t4.md) and
[third-party notices](docs/third-party-notices.md).

References: [GPUI](https://gpui.rs/),
[wgpu-native](https://github.com/gfx-rs/wgpu-native),
[GPUI Kit](https://github.com/longbridge/gpui-kit),
[C3](https://c3-lang.org/). The C3 APIs adapt selected pinned GPUI behavior.
The private Taffy kernel references GPUI's layout-conversion patterns; upstream
attribution and notices are retained in [third-party notices](docs/third-party-notices.md).
Keep upstream source attribution when implementation portions are adapted.

Primary-font resolution now supports an ordered copied stack, explicit source/
policy pins and distinct direct/missing/resolved caches. See
[TextSystem](docs/text-system.md). Family aliases and wider retained line/provider
services remain; GPUI core planning progress remains 52% overall / 58% Windows.

Exact GPUI family aliases and the read-only Windows UI-font snapshot now share
one native conversion path across selection, metrics, font ranges and fallback
mappings. Logical selectors keep their C3 ownership identities. See
[aliases](docs/text-system.md#family-aliases-and-windows-ui-font).

For repeat headless runtime checks, `./tools/check-runtime.ps1` (also
`-Unchecked`) runs the complete manifest test entry with separate build outputs.
Tooling/compiler-rejection checks remain in `./tools/check.ps1 -Headless`;
interactive platform and GPU smoke checks remain separate.

[Retained text lines](docs/retained-lines.md) now provide explicit independent
owners for original native layouts, typed font-ID runs and copied geometry/wrap
queries. Lines survive font-ID clear; service close rejects outstanding owners.
Frame cache/painting and wider text services remain open.

[LineCache](docs/line-cache.md) adds explicit current/previous-frame unwrapped
layout reuse and checked layout indices. Returned line owners remain independent
of cache retirement; wrapped cache and retained-line paint integration remain.

[WrappedLine](docs/wrapped-lines.md) now independently owns original shaping and
a checked copied row plan. Width/clamp changes preserve ligatures, and intrinsic
width/size follow the selected source rules. Wrapped cache and painting follow.

Wrapped entries now join [LineCache](docs/line-cache.md), with clamp-aware keys,
dual usage indices and staged publication of both original and wrapped layouts.
Independent returned owners survive cache retirement. Full row/paint and wider
text services remain.

[FontSet](docs/font-sets.md) now combines explicitly owned font files and provides
read-only installed-family collections. Matching regular/bold styles, fallback
and retained layouts share checked source identity; no font installation occurs.

[Configured text providers](docs/font-provider.md) now route unsourced names
through an explicitly owned collection. Staged replacement advances font epochs
while existing retained lines and immutable fallback policies remain usable.

[Font additions](docs/font-loading.md) now accept copied byte fonts or existing
file owners, preserve prior styles/families and publish the whole batch atomically.

[Available font families](docs/font-names.md) now return sorted unique copied
snapshots that remain readable after font changes and text-service closure.

[Retained text painting](docs/retained-text-paint.md) now sends original line and
wrapper layouts into the monochrome atlas without shaping them again.

[Wrapped geometry](docs/wrapped-geometry.md) now reuses original native carets,
hits and selections, with explicit line-break affinity and stored row alignment.
