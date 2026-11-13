# gpui-c3 project review (2026-11-13)

3 read-only reviewers (Fable): features/roadmap/spec · architecture/implementation/tests · Svelte framework proposal.
Lead merged + deduped. Confidence tags: (V) = re-verified in code, (H/M/L) = reviewer confidence. Upstream GPUI
comparisons partly from memory, not re-diffed vs pinned source. Full per-area reports kept in session scratchpad
(not committed).

## 0. Verdict

- Engine breadth real: ~50.9k lines C3, ~58k lines tests, 6 pinned Rust bridges. 9/9 spot-checked "done" features
  have code + tests. Core ownership/effect code careful, transactional.
- Weak side = scale, proof, planning, not volume:
  - Fixed 64-slot capacities everywhere → demo-scale only.
  - Nearly all evidence headless / fake-adapter / hidden-window → visible desktop never qualified.
  - Idle ~430 MiB private, no budget.
  - Per-frame MB-scale memory traffic (atlases, poll path, list measurement).
  - Roadmap = prose changelog, spec = 470 KB past-tense, no CI.
- Svelte framework = 0 lines of code; paper contract only. Concept sound (QML / Slint / Lynx shape), but key
  decisions open: handler tier, Svelte role, trust model.

## 1. Fix now (verified bugs)

| # | Issue | Where | Fix |
|---|---|---|---|
| 1 | (V) `check.ps1 -Headless` FAILS → 128 compile_fail fixtures never run. `cl` call lacks `\| Out-Host` → stdout pollutes `CompilerOptions` → c3c "'w' is invalid". In uncommitted edit. | `tools/build/windows.ps1:55` | add `\| Out-Host` like siblings |
| 2 | (V) Renderer fails forever after one GPU error: `errors.add(1)` never reset → `RENDER_FAILED` every draw. Recovery only on `lost`. | `src/render/wgpu/renderer.c3:159,167` (checked :584,:594,:627) | per-frame error scopes; validation → log+continue; OOM → drop caches; reset after recovery |
| 3 | (V) Surface retry latch: `++state.retries > 3` before reconfigure, reset only on success → 4 bad acquires (resize storm, display change) = stuck. | `renderer.c3:612,621` | backoff, never permanent |
| 4 | (M) Readback unmaps unmapped buffer on failed map → feeds #2. | `render/wgpu/readback.c3:119-120` | guard unmap |
| 5 | (V,M) View cache key memcmp includes struct padding → spurious misses, optimizer-dependent. | `src/ui/views/cache_key.c3:16,26,37` | field-wise compare / zeroed keys |
| 6 | (V,L) Cached-root text/runs cleared before compare, never compared → stale hit possible if root owns text. Verify intent. | `cache_key.c3:15` | confirm vs upstream notify-only caching |
| 7 | (V,L) `publish_global` resets `global_mutating=false` unconditionally vs save/restore elsewhere. | `src/core/globals.c3:77` vs `entity.c3:20` | save/restore |
| 8 | Stray `NVIDIA Corporation/umdlogs/` at repo root, not ignored. Text damage: spaces stripped around numbers ("and69%", "memory37.63%"). | root; `ROADMAP.md:8,17,1041-1047` | `.gitignore`; fix text |

## 2. Architecture issues (structural)

1. **Fixed capacities (V,H).** `OBJECT_CAPACITY=64`, `LEASE_CAPACITY=256` for all lease types (`src/core/ownership.c3:9-10`);
   `LIMIT=64` observers/scopes/globals/tasks/windows per App (`src/core/app.c3:16`); 64 nodes/Tree (`src/ui/elements/tree.c3:226,688`);
   a11y 256 nodes (`src/accessibility/values.c3:14`); 512 atlas glyphs (`src/text/glyph_atlas.c3:10`); 8192 quads; 128 such constants.
   Nested entity reads each hold lease + scope slot → real app exhausts within one screen. O(n) scans per acquire/scope.
2. **Handle UAF read (V,H).** Every handle check derefs raw registry/App/Store ptr before identity compare
   (`ownership.c3:75,138`, `entity.c3:49`, `app.c3:122`). Generation guards slot reuse, not storage death. Pointer-free
   fix already in repo (BackgroundWaker process-lifetime directory, `docs/architecture.md` T59) → apply to all registries.
3. **Renderer owns window (V,H).** `gpu::State.window` (`renderer.c3:29`); input poll via renderer (`src/runtime/poll.c3:13`);
   chrome/drop/modal/prefs/a11y forwarded through `gpu`. Shared renderer imports Win32 (`src/render/wgpu/modal.c3:4`). Upstream:
   PlatformWindow owns renderer. Blocks 2nd OS.
4. **Platform contract = comments only** (`src/platform/window.c3:5-11`, `contracts.c3:8-9`); backend chosen by file list. New OS
   port must reverse-engineer ~40 fns. Windowsisms in portable code: "Segoe UI" default (`src/text/font.c3:8`), OS=WINDOWS default
   (`src/input/keystroke.c3:153`). Cycle `gpu` ↔ `gpui::desktop` ↔ `platform::desktop`.
5. **Public API insufficient (V,H).** Flagship example needs `@public` imports incl. "private driver boundary"
   (`examples/windows-prototype/app.c3:2,4,5,9`); 434 `@public` imports in src → privacy rule advisory only.
6. **God structs/modules.** `Element` holds every widget kind (`tree.c3:44-112`), `NodeData`, `ObserverSlot` (10 fn ptrs),
   `App`; `ui::elements` 89 files / one State, `text` 93 files flat. Fluent builders copy whole Element in+out (~60 builders).
7. **Fragile teardown (V,M).** `App.close` fallible steps after irreversible ones (`app.c3:182-189`); `Tree.close` same (`tree.c3:486-499`)
   → half-dead object, `closed=false`. 416 `!!` panic sites, many in `defer` (`entity.c3:239,246`, `app.c3:248`) → library panics app on cleanup fault.
8. **Duplication.** 5+ hand-rolled lease tables (tasks, text lines, windows, globals, deferred), 42 generation-exhaust sites;
   shelf allocator ×5; text normalization ×3 (`tree.c3:569-581,670-683`, `dynamic/element.c3:79-92`); vertex shader ×2.
9. Minor: registry no thread check + plain global identity counter (`ownership.c3:11`); C↔C3 struct mirrors asserted by size only
   (`native/window.c:59-61`); 6 separate Rust cdylibs (6 locks, 6 std copies, 7 DLLs).

## 3. Performance

Measure first (A/B vs baseline) before each fix; reviewer findings = by reading, not profiling.

- **List measurement allocs whole Tree (≥8 MB zeroed + Taffy registry) per measured row (V,H)** — `variable_measurement.c3:8`, `uniform_measurement.c3:32`.
- **Atlases per frame (H):** 2048×1024 A8 glyph atlas zeroed every layout + 2 MB re-uploaded every draw; image atlas pages re-copied + uploaded;
  no dirty tracking (`text/atlas.c3:40`, `renderer.c3:499-515`). Default text = whole line rastered by DirectWrite each frame, no cross-frame reuse.
  Shaping cache only when `text_bound`, else font opened per frame (`text/atlas.c3:76-80`).
- **Poll path (V,H):** `mem::new(Input)` 379 KB + 2nd Batch alloc + copy + DPI-layer copy → ~1-2 MB per poll per window, incl. idle wakes
  (`platform/windows/raw.c3:202-214`, `ui/window/desktop_dpi.c3:111`). `InputEvent` 2448 B passed by value per mouse move.
- **Memory:** 430 MiB private idle, 365 MiB at wgpu device creation (`docs/idle-performance.md:56-57`, `docs/validation-prototype-memory-stages.md:31-34`).
  No budget anywhere. Proposal: ≤60 MiB idle single window as gate.
- O(n²) glyph staging (`text/glyph_atlas.c3:139-154`); `App.flush` copies big queues to stack (`app.c3:385-404`).
- Text atlas too small for HiDPI/4K (`text/atlas.c3:97` TEXT_FULL).

## 4. Renderer + text vs upstream GPUI

- One 132 B uber-quad with float magic modes, one uber-shader; UI hand-builds packets → renderer encoding = de-facto UI ABI.
- No draw-order sort/layers, fixed 8192-quad buffer rewritten per frame, redundant SetPipeline/BindGroup per run.
- No persistent GPU glyph atlas (upstream: keyed font+glyph+subpixel+size). Two parallel text pipelines (line bitmap vs glyph sprites).
- No sampler: all `textureLoad` → scaled images/SVG point-sampled. No MSAA paths (hard discard edge or CPU AA mask).
- ClearType averaged to gray, no gamma/contrast correction, linear blend on sRGB → text weight differs from native.
- No non-sRGB surface fallback. Leftover 5×7 bitmap font (`ui/scene.c3:186-254`) = dead weight.

## 5. Feature gaps

| Area | Missing / partial |
|---|---|
| Elements | Tooltips (0 hits); general hover/active/focus-visible/group styling (only hover bg, `src/ui/style/builders.c3:33,70`) |
| Text | Selectable non-editor text, links; missing-glyph detection no-op on Windows; complex-script/DPI fidelity unqualified |
| Input | Touch/pen (`WM_POINTER` 0 hits); gestures, secondary/middle pointer partial; multiline/bidi editing partial |
| IME | IMM32 only, never run vs real IME; **TSF absent** (modern IMEs, emoji panel, voice typing); candidate positioning unproven |
| A11y | AccessKit UIA bridge exists, hidden-window only; **no automatic tree from elements** → apps ship inaccessible; no Narrator/NVDA run |
| Layout | RTL / writing direction; full style refinement/inheritance; grid facade |
| Platform | Native menus (model only); jump list, tray, credentials, URL scheme, single instance |
| Render | Backdrop blur (product targets need it, `docs/product-direction.md:60`); MSAA; frame pacing / present-mode policy; transform/blend layers |
| Assets | Async image loader (path/URL) with loading + fallback states |
| Tooling | Inspector, profiler, frame-time overlay, CI |
| OS | macOS / Linux: seams only |

## 6. Tests + tooling

- No test framework: 209 copies of private `check()` → `libc::exit(1)`; first failure kills binary, no filter/summary.
- Hand registration (`tests/unit/runner.c3`, `tests/support/main.c3`) → forgotten `run()` silently never runs. 12/32 `tests/renderer`
  files referenced by no script; 67 `tests/focused` mains, no loop script. 31 Rust `#[test]` run by no script (svg, text crates: 0).
- No fuzz/property tests, no leak gate (TrackingAllocator in 1 file), no sanitizer, no coverage.
- Pixel tests: no goldens, need real GPU; `subpixel_pixels.c3:56` self-skips yet prints "passed".
- Flake risk: real threads in unit suite (`tests/unit/background.c3`, `dedicated.c3`), wall-clock asserts (`tests/platform/windows/window_input.c:76-107`).
- compile_fail (128) = real guard, but 34 share one generic message, no file:line match, no positive twins, each = full-source compile.
- 27 near-clone `check-*.ps1` (433 dup lines); no incremental build (~608 sources × 3 builds + 128 compile-only); hardcoded SDK/VS paths;
  `build/` 4.2 GB. Formatter absent: 373 lines >200 cols, 21 >400.
- Health this session: `tools/check-portable.ps1` PASS (232 s). `tools/check.ps1 -Headless` FAIL (issue 1.1). Runtime/GPU/pixel/cargo suites not run.

## 7. Planning docs

- `ROADMAP.md`: 1115 lines, 4 headings, 0 checkboxes, out of order (newest top, then T228→T95→T84→T108+); "Remaining completion areas"
  heading holds 300 lines of done work. No `STATE.md`. Stale rows: `ROADMAP.md:825` (a11y "remain" ↔ bridge exists), `:819`, `:822-823`;
  `docs/api-audit.md:27` (a11y "missing" ↔ `src/accessibility/properties.c3`).
- Ledger under-claims: ELEMENT-08, LAYOUT-10, ASYNC-08/09 open ↔ code shipped (`docs/port-progress.json:162,255,603,609`). Headline 62/69%
  frozen since T253; hand-scored vs API review 104/4166 items (2.5%). 114 evidence links = bare `docs/validation-history.md` (8874 lines), no anchors.
- `SPEC.md`: 470 KB, 271 done / 5 `~` / **0 pending** → can't say what's left. Umbrella T5 stale at T116 (`SPEC.md:623`). Zombie human-review
  tasks T18/T43/T211/T220 (`:635,:660,:876,:888`) with no checklist. 659-row bug log = 40% of bulk. 309 multi-clause invariants, no test mapping.
- Contradictions: `SPEC.md:29` "no parity claim" ↔ `:8` full parity goal; `:16` no progress talk ↔ `:19` progress reports !; two dated
  steering blocks both live (`:16-17` vs `:20`); `SPEC.md:15` permit vs `AGENTS.md` mandate on sub-agents; `:30` ASCII bitmap text constraint obsolete.
- Gate `docs/windows-framework-gate.md` says "record" metrics, not pass thresholds. 48 h deadline text (`ROADMAP.md:31`, `SPEC.md:17`) expires 2026-11-14.
- `docs/`: 163 md + 31 json; 48 `validation-*.md`; same subject in 8 files (typed-actions/keybindings/keyboard/named-bindings + twins).
- Pins split: `dependencies.json` (c3, wgpu) vs `native/*/pin.json` → no single SBOM.

## 8. Svelte UI framework proposal

Docs: `docs/product-direction.md` (PD), `docs/framework-contract-draft.md` (FC), `docs/reference/native-ui-framework-design.md` (REF).

### 8.1 State
- 0 runtime code: no C exports, bundle reader/writer, store, VM, compiler, QuickJS. Reusable now: retained layout tree (T274), stable IDs,
  dependency capture (`src/core/dependency_reads.c3`), typed actions/keymaps (T273), text editing/IME handlers, container queries, shared GPU devices.
- FC = good paper: LE section directory, no pointers, checked arithmetic, verified stack effects, no backward branches (Wasm-style) → termination by construction.
  FC ABI (fn table, size-prefixed descriptors, status returns, generation handles) matches Vulkan/CLAP/N-API practice.

### 8.2 Maps well / badly
- Well: runes → typed slots + static dep graph; `{#if}`/keyed `{#each}` → template ops + keyed patch; scoped `<style>` → per-component table;
  CSS vars → token/theme swap; `bind:value` → engine slot write; flex/grid → Taffy (spec-faithful).
- Badly: arbitrary JS (closures, async, fetch, npm); `$effect`/lifecycle/`bind:this`/`use:`/context/stores — neither in subset nor rejected;
  `transition:`/`out:` need delayed unmount ↔ FC:81 "detach + cleanup once"; CSS cascade replaced by source order (FC:123) → browser renders same file
  differently; units (`rem`, `%`, `calc()`, `clamp()`) unspecified; DirectWrite vs Chromium wrap differs; DOM event semantics; a11y — custom tags
  carry no roles; svelte-check flags custom tags + `backdrop-blur` (REF:136; real = `backdrop-filter`).

### 8.3 Core open questions
1. **Svelte = syntax or design tool?** Custom tags (`<column>`, `<panel>`) + custom CSS → file not runnable in real Svelte → no browser preview,
   devtools, Storybook flow. "Design tool" promise unmet. Options: A syntax-only (current) · **B dual-target web shim (recommended)** — ship `<column>` etc.
   as real Svelte components + CSS reset matching native defaults; same `.svelte` runs in Vite; native = truth, browser = preview; + Chromium-vs-native
   conformance harness → fidelity becomes test · C HTML-subset tags (RN/Lynx route).
2. **No handler tier (biggest hole).** Binding bytecode forbids mutation (FC:99-100) → `open = !open` needs QuickJS or host C handler. VeryaOS system
   components "must not load QuickJS" (REF:156) → every toggle in C. Add **handler bytecode**: typed TS subset (assign, arithmetic, if/else, bounded for-of,
   native call) → verified mutating bytecode. Compiler classifies pure / handler / needs-script, diagnostic names forcing construct. QML learned this late (qmlsc).
3. **Security.** QuickJS bytecode in bundle (REF:176,:231) = memory-unsafe if untrusted (QuickJS does not verify bytecode; version-unstable) → ship source,
   or local/signed bytecode only. No trust/signing model despite third-party VeryaOS apps (REF:14,:43): need signing, per-app capability manifest (Tauri-style),
   process isolation for untrusted. No fuzz requirement in FC:164-168. Asset paths from untrusted bundle → traversal unspecified.
4. **Ceilings inconsistent** (FC:102-105): 100k nodes allowed but 100k instructions/update → 20k-row mount rejected. 16,384 slots per definition or per instance unstated.
5. **Types**: missing enum, color, length, duration, asset ref; i64 vs JS f64 >2^53. REF:161 infer from initializers ↔ REF:234 strip TS types → use TS annotations
   as schema truth, run real `tsc` vs generated `.d.ts`.
6. **Reactivity granularity** undefined → FC:82 "unrelated bindings must not re-evaluate" untestable. Need row scopes, field dirty bits, list edit scripts. Effect-loop bound number missing.
7. **Format gaps** (reserve now or major bump later): a11y roles/labels, string tables/locales, assets/fonts, animations, actions/keymap, debug names; text form
   for "hand-authored bundle" (FC:159); cross-bundle linking/versioning.
8. **IME + `bind:value`**: who owns buffer/selection/undo, writes during composition → specify engine-owned buffer, slot = committed text, composition range read-only slot.
9. **ABI**: frame-pump (`ui_update`/`ui_render` into host pass) needed for game HUD; `run` = sugar over pump. Handle widths, allocator/log hooks, ptr+len strings,
   cross-thread `post`. Custom native elements (REF:214 vtable) dropped from FC → needed (viewport, minimap, charts). One IDL → C header + C3 + `.d.ts`.
10. **Absent everywhere**: i18n (0 mentions), devtools, animation contract, media queries for light/dark/reduced-motion/transparency (PD:54-55 needs them).

### 8.4 Doc contradictions
- REF:11 "JS by default" ↔ PD:27 QuickJS optional ↔ FC:131-133 rejects script bindings.
- REF:152 silent JS fallback w/ warning ↔ FC:131 never silent (FC right).
- REF:192-215 C sketch (raw ptrs, void returns, NUL strings) ↔ FC:25-45 → mark REF superseded sections.
- REF:20 Svelte 4 `on:click` + Svelte 5 `$state` → pick runes-only `onclick`.
- REF:173 `key` block, `class:`, `$props`, `$effect` absent from FC:114-116 subset.
- REF:256 first screen = Vortex HUD (needs host device) ↔ FC:150-155 host device future ↔ PD:49 launcher first.
- Untestable: FC:75 "bounded update", FC:82, FC:108 "repeatedly failing", FC:122 "bounded descendant selectors", REF:24 "reproduce design exactly",
  REF:253 "under a second" reload, PD:75-76 idle 0% CPU / <1 ms with no pass line. FC:177-186 eight provisional decisions without owner.

### 8.5 Prior art
| Steal | From |
|---|---|
| Typed properties/callbacks, generated host API, LSP + live preview, interpreter + compiled modes on one IR (do not copy GPL source) | Slint |
| Typed-binding compiler, lint on untyped fallback, binding-loop diagnostics | QML (qmlsc) |
| Native CSS subset with published deviation list; binary template bundle | Lynx |
| Sync typed host access, codegen from typed spec | React Native (JSI/Fabric) |
| Semantics tree day 1, golden tests, devtools; avoid IME/a11y bolt-on | Flutter |
| Snapshot state, stability inference | Compose |
| Static/dynamic template split → hot reload w/o recompiling logic | Dioxus |
| Capability manifest per command | Tauri |
| Host-owned frame pump, render into host pass | RmlUi / Gameface / Noesis |
| Validation algorithm, text format + spec tests | WebAssembly |
Avoid: fake-DOM shim (Svelte Native), JS-default bindings (QML), async JSON bridge (old RN), CSS lookalike with silent divergence (Sciter).

### 8.6 Proposed milestone shape
- F0 Contracts: authoring-language spec (per construct: native / handler / script / rejected), CSS contract (properties, defaults, units, inheritance,
  real specificity for subset), IDL, bundle v0 binary + text form (`.uib.txt`, WAT-like), trust model, ABI header. Exit: generated header compiles, assembler round-trip.
- F1 Loader/validator → `ValidatedBundle` token. Exit: spec-test corpus (one fixture per rule), 24 h fuzz clean, sanitizer build.
- F2 Store + binding VM, field/row granularity, eval counters. Exit: exact-evaluation-count tests, rollback, TS reference-interpreter differential.
- F3 Template interpreter + patches over retained tree. Exit: reorder keeps identity/focus/state, exactly-once cleanup, no whole-frame rebuild.
- F4 C ABI + hosts (MSVC + clang C host, C3 wrapper), owned-window + frame-pump, thread post. Exit: FC:164-168 + ABI version matrix.
- F5 Handler bytecode + text input + actions/focus in markup. Exit: slice app, zero host C for UI-local state, QuickJS not loaded.
- F6 TS compiler + LS diagnostics. F7 reload + devtools (inspector built in framework = dogfood). F8 transitions/keyframes/media prefs/backdrop blur.
- F9 web shim + conformance harness → deviation list generated from failures. F10 a11y + i18n in format. F11 optional QuickJS (source-shipped).
- F12 design proofs: Vortex launcher, VeryaOS Shelf/Quick Settings → host-device adapter → Vortex HUD.

## 9. Prioritized next steps (merged, time ignored)

1. Fix 1.1 (check gate) + 1.2/1.3 (renderer latches) → regression tests shown failing on old code.
2. **Visible Windows gate + automation harness**: UIA/SendInput-driven real window, real IME (TSF test IME), real clipboard, DPI monitor move,
   two windows. Record/replay input → headless regression cover. Closes T18, T43, T211, WINDOW-05.
3. **Storage rewrite**: one generic growable registry (chunked slabs + free list, O(1)) + pointer-free process-lifetime handle directory for all
   handles + thread check. Kills 2.1, 2.2, lease-table duplication. Scale suite: 100k-row list, 10k entities, CJK page, 5k a11y nodes, 50k quads.
4. **Memory root cause**: A/B wgpu DX12 trimmed flags vs own D3D11/D3D12 backend behind renderer seam (+ DirectComposition for transparent/blur/resize).
   Set numeric budget → gate.
5. **Window/renderer inversion + real platform contract** (C3 interface or per-backend checklist) + null/headless backend as 2nd impl; move Windowsisms out of portable code.
6. **Renderer v2**: typed batches, draw-order sort, persistent LRU glyph atlas, dirty-rect uploads, linear sampler, MSAA paths, growable buffers, gamma-corrected
   text; one text pipeline, delete line-bitmap + 5×7 font. Kill per-row Tree alloc + poll-path copies (ring of small tagged events). Measure on 4K text scene first.
7. **Planning rewrite**: `ROADMAP.md` milestones→phases→checkboxes + sign-off lists; `STATE.md` ≤40 lines; split `SPEC.md` (current constraints/interfaces,
   invariants with test IDs, bug log → `docs/bugs.md`); pending `.` tasks for every gap in §5; typed evidence classes
   (`unit | fake-adapter | hidden-window | offscreen-gpu | visible | human`); anchor evidence; rescore ledger; numeric gate thresholds; drop deadline text.
8. **CI**: self-hosted Windows GPU runner — portable + headless + pixel + cargo + py; memory/idle/frame-time regression gates. Test harness: generated
   registry (fail on unlisted file), per-test capture + summary + filter, global leak gate, WARP + goldens for pixels, compile_fail positive twins + file:line match.
9. **Security pass**: fuzz every untrusted parser (GIF/WebP/SVG/fonts/clipboard/drop/keystroke/keymap/UTF-8/FFI packets) + ASan on C adapter; bound sizes at boundary.
10. **TSF IME**; **automatic a11y tree** from elements + Narrator/NVDA runs; **interaction-state styling + tooltips**.
11. **Public API pass**: examples compile with zero `@public` imports, arch test enforces. Finish API audit mechanically (classify all 4166) before framework C ABI freezes.
12. **Framework F0 decisions** (§8.6) before any framework code: Svelte role (B), three tiers, IDL, runes-only, CSS contract, trust model, reserved sections, frame-pump ABI.

## 10. Bigger ideas

- Single `features.json` (feature → status → code → tests → evidence class → upstream ref) generating roadmap, ledger, API map, docs index → kills 4 drifting sources.
- Collapse `docs/` to ~20 subsystem references + `docs/evidence/` for validation files.
- Golden-image gallery app: every element/style/text feature, 1×/1.25×/1.5×/2×, Vulkan + D3D12, diffed per commit — doubles as demo.
- Differential test vs real GPUI: same scene in pinned Zed GPUI, compare layout rects (shared Taffy → exact) + pixels → parity becomes a number.
- 24 h randomized soak with lifetime checks on → validates lease model + leaks.
- One Rust workspace → one staticlib/DLL. Formatter + line cap. Prebuilt libs so compile_fail skips full rebuild. One `check.ps1 -Suite`.
- Minimal Linux window + text + input as seam proof before framework C ABI bakes in Windows assumptions (seam proof, not parity — user's call).
- Framework: AOT option later (same IR → C3 source) for locked-down system components; TS reference interpreter powers browser preview of native semantics.
- Licensing: Svelte/QuickJS/Taffy/Lyon permissive OK; bundle font licenses; never copy Slint source; Node/Bun build-time only.
