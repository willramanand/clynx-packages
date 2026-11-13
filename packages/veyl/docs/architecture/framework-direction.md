# Framework direction: native markup + C ABI (no JavaScript)

Decision record, user 2026-11-13. Supersedes the Svelte authoring, optional QuickJS and script sections of
[framework-contract-draft.md](../framework-contract-draft.md) and the Svelte/QuickJS paragraph of
[product-direction.md](../product-direction.md). The rest of the contract draft (ABI negotiation, ownership, store,
transactions, bundle/VM validation, keyed patches, reload, first-slice tests, budgets) stays the working base.

## Goals

- Native performance, lightweight, cross-platform (Windows first; platform seams kept).
- Language agnostic: engine reached only through a versioned C ABI. App authors never write C3 unless C3 is their
  host language.
- Web-like DX without JavaScript: markup, styles, components, hot reload, inspector, error overlay, LSP.

## Decisions

| # | Decision |
|---|---|
| F1 | No JavaScript and no general script engine. QuickJS removed from the plan. |
| F2 | Authoring = Razor-flavored markup files: HTML-like tags, `@prop`/`@event`/`@slot` declarations, `@if`/`@else`, keyed `@foreach`, `@bind`, `on:event`, interpolation `@expr`. |
| F3 | Expressions = small typed native language evaluated by the engine: literals, field access, arithmetic, comparison, short-circuit logic, ternary, string format/concat, small deterministic builtin table. No user functions, no loops beyond `@foreach` over models, no mutation, no host calls in bindings. Anything more → host callback or host-set computed property. |
| F4 | App logic = host-language code-behind. Only property changes, list-model edits and events cross the ABI; no per-frame FFI calls. |
| F5 | Reactivity resolved at compile time: static dependency graph per binding; a property change re-evaluates only dependent bindings (contract draft "Store, dependencies and retained patches"). |
| F6 | Two execution modes, one semantics: dev = validated bytecode bundle interpreted by engine (hot reload, state kept when slot names/types match); release = same bundle. AOT lowering only if profiling shows VM cost matters (QML precedent: AOT paid off in startup, not frame rate); bytecode stays the reference and AOT must pass the same tests. |
| F7 | Per-component typed bindings generated from the component interface (props, events, slots, models). First hosts: **C++** and **C3** (user's design-system apps). C header is the ground truth; C++ = generated header-only RAII wrappers (move-only handles, `std::string_view` in, callable trampolines with userdata); C3 = generated module over the C ABI (typed handles, slices, optionals, explicit release) — not engine internals, so C3 hosts prove the ABI. C# and others later, same generator. |
| F8 | Styling = component-scoped CSS subset + utility classes. Both compile to the same typed native style tables. CSS subset: classes, compound classes, bounded descendant selectors, hover/active/focus/focus-visible/disabled variants, deterministic source order, no `!important`. Typed design tokens (color, length, font, material, motion) are first-class and theme-swappable, so Lumen and Ember & Ash stay distinct design systems over one engine. Utility classes are a built-in shorthand vocabulary (spacing, flex/grid, typography, color via tokens), resolved at compile time. Publish a CSS support table; unsupported selectors/properties are compile errors. |
| F9 | Lists cross the ABI as models with keyed diff edits (insert/remove/move/update ranges), virtualized rows pulled lazily; never whole-list copies per change. |
| F10 | Engine stays C3 over the GPUI port; GPUI core work continues unchanged. |
| F11 | Behavior sharing: engine ships a small set of native behavior primitives usable from markup in every host language — text input/editor, scroll area, virtual list, popover/overlay, focus trap/scope, drag source/target, tooltip. Third-party components with behavior ship as plugins over the same C ABI (plugin = metadata + native implementation registered under a qualified name), so no host-language community has to rebuild widgets. No styled widget catalog (design systems own appearance). |
| F12 | Two-way binding rules (`@bind`): engine owns the edit buffer during interaction; host writes during an active edit or IME composition are queued and applied after commit/blur (or rejected with a diagnostic, per binding policy); engine never re-emits a change event for a value the host just set (echo suppression by revision); caret/selection preserved when the committed value is unchanged. Spec'd in FW-B, tested in FW-F. |
| F13 | Slot kinds fixed at compile time: `state` (host or inline handler writes), `prop` (parent supplies), `derived` (bound, read-only). Writing a derived slot = compile error or `READ_ONLY` ABI status; never a silent binding break (Slint/QML lesson, `docs/research/framework-precedents.md`). |
| F15 | Same look everywhere (user 2026-11-13): engine draws every control itself through wgpu; no platform widgets, no per-OS default style. Fonts bundled with the app; system font fallback off by default. Platform-native only where the OS requires it or users expect it: IME, accessibility, file dialogs, notifications, clipboard/drag data; native menu bar opt-in. Custom window chrome available on every OS. Text: Chromium model (see Risks). Cross-platform golden-image tests once a second OS exists. |
| F14 | ABI is generic and component-agnostic (mount, set/get slot, events, batches, list models). Compiler emits per-component metadata JSON + schema hash; generators build typed veneers from it. Mount/reload pass the schema hash; mismatch → `SCHEMA_MISMATCH` naming the slot, never a crash. |

## Example

```
@component Counter
@prop int count = 0
@prop model<Item> items
@event clicked()

<column class="gap-2 p-4">
  <text class="title">Count: @count</text>
  @if (count > 10) { <text class="warn">Big</text> }
  @foreach (item in items key item.id) { <row>@item.name</row> }
  <button on:click="clicked">Add</button>
</column>
```

```cpp
auto c = ui::Counter::create(app);          // generated C++ wrapper
c.on_clicked([&] { c.set_count(c.count() + 1); });
```

```c3
Counter c = counter::create(app)!;          // generated C3 module over the C ABI
c.on_clicked(&on_clicked, ctx);
c.set_count(5);
defer c.release();
```

## Toolchain (DX)

- `ui` CLI: new project scaffold, build, dev server with hot reload, binding generation.
- Compiler: parse → type check against component interfaces + token tables → dependency graph → bytecode bundle +
  generated bindings + source maps. Diagnostics with source ranges.
- Dev runtime: error overlay in-window, inspector (tree, styles, layout boxes, binding evaluation counters), reload
  without host restart.
- LSP for markup (completion from component interfaces and tokens, go-to-definition, diagnostics).

## Roadmap slots (framework milestone, after Windows gate)

1. FW-A ABI design doc (handles, ownership, threading, strings/slices, callbacks, errors, versioning, list models).
   Security review. Inputs: contract draft §C ABI + precedent research (Slint, QML, XAML/Blazor, Sciter, cimgui).
2. FW-B markup + expression language spec, CSS subset/utility table, token schema.
3. FW-C compiler front end (parse, type check, dependency graph) + bytecode bundle writer.
4. FW-D engine runtime: bundle validation, VM, store, keyed patches over GPUI elements.
5. FW-E C header + generated C3 module + generated C++ wrappers.
6. FW-F vertical slice: counter, `@bind` text input (F12 rules incl. IME composition), conditional, 10k-row
   host-pulled virtual keyed list, theme-token switch, one plugin-registered behavior (F11); driven from C3 and from
   C++. Dev tooling in the slice: compiler diagnostics with source ranges, in-window error overlay, minimal LSP
   (diagnostics + completion from component interfaces/tokens). Gates: binding-evaluation counters prove
   dependent-only updates; FFI crossings per scroll frame; startup, private/working-set/GPU memory and idle wake
   budgets measured and gate-blocking.
7. FW-G dev loop: hot reload, inspector (tree, styles, layout boxes, binding counters), CLI scaffold, LSP go-to-def.
8. FW-H AOT lowering — only if FW-F/FW-G profiling shows VM cost; same tests.
9. FW-I design proofs: Lumen and Ember & Ash screens on their own tokens/fonts/assets.

## Risks

- Expression language growth → F3 limits are a spec rule; additions need a decision entry.
- ABI cost on lists → F9 model/diff API designed and measured in the slice, not later.
- Per-language generators → keep generators thin over one interface description.
- Memory: engine idle footprint is the dominant cost (fonts, atlas, swapchain); slice budgets are blocking.
- F15 text = Chromium model, Electron-level sameness (user 2026-11-13): identical shaping, positions and line breaks
  on every OS; glyph rasterization stays native per OS (looks native-crisp, not pixel-identical). Stack: HarfBuzz-class
  shaper on every OS (replaces DirectWrite shaping on Windows), ICU line breaking (already portable:
  `native/text` `icu_segmenter`, `src/text/linebreak.c3`), bundled fonts + engine-owned fallback chain, native
  rasterizer per OS (DirectWrite / CoreText / FreeType) into the existing atlas. Design doc `text-stack.md` and the
  Windows shaping swap land before second-OS work; swap proves the portable path on Windows first.
- New language = tooling burden; diagnostics/LSP/overlay land with the slice, not after.
- Hot reload covers markup only; host code-behind changes need a rebuild (documented, as in Blazor).
- Overlap with Slint: differentiators = stable public C ABI, GPUI text/rendering, design-system fidelity
  (materials, backdrop blur, distinct token sets), owned stack. Decide our runtime/compiler license early.
