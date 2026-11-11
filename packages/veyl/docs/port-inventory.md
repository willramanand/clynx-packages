# GPUI core port inventory

Reference scope: GPUI at `f0d896f2c18a543335eb155f729d36b624695591`
and GPUI Kit at `0a2a64339c1821e9914e4c19603c0e543f618f7d`.
The machine-readable [source inventory](upstream-inventory.json) records Git
blob identities, 46 GPUI root module declarations and 70 public Kit component
modules. These are module counts, **not feature counts**. Conditional modules,
private modules and facade reexports make an exported-symbol count different
again. No module is claimed fully ported from its name or the checks below.

T84 adds the first [API audit slice](api-audit.md) and its
[contract ledger](api-audit.json): root reexports plus selected context,
Element/View and layout contracts. It identifies missing behavior and records an
isolated exact Taffy 0.15.0 dependency proof. Transitive public APIs still need
further enumeration; no audited full-port percentage is available. The separate
[planning estimate](port-progress.md) uses a fixed weighted capability checklist. T85 adds
shared typed measurement values and dynamic C3 measured-leaf callback evidence
through that bridge. Full production style/text/frame integration remains open.
T86 promotes the kernel into the Windows build behind a checked C3 engine with
explicit leases, scoped node identities, copied styles, root auto fill and
transactional relative/absolute bounds. Its native flex/grid/measured geometry is
executed; the existing element-frame path still uses its previous layout engine.
Broader style/DPI/text/list integration remains, so this does not complete the
layout families below.
T87 adds the pinned layout-field surface and device-space rounding pipeline to
that engine, with copied Element translation and signed available-space support.
Native geometry checks cover richer sizing, margins/insets, wrapping/alignment,
grid placement and selected fractional scales. The element-frame switch and
text/image/list integration remain; these checks are not full CSS/style API or
actual monitor/GPU qualification.
T88 switches default element frames to that engine at 1x, including staged
text/image measurement, mixed-content layout and virtual-list viewports/rows and
natural samples. The old solver/fake layout backend are removed. Commit-only
scene/input/model publication and reverse resource cleanup have focused evidence.
T89 adds typed custom leaf callbacks with explicit phase-state ownership, native
measurement and scoped clipped painting. T92 extends its custom phase contract to scoped child graphs; window DPI, broad
style API and qualification remain.
T90 adds eager consumed components and typed entity-backed views with scoped
subtree builders and exact type/entity namespace identity. T91 adds dynamic
AnyView/AnyWeakView, checked downcasts and independent weak metadata lifetime.
T92 adds prepared AnyElement collections, typed payload scopes and one-shot
attachment. T93 adds retained shared window identities, typed root access and
committed entity/global read invalidation. T94 connects native Host ownership and
routing with fake-transport execution and a compiled two-window example. Live
multi-window/GPU, manual element phase/root APIs and per-view caches remain.

Kit module counts remain historical reference, not part of the current GPUI core
completion denominator. See [product direction](product-direction.md).

The earlier 12-area estimate describes work streams. A full port contains many
more behaviors within them. This checklist makes those behaviors explicit;
splitting a row later does not mean the scope increased. C3 ownership and API
syntax intentionally differ from Rust. A working slice is not full compatibility.

## Core behavior checklist

`Partial` means a scoped C3 implementation has executed focused checks, with
remaining behavior stated here. `Missing` means no implementation claim.
`Unqualified` means a working adapter exists but the stated real-world check
has not run. The validation reports contain the actual evidence.

| Behavior family | State and remaining work |
|---|---|
| Entity/context/weak ownership | Partial: checked explicit leases, value/resource scopes, owned state lifecycle, reservation/cancel/insert with checked construction identity scopes, weak self references and copied final-release watches checked headlessly; broader construction/app/async contexts remain |
| Notifications/subscriptions/events | Partial: coalesced weak observations, distinct copied/adopted typed events, checked payload views, explicit discard and registration-order weak delivery through shared FIFO effects checked headlessly; window-bound callbacks, broader subscriptions and executor/deferred activation parity remain |
| App globals and services | Partial: typed per-app storage, checked read/update, coalesced weak observers, explicit service adopt/clone/take/erase and reverse teardown checked headlessly; concrete native services, richer contexts and upstream deferred subscription activation parity remain |
| Dependency invalidation | Partial: committed entity/global-to-window reads drive demand invalidation (T93); per-view retained subtree caches remain |
| Views and custom elements | Partial: built-in descriptions and typed custom leaf request/measure/prepaint/paint with owned phase states; eager consumed components and typed entity-backed views now compose subtrees; dynamic AnyView now has checked ownership/weak/downcast evidence; custom child graphs and prepared AnyElement now compose mixed subtrees; shared window dependencies have CPU evidence; manual element phase/root APIs, live multi-window qualification and per-view caches remain |
| Element identity and phases | Partial: keyed paths and atomic built-in/custom-leaf frames, checked callback scope expiry and fault cleanup; broader dynamic element/window facade remains |
| Flex layout | Partial: row/column bases, bounds, grow/shrink, wrap, bounded intrinsic propagation, per-item cross alignment, align/justify and reversed main-axis/line placement, physical/flex-relative cross alignment and explicit no-wrap, wrapped-line edge/center/stretch/spacing distribution and signed two-axis scroll ranges; RTL and wider flex sizing remain |
| Other layout/style | Partial: relative/absolute edge insets plus physical signed pixel/percentage/auto margins integrated with intrinsic/flex/wrap/scroll geometry; grid, writing modes, broader containing blocks/stacking, richer sizing and style inheritance/refinement remain |
| Clipping and scrolling | Partial: rectangular masks, independent signed two-axis offsets/ranges and componentwise nested residuals, owned prebind scroll handles/queued offsets and nested keyed reveal, private Windows fractional vertical/horizontal wheel conversion checked headlessly; local edge/visible/logical item queries and queued anchor restore checked headlessly; richer list modes/scrollbars, touch/precision gesture policy, axis latching/momentum and live wheel qualification remain |
| Focus | Partial: keyed controls/fields, Tab and activation; focus scopes/traps, programmatic broader focus and accessibility integration remain |
| Pointer/gestures | Partial: primary clicks/drag selection; hover callbacks, secondary/middle buttons, gestures, drag/drop and cursors remain |
| Keys/actions | Partial: named keys, contextual commands/capture-bubble, native/tree deadline chords, ordered copied literal replay and native key preview/decision protocol; printable replay/admission has focused headless evidence, live integration review pending; named predicate/tree integration has focused headless checks; layered runtime unconditional-depth/source/disabled precedence + unhandled replay checked headlessly; inspection/structural coverage and current shortcut labels checked headlessly; logical parsing/named conversion and Windows OEM/numpad mapping checked headlessly; keyboard snapshots, logical registration/tree/evidence routes, normalized inspection and layout retirement T49 checked headlessly with read-only host capture; live layout changes/IME profiles/friendly names remain; standalone modifier snapshots/recognition and needed-timeout policy T50 checked headlessly; checked owner pause/resume + final-release timestamp handling checked headlessly; raw listener/observer callbacks and broader layout behavior remain |
| Text shaping/fonts | Partial: DirectWrite single lines/fallback/grayscale, copied installed primary family/weight/slant/stretch selectors with face-aware atlas and editable geometry (T96), immutable bundled font bytes/providers, family enumeration and checked borrowed source identity (T97), copied font/glyph metrics and baseline helpers (T98); multi-file packs, wrapping, rich runs/features and other OS backends remain |
| Editing/selection/history | Partial: bounded single-line grapheme model/geometry; words, visual bidi, multiline and broader history remain |
| IME | Unqualified: IMM composition/candidate adapter; actual language/IME review, TSF and richer clauses/reconversion remain |
| Clipboard | Unqualified: strict Unicode adapter with fake-service/OS checks; actual cross-application text interoperability remains |
| Colors and quads | Partial: linear colors/sRGB, uniform rounded fills/inward borders and two-stop sRGB/Oklab gradients for scenes/elements/custom paint (T99), outer/inset shadows with copied frame lists (T100), per-corner fills/gradients/shadows, solid/dashed asymmetric borders and rounded image/focus masks (T101/T102); full Style/refinement/layout integration, gradient paths/patterns, arbitrary masks and richer opacity/blending remain |
| Images/SVG/assets | Partial: typed RGBA lifecycle/frame atlas/paint, contain/cover/stretch, QOI and selected Windows PNG/JPEG decode; profiles/animation/paging, providers, cross-frame caches and SVG remain |
| Paths/canvas/surfaces | Partial: T95 checked path builder, pinned Lyon fill/stroke/curves/transforms, immutable meshes and clipped scene/custom painting; CPU geometry/coverage and headless GPU pipeline pass; edge antialiasing, SVG arcs/dashes, full canvas and platform surfaces remain |
| Lists and virtualization | Partial: uniform lists construct bounded visible/overscan rows after layout, with explicit or representative measured heights, Auto/Infer sizing and bounded responsive reconciliation, fit-list/unconstrained natural width and horizontal scrolling, flipped startup/viewport reflection with committed history, full-count index/anchor queries, vertical strict/non-strict scroll strategies with row offsets, keyed viewport-local element decorations, nested lists and rebased large coordinates checked headlessly; variable-height measurement index plus cached/measured/lazily discovered viewport/target/end rows, explicit all-item measurement with completed offscreen cache reuse, scoped readiness/provisional hints, retained pending logical anchor/end settling and estimated geometry metadata, transactional feedback, stable splice/reset identities, logical anchors, full-model scroll/queries, Auto/Infer sizing and natural width checked headlessly; full Taffy sizing/facade parity, undiscovered-frontier physical input/endpoint policy, retained readiness facade, proportional anchors, bottom/follow-tail/offscreen focus behavior, anchored/deferred elements and container queries remain |
| Animation | Missing: frame scheduling, animation and spring values |
| Async/executors | Partial: typed deferred/timed callbacks, foreground tasks with owned results/dependencies, background CPU jobs/resumable future polls + independent deadline timers, weighted priorities and dedicated native sessions with managed thread-local resources, delayed task rendezvous with checked cross-thread producers, explicit input/result transfer, checked app-thread handoff, weak cross-thread wakes, completion signals and joined shutdown checked headlessly; realtime/device policy and richer task/scheduler/context APIs remain; new live/native message-loop wakeup review unrun |
| Windows/displays | Partial: typed retained window roots/identities, native desktop Host lifecycle and routing with fake-transport evidence; two-window example compiled; live multi-window, full options/close policy, displays/DPI/fullscreen remain |
| Native desktop integration | Missing: menus, prompts/dialogs, file/URL opening, drag/drop and application lifecycle services |
| Accessibility | Missing: native tree, roles/values/actions, focus and selection integration |
| Windows platform | Partial: native window/input/DirectWrite/wgpu surface; broader platform services and qualification remain |
| macOS platform | Missing: runtime/window/events/text/surface/native services; seam alone is not support |
| Linux platform | Missing: runtime/window/events/text/surface/native services, Wayland/X11 policy and execution |
| Test/inspection/profiling support | Partial: focused regression executables; reusable app UI test context, inspector and profiling remain |
| Packaging/qualification | Missing: release packaging, broad accessibility/IME/performance/platform qualification |

## Historical Kit coverage — outside current scope

No Kit component module is currently complete. T38 starts a scoped Button/theme
adaptation: copied light/dark/custom values, five label-button variants, four
sizes, controlled selection/disabled styles and core keyed interaction. The demo's
Add/Reset/Swap controls use it. Icons, loading, tooltips, richer variants, groups,
dropdowns, accessibility and upstream API compatibility remain. The editor still
demonstrates core primitives rather than a complete Kit Input port.
The 70 public component module names are recorded individually in the JSON.
This includes themes, common controls, menus/overlays, lists/tables/trees,
forms/settings, rich text/editors, charts/plots, docking and speech. Additional
public facade reexports include icons, calendar/date/time controls, virtual lists,
title bars and window borders. Kit Base, assets, native menus and facade lifecycle
remain historical reference. Only concrete framework/POC needs justify selected
reuse; no complete Kit port is part of the current objective.

## Execution order

Continue the core foundation: remaining layout/style; richer drawing/assets;
keyboard/text correlation and remaining editor behavior; custom element/view
contracts; resources/async/dependency invalidation; window/native services.
Do not grow the Kit catalog by default. Reuse a specific behavior only when a
framework or VeryaOS/Vortex proof requirement justifies it. Add core
keyboard/focus/accessibility behavior as each capability arrives.
Implement each platform through the existing private adapters and execute it on
that OS before claiming support. Broader qualification remains explicitly
deferred under AGENTS.md until useful behavior exists.

Inventory sources were read through the GitHub connector at the pinned commits:
[GPUI root](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/gpui.rs),
[GPUI elements](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/elements/mod.rs),
[Kit facade](https://github.com/longbridge/gpui-kit/blob/0a2a64339c1821e9914e4c19603c0e543f618f7d/crates/kit/src/lib.rs),
[Kit components](https://github.com/longbridge/gpui-kit/blob/0a2a64339c1821e9914e4c19603c0e543f618f7d/crates/component/src/lib.rs).
This is a planning inventory, not a line-by-line upstream API audit. No upstream
implementation text is incorporated here.
