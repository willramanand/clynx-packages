# Product direction: a native UI framework

Recorded 2026-11-10; priority updated by the user on 2026-11-12. Finish a
feature-complete Windows GPUI core prototype, then grow it into the fast,
lightweight framework described in the
[supplied design](reference/native-ui-framework-design.md). Complete the first
Windows framework vertical slice before pursuing other OS parity. Preserve
platform interfaces and the eventual cross-platform backlog throughout.
Scope is the core engine only, without a separate component catalog or reuse.
The [Windows completion and framework pivot gate](windows-framework-gate.md)
defines that sequence; a global upstream API audit is not a substitute for a
working prototype or a reason to postpone the product layers indefinitely.

The first major proofs are VeryaOS/Lumen and Vortex/Ember & Ash. They must remain
distinct design systems implemented over shared rendering, layout, input and
state capabilities. Framework defaults must not dictate either application's
appearance. Helios remains a read-only launcher reference; this direction does
not authorize changing or migrating that repository or contacting its services.

## Target architecture

The supplied writeup calls for a C3 native engine, WebGPU renderer, platform/text
adapters and a versioned C API usable by any host language. **Revised 2026-11-13
(user): no JavaScript.** Razor-flavored markup components with a small native
expression language compile into binary bundles: schemas/slots, template
operations, expression bytecode and style/token tables; app logic lives in the host
language (first C++ and C3) behind generated typed bindings. See
[framework-direction.md](architecture/framework-direction.md).
An engine-owned typed store drives dirty bindings and stable keyed tree patches.
Host-native handlers/stores are registered by name.
Hot reload preserves state only where slot names/types remain compatible.

This is an architectural/behavioral GPUI port, with explicit C3 conventions and
documented differences. It is not a browser, DOM implementation, full CSS engine,
or promise to run existing Svelte components unchanged.

## Current decisions versus the draft

| Topic | Current implementation and decision |
|---|---|
| Layout | The draft proposes Clay initially. Checked Taffy is already integrated and tested for flex/grid/text/list geometry. Retain that working backend; do not restart layout solely to match the draft's earlier staging choice. Its public C3 value boundary permits later backend changes. |
| Entities and ownership | Generational identities already exist. Explicit leases/checks are original C3 lifetime machinery, not Rust borrow-checker emulation. Keep them while the port runs; expose simpler schema/slot/handle operations through the future C API. Any simplification must preserve runtime alias/expiry checks and be justified by measured footprint or application friction. |
| Styles | Native value structs already map to layout. The future bundle/style resolver should submit copied structs directly. Existing C3 chaining helpers can remain native convenience APIs, without becoming the bundle ABI or requiring JS. |
| Dependencies | Taffy/Lyon are private pinned native bridges at this stage; wgpu-native is reused. The engine/control layer remains C3. Dependency size, loading cost, licensing and portability must be measured before final framework packaging; current bridges do not establish an all-C3 dependency graph. |
| State and tree | Window-level dependency capture and stable IDs are present. Typed dynamic slots, native expression VM and retained node-level template patching are not implemented; whole-frame rebuilds must not be reported as incremental template updates. |
| Accessibility/RTL | The supplied draft defers full coverage for initial screens. Keep the full GPUI core backlog and future hooks; do not claim those capabilities passed or make an entire widget/a11y catalog a prerequisite for the first design proof. |

## Design-driven capability priorities

| Capability | VeryaOS/Lumen target | Vortex/Ember & Ash target | Current gap/action |
|---|---|---|---|
| Typography | Geist/Geist Mono, precise weights/line height/tracking, light/dark tokens | Bundled Manrope, Cormorant Garamond and Phosphor Fill glyphs; display/UI typography | Copied bundled font selectors/features, rich static spans, pixel line-height/tracking and bounded static wrapping/paragraph/truncation now execute. Licensed production font assets, full inherited TextStyle/fallback/axes, wrapped editing, color glyphs and matching portable text remain priorities. No silent font substitution advertised as fidelity. |
| Vector/asset drawing | 20px icons on 24px grid, 1.75px rounded strokes, scalable mark | Wordmark, icon font, layered artwork and masks | Continue the in-progress Lyon path API, then SVG/icon assets, gradients, shadows and richer clipping. |
| Materials | Opaque reading surfaces; Frost 24px blur/saturation 1.5; Clear Glass 36px/saturation 1.8; rim highlights | Layered dark panels and backdrop artwork/glass | First-class ordered backdrop sampling/blur/compositing is required. A preblurred bitmap is only a static fixture, not dynamic backdrop-blur parity. |
| Fall-back behavior | Solid glass tokens in Lite/Reduce transparency; no accidental transparency | Legible lower-cost materials without changing layout | Material policy and explicit capability/fallback reporting belong in the engine/theme boundary. |
| States and motion | Hover/pressed/focus/disabled, Halo running/focused/attention, reduced-motion cross-fade | Launcher ready/downloading/error/running/sign-in and dialogs, transitions | Add theme/state resolution and a demand-driven animation clock; respect user preferences and stop work when idle. |
| Windows | Custom chrome, focused rim, window controls, snap/display/DPI behavior | Custom launcher chrome and scaling | Multi-window Host is implemented with headless fake-transport evidence; native chrome/services/DPI and live qualification remain. |
| Reactive data | Shell/system/native-app state and keyed app lists | Download/status/progress and eventually HUD/inventory data | Native typed schemas/store, batching, keyed patches and expression VM; no JS requirement for per-frame host data. |
| Embedding | Shell/compositor/application surfaces | Launcher now, game-provided surfaces/device and HUD layers later | Separate engine scene work from window ownership. Current Host creates renderer/device ownership per window; shared or host-provided WebGPU devices/surfaces and in-engine composition remain future work, with full resource cost measured. |

Backdrop blur needs an ordered scene/render-pass operation that samples already
drawn content, with clipping, rounded masks, saturation/tint and solid fallback.
Do not force it into an ordinary independent quad or bake browser CSS semantics
into the renderer. Cache/downsample where measurement supports it, and preserve
correct stacking when backgrounds animate.

## Proof-of-concept acceptance

Preserve source fonts/tokens/assets and compare actual native output with the
reference compositions at declared DPI. Cover both design systems and light/dark,
material fallback, input/focus, motion preference, resize and state changes.
VeryaOS acceptance includes Shelf/Quick Settings/window surfaces; Vortex includes
the current launcher states and its typography/chrome/assets. Production auth,
download/update and OS services remain separate from local visual fixtures.

The supplied performance targets are goals: effectively idle UI, interaction CPU
well below 1 ms and a 144 Hz frame budget (about 6.94 ms) with game headroom.
Measure startup, loaded modules, total CPU/private/working-set/GPU memory, idle
wakes, and frame/interaction distributions on declared hardware. Include native
bridges, optional QuickJS and host costs; compare scripted and script-free cases.
No such target is established by current focused correctness checks.

## Reference provenance and limits

[sources.json](reference/sources.json) records SHA256 identities for the supplied
writeup/ZIP, selected preserved VeryaOS files and read-only launcher references.
VeryaOS's HTML/React/CSS files are reference artifacts, not runtime dependencies.
Its CSS imports fonts from Google Fonts; native proofs must use explicitly bundled
licensed assets, without adding an incidental runtime download. Palette contrast
claims in the source remain claims until checked in the actual native materials.

The reference has a control-size discrepancy: Shell.md says 32×28 window buttons,
while components/Window/README.md says 44×40. Resolve that against the applicable
board/component when implementing chrome; do not silently call one universal
pixel specification. Archived AGENTS instructions are not imported as project
instructions. The user's request and this repository's rules govern the work.
The ZIP describes a Linux-based desktop; that description is reference context,
not a mandate for the implementation language or kernel of the user's C3 OS.
