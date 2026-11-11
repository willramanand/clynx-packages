# Native UI Framework — Design Writeup

*Working title. Draft, 2026-11-10.*

## 1. Summary

A native, GPU-rendered UI framework with a Svelte-style authoring workflow.

- **Engine** written in C3, architecturally ported from GPUI (Zed's UI framework): WebGPU renderer, DirectWrite text, layout, input, a reactive store, and a small template interpreter. Exposed through a C API.
- **Components** are single files with markup, styles and a script, using Svelte-compatible syntax. A build-time compiler turns each one into a binary **bundle**.
- **Behavior** is JavaScript (QuickJS) by default. Native handlers and data (C3, C++, anything with a C ABI) plug in by name.
- **Hot paths never touch JS.** State lives in the engine, and markup expressions run as native bytecode. JS only runs inside event handlers and effects.

**First users:** Project Vortex (game UI, replacing the deprecated CEF/Svelte approach) and VeryaOS (shell, system UI, third-party apps).

## 2. Goals and non-goals

**Goals**

- Svelte-like authoring: one file per component, `$state`, `{#if}`, `{#each}`, `bind:`, `on:`, scoped styles.
- Native performance: no browser engine, no DOM, no per-frame JS.
- Hot reload of markup, styles and scripts without rebuilding the engine.
- Language-agnostic engine: the host can be C3, C++ or Rust, and only the C API matters.
- Design fidelity: a stylesheet plus design tokens can reproduce a design system exactly (Ember & Ash for Vortex, Fluent + glass for VeryaOS).
- A first-class backdrop blur primitive, needed for VeryaOS glass.

**Non-goals (for now)**

- Running existing Svelte/React components unchanged.
- A full CSS cascade, HTML, or web compatibility.
- Ahead-of-time native compilation of templates.
- Broad adoption outside Vortex and VeryaOS. This may happen later through the C API.
- Full accessibility, right-to-left text and a complete widget catalog. Add these when real screens need them.

## 3. Key decisions

| Decision | Choice | Why |
|---|---|---|
| Base to port | GPUI, not zgui | zgui's value lives in large Rust dependencies (Stylo, Vello, Parley, reactive_graph). GPUI is more self-contained, and its renderer is simple instanced primitives. |
| Port style | Architectural port, not line by line | Much of GPUI's structure exists to satisfy Rust's borrow checker and trait system. C3 can be simpler. |
| GPU API | WebGPU | Reuses Vortex experience. One backend across Windows and Linux. |
| Authoring | Svelte-syntax single-file components | Least visual noise. Familiar. Reuses existing tooling. |
| Behavior language | JavaScript (QuickJS) plus native handlers | JS for app logic, approachable for third-party VeryaOS apps and coding agents. Native code for anything hot. |
| Compile target | Binary bundles, not C3 source | Hot reload of everything, no per-language codegen, and a language-agnostic engine. |
| Compiler language | TypeScript, reusing `svelte/compiler`'s parser | Free parser, syntax highlighting and editor tooling. |

## 4. Architecture

```
 .svelte-style component files
            │  (build time: compiler, TypeScript)
            ▼
       Component bundles  ──────────────►  hot reload in dev
            │
 ┌──────────┴───────────────────────────────────────────┐
 │ Engine (C3)                                          │
 │                                                      │
 │  Bundle loader ─► Template interpreter ─► Elements   │
 │                        ▲                    │        │
 │  Reactive store ───────┘                    ▼        │
 │     ▲      ▲                     Style resolution    │
 │     │      │                            │            │
 │  QuickJS  Native handlers/stores        ▼            │
 │  (handlers, (C API, registered     Layout (Clay→own) │
 │   effects)   by host)                   │            │
 │                                         ▼            │
 │                         Prepaint / paint → Scene     │
 │                                         │            │
 │  Platform: Win32 windows, input, IME    ▼            │
 │  Text: DirectWrite, glyph atlas    WebGPU renderer   │
 └──────────────────────────────────────────────────────┘
            ▲
            │ C API
      Host app (C3 / C++ / Rust)
```

### 4.1 Ported closely from GPUI

- **Scene and renderer.** Batched primitives: rounded quads with borders, shadows, underlines, monochrome and polychrome glyph sprites, and paths. Shaders are rewritten in WGSL.
- **Text system.** DirectWrite shaping, glyph rasterization into an atlas, and line layout and wrapping. Behind an interface so HarfBuzz/FreeType can be added for Linux and VeryaOS.
- **Platform layer.** Win32 windows, the event loop, keyboard and IME, cursor, clipboard, DPI.
- **Element lifecycle.** Request layout, then prepaint, then paint, along with hit-testing and focus.
- **Actions and keymaps.** Named actions bound to key sequences, scoped by focus.

### 4.2 Simplified compared with GPUI

- **Entities.** Generational handles into pools, plus `notify` and observer lists. GPUI's leasing machinery isn't needed.
- **Elements.** A tagged union of built-ins (`box`, `row`, `column`, `text`, `image`, `svg`, `input`, `scroll`, `canvas`), with an interface for custom native elements.
- **Styling API.** GPUI's chained style methods are dropped. Styles arrive precompiled in bundles as plain structs.
- **Async.** GPUI's Rust-futures executor is replaced by a main-thread task queue plus a worker pool.
- **Layout.** Start with Clay, which is C and callable directly. Port Taffy or write a custom flex/grid engine if Clay becomes limiting.

### 4.3 Added beyond GPUI

- **Backdrop blur primitive.** Blurs what has already been drawn behind a region, using downsample and Kawase or dual-filter blur passes. Needed for glass. Design it into the scene and render-pass ordering from the start.
- **Retained element tree with stable IDs.** Lets template updates patch individual nodes instead of rebuilding a whole component.
- **Reactive store and template interpreter** (sections 6 and 7).

## 5. Component model

### 5.1 Example

```svelte
<script>
  import { player, inventory } from "vortex";   // native stores from the host
  import { equip } from "vortex";               // native handler

  let open = $state(false);                     // engine-owned, typed bool
  let filter = $state("");

  function toggle() { open = !open; }
</script>

<column class="hud">
  <bar class="hp" value={player.health / player.max_health} />
  <button class="ghost" on:click={toggle}>Inventory</button>

  {#if open}
    <panel class="inventory glass">
      <input class="search" bind:value={filter} placeholder="Search" />
      {#each inventory.items as item (item.id)}
        <row class="slot" class:equipped={item.equipped} on:click={() => equip(item.id)}>
          <image src={item.icon} />
          <text>{item.name}</text>
        </row>
      {:else}
        <text class="empty">Nothing here</text>
      {/each}
    </panel>
  {/if}
</column>

<style>
  .hud       { gap: 8px; padding: 16px; }
  .hp        { height: 6px; background: var(--ember-700); }
  .glass     { backdrop-blur: 24px; background: rgb(20 16 14 / 0.6); border-radius: 12px; }
  .slot:hover{ background: var(--ash-800); transition: background 120ms; }
  .equipped  { border: 1px solid var(--ember-500); }
</style>
```

### 5.2 What runs where

| Part | Runs as |
|---|---|
| `{player.health / player.max_health}`, `class:equipped`, `{#if}`, `{#each}`, text interpolation | Native expression bytecode |
| `bind:value={filter}` | Native: the engine writes the store directly |
| `toggle()` | JS (QuickJS) |
| `equip(item.id)` | Native handler, called through a JS shim, or directly when the arguments are simple |
| `<style>` | Precompiled style tables, resolved natively |

**Rule:** the compiler compiles an expression to native bytecode when it only uses store values, literals, operators and a whitelisted set of built-in functions. Anything else becomes a JS function the template calls. The compiler emits a warning for that in hot bindings.

### 5.3 Native escape hatch

Native handlers and stores are registered by name, and markup uses them exactly like JS imports. A component can therefore have no script at all, which is useful for VeryaOS system components that must not load QuickJS.

## 6. Reactive store

- All component state (`$state`, `$derived`) and host data live in the engine as **typed slots**: bool, i64, f64, string, list, record, or handle.
- `$state` types are inferred by the compiler from initializers. They can be annotated where inference fails.
- Every slot keeps a list of subscribers: template bindings, derived values and effects.
- Writes mark subscribers dirty. At the end of a handler, or once per frame for native writes, the engine re-evaluates the dirty bindings and patches only those nodes.
- **Per-frame native data** (HP bars, cooldowns, minimap) is written by the host directly to the store and costs zero JS.
- JS sees slots through thin proxy objects. Reads and writes cross into native code, and writes are batched until the handler returns.

## 7. Bundles and the template interpreter

A bundle is a compact binary file containing:

- **Header:** version, component name, imports (native stores, native handlers, child components).
- **Slot table:** state slots with types and initial values.
- **Template ops:** create element, set static props, bind prop to expression, control flow (`if`/`each`/`key`), child component mount, slot (children) projection.
- **Expression bytecode:** a small stack VM covering loads from slots and records, arithmetic, comparison, logic, string concatenation and formatting, ternaries, and built-ins.
- **Style table:** classes compiled into style structs plus state variants (`:hover`, `:active`, `:focus`, `:disabled`), with transitions and token references.
- **Script:** QuickJS bytecode, or nothing.

The template interpreter instantiates components into the retained element tree and keeps a list of bindings for each component. Bindings are re-evaluated only when their slots change.

**Hot reload:** the dev server watches files, recompiles bundles, and the engine swaps them in. Where slot names and types match, state is carried over.

## 8. Styling

- A small CSS subset: classes, compound class selectors, descendant selectors limited to within one component, and the state pseudo-classes listed in section 7.
- Properties cover layout (flex, grid subset, gap, padding, size, position), visuals (background, border, radius, shadow, opacity, `backdrop-blur`), text (font, size, weight, color, line height) and transitions.
- **Design tokens** are CSS custom properties defined in a theme file, so they can be swapped at runtime for themes such as dark/light or Vortex/VeryaOS.
- Styles are scoped per component by default. A global theme stylesheet exists for tokens and resets.
- Not supported: full cascade, specificity wars, `!important`, arbitrary combinators, media queries (added later if needed).

## 9. C API sketch

```c
// Lifecycle
ui_app*    ui_app_create(const ui_app_desc* desc);
ui_window* ui_window_create(ui_app* app, const ui_window_desc* desc);
void       ui_window_mount(ui_window* w, const char* component, ui_props* props);
int        ui_app_run(ui_app* app);

// Bundles
int  ui_bundle_load(ui_app* app, const char* path);
void ui_dev_watch(ui_app* app, const char* bundle_dir);   // hot reload

// Native stores
ui_store* ui_store_define(ui_app* app, const char* module, const char* name, const ui_schema* schema);
void      ui_store_set_f64(ui_store* s, ui_field f, double v);
void      ui_store_set_str(ui_store* s, ui_field f, const char* v, size_t len);
ui_list*  ui_store_list(ui_store* s, ui_field f);          // keyed list edits

// Native handlers
typedef void (*ui_handler_fn)(void* ctx, const ui_value* args, size_t argc, ui_value* ret);
void ui_handler_register(ui_app* app, const char* module, const char* name, ui_handler_fn fn, void* ctx);

// Custom native elements
void ui_element_register(ui_app* app, const char* tag, const ui_element_vtable* vt);
```

The host owns its data. The engine only knows about schemas, slots and handlers.

## 10. Compiler

- Written in TypeScript and run with Node or Bun at build time and in the dev server.
- Parses files with `svelte/compiler`'s `parse`, which gives template and script ASTs for free. Svelte syntax highlighting and much editor tooling work because the syntax is kept compatible.
- **Passes:**
  1. Parse.
  2. Resolve imports (native modules from a manifest the host generates).
  3. Infer slot types.
  4. Classify each expression as native or JS.
  5. Lower the template to ops.
  6. Compile styles.
  7. Rewrite the script: `$state` becomes a slot proxy, and imports of native modules become bindings.
  8. Compile JS to QuickJS bytecode.
  9. Write the bundle.
- **Diagnostics:** errors point at positions in the source file, never at generated output.
- TypeScript in `<script lang="ts">` is supported by stripping the types before compiling.

## 11. Performance strategy

- Style, layout, text and rendering are always native. JS never runs once per frame.
- Bindings are evaluated natively and only when their slots change.
- Writes from JS are batched, so there's one boundary crossing per handler.
- Long lists use a virtualized `scroll`, with data kept in native lists.
- Heavy work goes in native handlers or worker tasks.
- QuickJS is loaded only if some mounted component has a script.
- **Budget target:** idle UI at 0% CPU. A typical interaction (handler plus patch) costs well under 1 ms of CPU, and a full frame fits a 144 Hz budget with headroom for the game.

## 12. Roadmap

| Phase | Work | Exit criteria |
|---|---|---|
| 1. Engine core | Win32 window, WebGPU renderer (quads, borders, shadows), DirectWrite text and atlas | A hand-built scene with styled boxes and text at 144 Hz, DPI-correct |
| 2. Elements and layout | Element union, Clay layout, hit-testing, focus, input events | Clickable buttons and a scrolling column in hand-written C3 |
| 3. Store and template interpreter | Typed slots, bindings, expression VM, hand-written bundle | A hand-assembled bundle that updates text and conditionals when native data changes |
| 4. Compiler | TS compiler emitting real bundles, style compilation, hot reload | Editing a `.svelte`-style file updates the running app in under a second |
| 5. Scripting | QuickJS, `$state` proxies, native modules and handlers | The todo app in markup plus JS. A HUD bound to native per-frame data with zero JS per frame |
| 6. Blur and polish | Backdrop blur, transitions, text input with IME and selection | A glass panel over animated content with no visible artifacts |
| 7. First real screen | Vortex HUD plus inventory in Ember & Ash | Matches the design comps. Profile and fix |
| 8. VeryaOS pieces | Taskbar/dock, settings app, Linux text backend | Runs on the VeryaOS stack |

## 13. Risks and open questions

- **Scope.** This is a big project. Mitigation: build vertical slices and let real screens drive the work (phase 7 comes early on purpose).
- **Text input.** Selection, IME composition and undo are always harder than expected. Port GPUI's approach closely.
- **Svelte parser coupling.** `svelte/compiler` internals may change between versions. Pin the version, or fork the parser if it changes too often.
- **Type inference for `$state`.** Ambiguous initializers (`null`, empty arrays) need annotations. Decide how to write them (JSDoc or TS).
- **Boundary semantics.** How JS sees lists and records from native stores: copies vs live views, and mutation rules.
- **Linux text and blur.** HarfBuzz/FreeType backend and compositor integration for VeryaOS. Is blur done in-app or by the compositor?
- **Accessibility.** Not in scope now, but keep stable IDs and roles in the element tree so AccessKit-style integration is possible later.
- **Name.** Still to be chosen.
