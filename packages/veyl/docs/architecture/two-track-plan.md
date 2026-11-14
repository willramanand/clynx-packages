# Ptah two-track plan: Engine + Framework

Status: plan 2026-11-13 (research lane, read-only). Base master `4aa5b96`. In flight: `w15/15h` (1.5H), `w15/15s2`
(1.5S2), `w3/3b3` (3B-3). Inputs: AGENTS.md, ROADMAP.md, windows-gate-waves.md, windows-framework-gate.md,
framework-direction.md, api-gaps-w15.md (its ranking is reused, not redone), framework-abi.md, accessibility.md,
port-progress.json, c3c 0.8.5_1 `.local/toolchain/c3/MANUAL.md`.

## Problem
- Gate and progress still measure parity. 62% / 69% = 62/100 and 62/90 hand-scored ledger milestones
  (`tools/report-progress.py:13-24`, `port-progress.json:8` "do not silently change denominator"). Ledger frozen
  since T253 and under-claims ELEMENT-08 / LAYOUT-10 / ASYNC-08/09 (`docs/reviews/project-review-2026-11-13.md:118`).
  Fork direction (`31f8b78`) → parity score has no meaning.
- `windows-framework-gate.md`: 5 stages, expired 48 h target (`:10-14`), "optional scripting" (`:23`) ↔ F1.
- ROADMAP.md = 1,137 lines of checkpoint prose, 0 checkboxes. No STATE.md.
- FW-A ABI planned inside engine `src/framework/abi/*` (`framework-abi.md:246-250`) ↔ layer rule (AGENTS.md:9-11).
  Nothing enforces layers.
- Old name in code: 190 files / 565 hits of `gpui[-_. ]?c3` (case-insensitive), 159 files / 507 hits outside docs,
  plus `GpuiC3*`.
- Package = 7 DLLs (`tools/package-prototype.ps1:29`).

## Approach
- One test per item. Serves FW-F slice, FW-I proof apps (Lumen = VeryaOS, Ember & Ash = Vortex), or mandatory
  (legal / security / user decision) → KEEP. Real need, no consumer yet → LATER + trigger. Parity-only → DROP
  (git keeps the text).
- Two gates (C9). **G-F** = what FW-D/FW-F need → unlocks FW-D. **G-W** = G-F + proof-app engine features +
  Windows qualification → unlocks FW-I and public release.
- Engine track gains: E-A (engine half of FW-A), E-A11Y1/2 (engine half of FW-A11Y + W5 5A), E-L, E-R, E-D
  (proposed), E-M / E-T / E-CSS (engine gaps from the CSS table, `framework-language.md:169-198`).
- Progress = checkbox counts (§Progress). Ledger frozen as history.
- File roles: ROADMAP.md = boxes + backlog + sign-off. windows-framework-gate.md = gates + triage.
  windows-gate-waves.md = engine item detail. STATE.md = current + next.

## E-L layer-boundary check
C3 facts (MANUAL.md, c3c 0.8.5_1), each of which shapes a rule:
- Imports are recursive: `import m` brings in every submodule (`:4311`) unless `@norecurse` (`:4755`).
- Implicit import of all modules under the same top module (`:4370`). A framework module `ui::fw` would see all of
  `ui::*`.
- Default visibility is public (`:4374`). `@private` = module, `@local` = file (`:13121-13122`).
- `import m @public` unlocks `@private`, but not `@local` (`:4396,:4445`). Engine uses it 478× internally.
- Privacy is per module and a module can span files (`:4300-4307`). A framework file declaring
  `module ui::elements;` gets that module's private symbols.
- `/* */` comments nest (`:2806`). Module names are lowercase, ≤31 chars per part (`:15131`).
- So C3 has no "public module" concept → Ptah defines one.

Definition of engine public API:
- Allowlist `config/engine-public-modules.json` `{"version":1,"modules":[{"module":"ui::elements","note":…}]}`.
  Exact module names; lead-only file; owned by E-A.
- Inside listed modules, internals are `@private` / `@local`. The compiler enforces that once the framework cannot
  use `@public` imports. E-A sweeps listed modules for internals.
- Never listed: `testing`, `kit`, `*::raw`, `*::backend`, `platform::windows::*`, `wgpu`, `gpu`.
- Engine roots today (16): accessibility, assets, gpu, gpui, image, input, kit, layout, ownership, platform, render,
  svg, testing, text, ui, wgpu.

Layers by path:
- engine = `src/**`, `native/**`, `tests/**` minus `tests/framework/**`, `examples/**`.
- framework = `framework/**`, `tests/framework/**`.
- host = `bindings/**`, `apps/**`.

Rules (each is a fixture):
- R1: framework declares modules only under root `fw` (C14).
- R2: engine never declares, imports or references `fw`.
- R3: no `@public` attribute on a framework import of an engine module.
- R4: effective import set (module + all engine submodules, unless `@norecurse`) ⊆ allowlist.
- R5: qualified paths `a::b::x` in framework code → the longest engine-module prefix must be allowlisted.
  `std::` and `stdx::` are allowed.
- R6: framework has no `extern fn` / `@cname` / `@export` naming `ptah_*`, `gpui_c3_*` or `wgpu*`.
- R7: framework has no `$include` / `$embed` / `$exec` of paths outside `framework/`.
- R8: host imports no engine or framework module. C3 hosts use only generated bindings (F7). C/C++ hosts include
  only `include/ptah/*.h`.
- R9: engine targets in `config/targets.json` never list `framework/`.

Mechanics:
- `tools/check-layers.py`, stdlib only, run as `python -I`.
- Lexer strips nested comments, strings, raw (backtick) strings and char literals.
- Engine module set comes from the `module` declarations under `src/`.
- Output `path:line Rn message`; exit 1 on any violation. `--self-test` runs the fixtures.
- Wired into `tools/check.ps1`, focused checks and frozen waves.

Implementation notes (E-L done): `tools/check-layers.py` + `tests/tools/layers/{ok,r1..r9}` + `test_check_layers.py`;
wired in `check.ps1` at E-L; focused + frozen-wave wiring → E-L2 note below. Allowlist v1
empty (E-A fills; CFG error on missing / never-public / unknown / duplicate entry). Full-repo scan ≈1.3-1.7 s (1327
.c3 files). Mutation recursion-off → r4 green → test red. Engine roots = 17, not 16 (`image_cache`). Extra C3 facts
used: per-item import attrs (`import a @norecurse, b;`, `:15177`), file without `module` = implicit module from
stem → R1; `<* *>` contracts stripped, non-nesting. R5 checks prefix paths only (short `elements::X` relies on R4).
Fixtures excluded from repo scan.
Review fixes: `<*` opens a contract only at declaration start (SOF / after `; { }`), never `<*>` (`int[<*>]`);
unterminated comment / contract / raw string → `LEX` violation (fail closed); leading BOM ignored. R7: `$exec` banned;
`$embed`/`$include` literal path must land in `framework/` or `tests/framework/` resolved from file dir AND repo root
(so `framework/...` form; MANUAL does not fix the base dir). R8: C3 host module decls + qualified paths under
engine roots / `fw` banned; C includes resolved vs file dir, `src/`, `native/`, `framework/` → hit outside
`include/ptah/` = R8. R9 also flags `.`, `tests`, globs, `tests/tools/layers`. CFG errors carry the entry's line.
E-L2: `Invoke-LayerBoundaryCheck` (`tools/lib/verification-wave.ps1`) → live `check-portable.ps1` + `check-focused-runtime.ps1`
once per run (before builds); `freeze-check-wave.ps1` gates workspace before capture, rescans `inputs/` after
capture (allowlist now captured; subset scan, closes gate→capture window), then stamps `layer_check:"passed"`;
`Get-VerificationWave` rejects unstamped (pre-E-L2) waves → frozen suites never rescan live tree. Stamp = local
staleness marker, hand-forgeable, not a trust boundary. `check.ps1` keeps own call, calls neither entry → no double
run. python.ps1 loads lazily inside the gate → wave-lib callers/fixtures w/o Python untouched. Guards:
`test_verification_wave` leak/unstamped, `test_focused_portable` gate-before-build / violation-stops / wave-skips for
both entries (red on old scripts). Risk: inputs scan sees only captured `src/` → allowlist entry outside captured
membership = CFG unknown at freeze (E-A: keep public modules in runtime sources). Freeze in a worktree with `.local`
junction fails pre-existing (`#include` into `.local` → link-traversal refusal), unrelated to E-L2.

## E-R rename gpui_c3 → ptah
When: sync point after `w15/15h`, `w15/15s2`, `w3/3b3` merge. No branch open during it. One lead-slotted session.

Renamed:
- Cargo packages `gpui-c3-{image,layout,path,svg,text}` and `gpui_c3_accessibility`; DLL names; `Library=` entries
  in `tools/build/*.ps1`; `tools/package-prototype.ps1:29`.
- Native exports `gpui_c3_<kernel>_*` → `ptah_<kernel>_*`, version suffixes kept
  (`src/assets/codec.c3:7-10`, `src/layout/taffy/raw.c3:35-46`, svg/path/text/a11y peers), ABI facts tests.
- Executables `gpui-c3{,-prototype,-checks}.exe` and usage strings (`examples/counter/main.c3:514`,
  `examples/windows-prototype/main.c3:64`).
- Env vars `GPUI_C3_RESTART_*` (`src/platform/windows/native/app_facade.h:168-214`).
- Win32 names: `GpuiC3Window` (`window.c:466`), `GPUI.C3.Accessibility.Generation` (`window_accessibility.h:4`),
  `GpuiC3PowerSource` (`window_power.h:56`), manifest `GpuiC3.WindowsPrototype` (`prototype.manifest:3`).
- Default titles "GPUI C3" (`platform/windowing.c3:69`, `ui/window/desktop_host.c3:62`, `render/wgpu/renderer.c3:391`,
  examples).
- Include guards `GPUI_C3_*_H`; tool output and temp names; planned names in docs (`gpui_c3_ui.dll`,
  `include/gpui_ui/ui.h`).
- Repo-absolute fixture path `tests/platform/windows/dpi_density.c3:9` → repo-relative.

Kept (C11):
- C3 module roots.
- Vendored accesskit `gpui-c3 local patch` markers and `gpui_c3_foreign_range_tests`. PROVENANCE.md gets a one-line
  note: former project name.
- Font family names embedded in binary fixtures (`GPUI-C3-TestFont` / `-ColorFont` / `-MetricFont` / `-SystemProbe`,
  `tests/data/fonts/*.ttf`).
- `third_party/stdx`; historical docs (validation-*, reviews, ledger history).

Check:
- `git grep -i -E 'gpui[-_. ]?c3|GpuiC3'` → only the kept list.
- Bootstrap all kernels; `check-runtime`, `check-portable -Unchecked`, `build-prototype --headless --hidden-verify`,
  `check-native-accessibility`, native-smoke, cargo tests, Vulkan + D3D12 pixel suites, `package-prototype` → runs
  from the package.
- App-facade restart test covers the env-var producer and consumer renamed together.

Cleanup: old `build/` outputs → `tools/clean.ps1`. Old test credential `gpui-c3.fixture:test`
(`tests/platform/windows/credentials.c3:49`) may be left in Credential Manager → manual removal noted. Never widen
delete globs.

## E-A engine API boundary (FW-A design moves to engine)
- Split `framework-abi.md`. New `docs/architecture/engine-abi.md` (engine) takes:
  - discovery, handle table, status, threading / `post`, callbacks / drop, strings / diag, app / window / run / pump;
  - plugin registry (F11), `debug_a11y_dump` (A12);
  - public C3 allowlist (E-L), DLL export spike (C3 `@export`, MANUAL.md `:4487`).
- `framework-abi.md` keeps FW-A host surface: bundle / component / instance, slots, events, batches, models, reload,
  metadata JSON, generators.
- Layering without engine→framework import (C13):
  - one export `ptah_get_api(uint32 api, uint32 major, uint32 caller_size, const void** out)`;
  - `api` ENGINE = engine table; `api` FRAMEWORK = table the framework registers through
    `abi::register_provider` from an `@init` function (MANUAL.md `:3872`);
  - `@init` body = store pointer only (DLL loader lock);
  - one handle table; providers register their kinds.
- Steps:
  - E-A1 = `framework-abi.md` steps 1-2 (header `include/ptah/ptah.h`, prefix `ptah_`).
  - E-A2 = step 3 engine part (app / window / pump) + step 7 plugin part.
  - FW-A keeps steps 3 (mount), 4, 5, 6, 7 (reload), 8.
- Security review (high): framework-abi §Security items assigned per owner. Engine: 2-8 plus plugin descriptors.
  Framework: 1, 3 (models), 9 (hash), 10.

## E-D single DLL (user approved 2026-11-13; G-W item)
Today: prebuilt `wgpu_native.dll` (`.local/wgpu`, linked `tools/build/windows.ps1:144`) + 6 Rust cdylibs. Each
cdylib carries its own Rust std and allocator.

1. D1: one crate `native/ptah_native` with kernels as modules; versioned C exports kept; `staticlib` (+ `cdylib`
   during transition).
   Check: kernel cargo tests, ABI facts and pixel suites unchanged; 7 DLLs → 2.
2. D2: wgpu-native from vendored, pinned source (same version as `tools/bindings/wgpu.py` facts) in the same crate;
   `cargo build --locked --offline`.
   Check: wgpu facts unchanged; Vulkan + D3D12 pixels identical; D3D12 shader compiler decided (system FXC
   `d3dcompiler_47` vs static DXC; DXC DLLs would break "one DLL").
3. D3: engine (+ framework) → `ptah.dll` (after E-A1) linking `ptah_native.lib`.
   Check: package = `ptah.dll` + host exe; startup and private / working-set A/B vs 7 DLLs (measured, not claimed);
   Q7 clean VM.

Constraints:
- `panic=unwind` (a11y bridge uses `catch_unwind`).
- One CRT (/MD).
- Exports = `ptah_get_api` + test-only exports behind a build flag.
- Notices regenerated (5C).

Security review (high): vendored crates + checksums, no network in build, `build.rs` audit, export surface.
Depends on E-R, E-A1, 5C. If approved → G-W item.

## Progress (replaces 62% / 69%)
- Source = ROADMAP.md boxes. Line grammar: `- [ ]` / `- [x]` + ID, under `## Engine track` (subheadings tagged
  `G-F` / `G-W` / `non-gate`), `## Framework track`, `## Qualification`.
- One box = one wave item or one design-doc phase. Design-doc steps stay in their docs until an item's first step
  merges; then they nest under the item as step lines (below).
- Steps: a box line indented by exactly two spaces (`  - [ ] ID title`) is a step of the item above it. It must
  directly follow its parent item line, that item's wrapped continuation lines, or another step line (else
  `step without parent`). IDs are unique across items and steps; one box per step line; any other indent on a box
  line is an error. Steps count only in the `Steps` label, never in the item labels. The item box ticks when all
  its steps are done.
- Tick only when merged on master with the doc's checks green and reviewer PASS (verifier PASS where required).
  Qual boxes are ticked only after the user run is recorded in `docs/human-check-backlog.md`.
- LATER items sit in Backlog without boxes (not counted). DROP items are removed. Conditional items (FW-H) are
  uncounted until triggered.
- `tools/roadmap-progress.py` prints `Engine d/n · G-F d/n · G-W d/n · Framework d/n · Qual d/n · Steps d/n`. No percentages,
  no weights. `--check` fails if the ROADMAP header line is stale.
- Denominators grow when scope is found; never rescored silently. The commit adding boxes says why.
- Baseline after edits: **Engine 14/55 · G-F 0/16 · G-W 0/23 · Framework 0/9 · Qual 0/18.**
- Ledger: `port-progress.json` frozen at baseline 1. It gets an additive field `"status": "historical; frozen
  2026-11-13; progress = ROADMAP.md boxes"`; `report-progress.py` prints it; the 100-milestone assert stays.

## Order + dependencies
- Now: lanes busy (15h, 15s2, 3b3). Research lane: E-A design, FW-B approval, E-M / E-T / E-CSS docs.
- Next free build lanes: GAP-G1 and E-L. Both are new files only, so no conflicts.
- Sync point (all three in-flight branches merged) → E-R → H0 (lead). Then:
  - lane A: 1.5H2 → 1.5H3 → 4B;
  - lane B: GAP-S → GAP-S4 → E-T;
  - lane C: 2A → A11Y-N → E-A1 → E-A2.
- G-W items fill lanes after G-F items.
- Framework early start (approved):
  - FW-C ← FW-B approved + E-L;
  - FW-E ← FW-B + E-A design.
- Rest of the framework track:
  - FW-A ← E-A2 (fixture runtime);
  - FW-D ← G-F;
  - FW-F ← FW-D, FW-E, FW-A, Q2;
  - FW-A11Y ← FW-F + E-A11Y2;
  - FW-I ← G-W + FW-G + FW-A11Y.
- Engine-internal dependencies:
  - E-M ← 2.5B; E-T ← GAP-S; 2.5A ← 2A; 2.5C ← 2.5A;
  - GAP-S4 never concurrent with 2A / 2.5A (`style/*`);
  - GAP-T ← H2 step 6 + A11Y-N3;
  - 1.5P ← 1.5H3; 4A last.

## Conflicts with existing decisions (flagged, not resolved; default in brackets)
- K1: F10 (`framework-direction.md:28`) "GPUI core work continues unchanged" ↔ fork direction. [reword]
- K2: F16 (`:33`) "UIA provider … FW-A11Y after FW-F" ↔ user request: UIA provider in the engine track.
  [E-A11Y1/2 in G-W; FW-A11Y keeps the slice probe + AT checks]
- K3: drift tracking:
  - Keep it: `framework-direction.md:115-116` (record upstream pin per module, periodic diff audit) and waves `:149`.
  - Drop it: waves `:12` "No drift tracking" and 1.5U "drift tooling DROPPED".
  - [direction wins, Risks line reworded]
- K4: `framework-abi.md:246-250,294` (`src/framework/abi/*`, `include/gpui_ui/ui.h`, `ui_`, `gpui_c3_ui.dll`) ↔
  layer rule + Ptah name. [split per §E-A; `ptah_`, `ptah.dll`, `include/ptah/ptah.h`]
- K5: `api-gaps-w15.md:37` cites `src/framework/style/css_parse.c3`, which does not exist and sits in the wrong
  layer. [→ `framework/compiler/style/css_parse.c3`, planned]
- K6: C6 "platform-boundary refactor = first framework step" ↔ engine owns platform. [engine LATER, trigger second
  OS; a11y seam inside E-A11Y1]
- K7: `port-progress.json:8` revision policy + waves gate item 5 ("v2 rescope approved by user") ↔ swap to boxes.
  [freeze, no rescore; user approval of this plan = the rescope]
- K8: 48 h target (`ROADMAP.md:43-46`, gate doc `:10-14`, `SPEC.md:17`) ↔ global "ignore dev time" rule + waves
  `:5`. [drop from ROADMAP / gate doc; SPEC.md is user-owned → lead asks]
- K9: `framework-direction.md:78` "FW-D/FW-F still wait for the gate" ↔ G-F / G-W split. [FW-D waits for G-F only]
- K10: C3 (user: implement RTL / vertical / blend, no rescope) ↔ foundation test (no FW-F or proof-app consumer for
  RTL / vertical). [KEEP per user, G-W, not G-F; user may move them to LATER] → user 2026-11-13: postponed (LATER)
- K11: `accessibility.md:230-234` Q12-Q14 ↔ backlog Q12 (image) / Q13 (App facade). [renumber Q14, Q14a, Q14b, Q15,
  Q16]
- K12: C7 "keep 64-object capacities" ↔ E-A growable handle table. [C7 = internal stdx lease registries only]
- K13: A12 `debug_a11y_dump` "appended to FW-A table" ↔ engine owns a11y. [engine table]
- K14: gate doc `:22` "native handlers … without loading a script engine" and `:23` "optional scripting" ↔ F1.
  [drop the script wording]

## Open calls (defaults taken)
- C9: two gates G-F / G-W; FW-D waits for G-F.
- C10: progress = box counts; ledger frozen; no percentages.
- C11: E-R renames string identifiers only. Kept: C3 module roots, vendored patch markers, binary test-font family
  names.
- C12: platform-boundary refactor = engine LATER (second OS).
- C13: E-A split with provider registration via framework `@init`; prefix `ptah_`.
- C14: framework C3 root `fw`. Engine public API = allowlist JSON, not facade modules. Facades become LATER
  (trigger: allowlist > 25 modules, or internal churn breaks the framework twice).
- C15: E-L checks C3 + host include paths only.
- C16: ROADMAP.md replaced wholesale. Old text = `git show 4aa5b96:ROADMAP.md`; no copy kept.
- C17: E-CSS rows trimmed at design to what the Lumen / Ember references use.
- C18: E-D approved by user 2026-11-13 → G-W box; D2 also trims wgpu features (D3D12 + Vulkan only) to cut size.
- C19: E-R sync point pauses new lane starts for about one session.
- C20: 2B-2 BUTTON_LAYOUT and the window bell forwarder → DROP (Linux decoration layout / app bell already done).

## Edit list

### A. ROADMAP.md: replace lines 1-1137 with:
```markdown
# Ptah roadmap

Ptah = one repo, two layers (user 2026-11-13). **Engine** (`src/`, `native/`): fork of Zed GPUI at f0d896f2, own
direction, full GPU-driven native UI foundation; upstream = idea source, no parity goal. **Framework** (`framework/`):
markup + expressions + CSS subset + host code-behind over the C ABI; engine public API only; engine never imports
framework (E-L). Status: [STATE.md](STATE.md). Engine item detail: [waves](docs/windows-gate-waves.md). Gates + triage:
[gate doc](docs/windows-framework-gate.md). Plan: [two-track-plan](docs/architecture/two-track-plan.md). Git = log.

Progress (`tools/roadmap-progress.py`): Engine 14/55 · G-F 0/16 · G-W 0/23 · Framework 0/9 · Qual 0/18.
Box = one wave item / design-doc phase; ticked when merged with checks green + reviewer PASS. Qual ticked only after
user run recorded. LATER = Backlog, no box. No percentages.

## Engine track
### E0 done
- [x] 0A renderer failure latches
- [x] 0B tooling paths, field-wise cache key, flag restore
- [x] 0C vendored stdx, pinned gpui_windows sources, -Profile
- [x] 1A native bounds/activation producers
- [x] 1B keyed element state, with_animation
- [x] 1C pattern backgrounds, bilinear image sampler
- [x] 1.5C async bridge, idle tasks, block_with_timeout, realtime threads
- [x] 1.5A hit-testing, pointer capture, tooltips
- [x] 1.5F keymap gaps
- [x] 1.5S AccessKit SetValue hardening (vendored)
- [x] 1.5W directory c3c inputs, strict fp-math
- [x] 2B-1 App facade part 1
- [x] 3B-1 image decode seam
- [x] 3B-2 bounded image file read
### E1 capacity + framework-facing core (G-F)
- [ ] 1.5S2 AccessKit consumer guards (in flight w15/15s2)
- [ ] 1.5H element tree capacity (in flight w15/15h)
- [ ] 1.5H2 NodeData slimming — node-storage.md
- [ ] 1.5H3 Scene capacity — scene-capacity.md
- [ ] GAP-G1 colour helpers — api-gaps-w15.md step 1
- [ ] GAP-S state styles H0+S1-S3 — api-gaps-w15.md steps 2-5
- [ ] A11Y-N a11y hooks N1-N4 — accessibility.md NOW 1-4
- [ ] 2A text-style cascade — text-style-cascade.md
- [ ] 1.5M no-copy in-memory fonts
- [ ] 4B memory/frame cost, profile scopes, budget proposal
### E2 boundary (G-F)
- [ ] E-L layer-boundary check
- [ ] E-R rename gpui_c3 → ptah
- [ ] E-A engine API boundary design — engine-abi.md
- [ ] E-A1 export, ptah_get_api, handles, status, threads/post, callbacks, strings, diag
- [ ] E-A2 app/window/pump, plugin registry, provider seam
### E3 proof-app engine features (G-W)
- [ ] 3B-3 ImageCache (in flight w3/3b3)
- [ ] GAP-S4 Refinement SHADOW
- [ ] GAP-W1 vertical wheel → horizontal rows
- [ ] GAP-T static text queries, inline links, keyboard/a11y
- [ ] 2B-2 custom window chrome
- [ ] 2.5B blend modes + layer groups — blend-layers.md
- [ ] E-M materials (backdrop blur/saturate, fallback, reduced transparency)
- [ ] E-T style transitions
- [ ] E-CSS gradients multi-stop/radial, per-side border colour, justify around/evenly, baseline
- [ ] 1.5P path coverage renderer — path-coverage.md
- [ ] 1.5V Levien shadow, placement on active display
- [ ] 1.5T complex-script line breaks
- [ ] 2.5A RTL direction — layout-direction.md
- [ ] 2.5C vertical writing modes — writing-modes.md
### E4 hardening + release (G-W)
- [ ] 1.5U attribution cleanup
- [ ] 4C PNG/QOI ByteCursor, guarded test allocator
- [ ] E-A11Y1 UIA actions (5A), a11y capacity, platform seam, publish measure
- [ ] E-A11Y2 UIA text pattern + UIA probe on workbench
- [ ] 5C packaging + third-party notices
- [ ] E-D single ptah.dll: one Rust crate → wgpu from source (D3D12 + Vulkan only) → static ptah.dll (§E-D)
- [ ] E-SB startup + idle budgets: cold start to first frame, idle private/WS/GPU memory; pipeline cache / warm-up if over budget (wgpu cost check)
- [ ] 4A workbench exercises every KEEP feature
### E5 non-gate (before second OS)
- [ ] 1.5L Linux portable lane
- [ ] TXT text stack S1-S8 — text-stack.md
### Gates
- [ ] G-F framework-runtime gate → unlocks FW-D
- [ ] G-W Windows engine gate → unlocks FW-I, public release

## Framework track
- [ ] FW-B language spec approved — framework-language.md
- [ ] FW-C compiler front end + bundle writer (early; after FW-B, E-L)
- [ ] FW-E generators C/C3/C++ (early; after FW-B, E-A design)
- [ ] FW-A host surface over engine ABI — framework-abi.md (after E-A2)
- [ ] FW-D runtime: validation, VM, store, keyed patches, a11y N5-N7 (after G-F)
- [ ] FW-F vertical slice + a11y N8; budgets gate-blocking
- [ ] FW-G dev loop: hot reload, inspector, CLI, LSP
- [ ] FW-A11Y slice a11y: UIA probe on slice, inspector pane, Q14-Q16
- [ ] FW-I design proofs: Lumen, Ember & Ash (after G-W)
Conditional, uncounted: FW-H AOT (only if FW-F/FW-G profiling shows VM cost).

## Qualification (user-run; docs/human-check-backlog.md)
- [ ] Q2 real IME, emoji panel, clipboard (G-F)
- [ ] Q1 · [ ] Q3 · [ ] Q5 · [ ] Q6 · [ ] Q7 · [ ] Q9 · [ ] Q10 · [ ] Q10a · [ ] Q10b · [ ] Q11 · [ ] Q12 · [ ] Q13 (G-W)
- [ ] Q14 · [ ] Q14a · [ ] Q14b · [ ] Q15 · [ ] Q16 (FW-A11Y)


## Backlog (LATER [trigger])
- 3A touch/pen/gestures, touch_event, OngoingScroll filter [touch hardware Q4 or proof-app touch target]
- ELEMENT-08 variable-list range reuse [FW-F 10k-list profile shows rebuild cost]
- Native Win32 menu bar [proof app asks; F15 opt-in]
- CORE-10 residue: window_stack, add_recent_document, on_open_urls/url scheme, on_app_restart [proof-app need]
- 2C residue: executor scoped/Scope, to_send, Subscription join/new [FW-D background work]
- api-gaps-w15.md §Follow-ups [per item]
- CSS transform, z-index, named grid areas, @keyframes, @container authoring [proof-app screen needs]
- 3C ShelfCursor dedupe [next atlas change] · 5B notify dedupe [next notify change]
- Platform boundary (renderer owns window, input via renderer) [second OS]
- MAC-01..05, LINUX-01..05, A11Y-04 [G-W + FW-F done]
- Q4 touch/pen, Q8 visible driver loss [hardware / optional]
- Engine facade modules [allowlist > 25 or churn]
- Done-item follow-ups: waves §Items "Done, open follow-ups"

## Sign-off
G-F
- [ ] Frozen `gate-f`: check-runtime -Wave, check-portable -Unchecked -Wave, build-prototype -Wave --headless
  --hidden-verify, check-native-close-callback -Wave, compile_fail, tests/tools, Vulkan + D3D12 pixels,
  check-layers, check-fp-math
- [ ] 100k-node budget (node-storage.md) + 100k-quad DX12 pixels (scene-capacity.md) green
- [ ] 4B numbers recorded: startup, idle wakes/CPU, private/WS/GPU memory, frame p50/p95
- [ ] Manual: user sets thresholds (C4); Q2 recorded; unqualified list reviewed
G-W
- [ ] Frozen `gate-w`: all G-F commands + check-native-accessibility + UIA probe + package-prototype
- [ ] Budgets within thresholds vs G-F baseline
- [ ] Manual: Q1, Q3, Q5-Q7, Q9-Q13 recorded; workbench visible review; platform-boundary decision recorded;
  unqualified list explicit
```

### B. docs/windows-framework-gate.md: replace lines 1-42 with:
```markdown
# Engine gates and triage

Plan: [two-track-plan.md](architecture/two-track-plan.md). Boxes, progress, sign-off: [ROADMAP.md](../ROADMAP.md).
Test: serves FW-F slice or FW-I proof apps (Lumen = VeryaOS, Ember & Ash = Vortex) or mandatory (legal, security,
user decision) → KEEP; real need, no consumer yet → LATER + trigger; parity-only → DROP.

## Gates
- **G-F** → unlocks FW-D. Tree/Scene capacity for 100k nodes, state styles, text cascade, a11y hooks, engine ABI,
  layer check, rename, memory/frame baseline, real IME (Q2).
- **G-W** → unlocks FW-I + public release (with FW-A11Y). G-F + images, chrome, blend layers, materials, transitions,
  shadows, paths, RTL/vertical (user C3), UIA provider, packaging/notices, Q1-Q13.
- No gate = "Windows port complete". Other OS after G-W + FW-F. Unexecuted qualification listed, never passed.
- Engine resources keep explicit lifetimes; runtime checks stay on in optimized builds.

## Stages (old table)
| Stage | Call | Reason |
|---|---|---|
| Windows core feature closure | KEEP → G-F + G-W item lists | parity wording ("remaining core behaviors") dropped |
| Working-prototype gate | KEEP → G-W sign-off | FW-F budgets gate-blocking (framework-direction.md FW-F) |
| First framework vertical slice | KEEP = FW-F | no script engine at all (F1) |
| Authoring + design proofs | KEEP → FW-G + FW-I; scripting DROP | F1 |
| Other OS parity | LATER | after G-W + FW-F; text stack + 1.5L keep portability |
| 48 h target | DROP | expired; time not a planning input |

## Ledger milestones (port-progress.json, frozen baseline 1)
| Id | Call | Reason / where |
|---|---|---|
| CORE-09 | KEEP | code done (1A); Q1 G-W |
| CORE-10 | KEEP part | 2B-1 done; tier-3 chrome 2B-2 G-W (F15 custom chrome); residue LATER |
| ELEMENT-08 | LATER | partly shipped; range reuse on FW-F list profile |
| ELEMENT-10 | KEEP done | 1B |
| LAYOUT-07 | KEEP G-F | 2A; cross-component text inheritance (FW-B CSS table) |
| LAYOUT-08 | DROP | criterion review only; named areas in Backlog |
| LAYOUT-09 | KEEP G-W | 2.5A/2.5C per user C3 |
| LAYOUT-10 | DROP | review only; perf → 4B |
| INPUT-07 | LATER | 3A touch; buttons/cursors done |
| INPUT-09 | KEEP | Q5 G-W |
| INPUT-10 | KEEP G-F | Q2; F17 IME hard requirement in FW-F |
| TEXT-09 | DROP | review only; integration in 4A |
| TEXT-10 | KEEP | Q5 G-W |
| RENDER-05 | KEEP G-W | 1.5P path AA (icons); review part DROP |
| RENDER-07 | KEEP done | 1C; multi-stop/radial → E-CSS |
| RENDER-09 | KEEP G-W | 2.5B; layers base for E-M materials (Lumen) |
| RENDER-10 | KEEP | 0A/1C done; 3B-3 G-W; Q8 LATER |
| ASYNC-08/09 | KEEP done | 1B; CSS transitions → E-T G-W |
| ASYNC-10 | KEEP done | w1/async; residue LATER |
| WINDOW-04 | KEEP part | Q6 dialogs/prompts (F15 native dialogs); Win32 menu bar LATER |
| WINDOW-05 | KEEP | Q1 + Q9 G-W |
| A11Y-02 | KEEP G-W | E-A11Y1 (F16) |
| A11Y-04 | LATER | other-OS adapter; seam in E-A11Y1 |
| A11Y-05 | KEEP | Q3 G-W; slice Q14-Q16 FW-A11Y |
| TOOLS-03 | KEEP | profile scopes 4B G-F; inspector FW-G over engine dumps |
| TOOLS-04 | KEEP G-W | 5C notices + Q7; budgets 4B; E-D proposed |
| TOOLS-05 | DROP | audit stopped 2026-11-13 |
| MAC-01..05, LINUX-01..05 | LATER | other-OS phase |

## Wave items W1.5-W5
| Item | Call | Reason |
|---|---|---|
| 1.5B/C/D/E/G | per api-gaps-w15.md §Re-rank | KEEP G1, S1-S4, W1, T1-T3; rest DONE/LATER/DROP there |
| 1.5S2 | KEEP G-F | client-triggerable abort/hang (security) |
| 1.5H/H2/H3 | KEEP G-F | FW-D/FW-F 100k nodes |
| A11Y-N1..N4 | KEEP G-F | F16 hooks; FW-F a11y golden; 10k row semantics |
| 2A | KEEP G-F | text cascade; carries direction for 2.5A |
| 1.5M | KEEP G-F | FW-F memory budget; bundled fonts F15 |
| 4B | KEEP G-F | FW-F budgets need baseline + profile scopes |
| E-L/E-R/E-A | KEEP G-F | layer rule; name; engine-owned ABI |
| 2B-2 tier-3 chrome | KEEP G-W | F15 custom chrome; Lumen shell |
| 2B-2 menu bar | LATER | F15 opt-in, no consumer |
| 2B-2 BUTTON_LAYOUT, window bell forwarder | DROP | Linux decoration layout / app bell done (C20) |
| 2B residue (urls, recent docs, window_stack, on_app_restart) | LATER | no FW/proof consumer |
| 2C residue | LATER | trigger FW-D background work |
| 2.5A, 2.5C | KEEP G-W | user C3 (K10) |
| 2.5B | KEEP G-W | user C3; base of E-M |
| E-M, E-T, E-CSS | KEEP G-W | Lumen materials/motion tokens; CSS table ◐ rows |
| 3A | LATER | no touch target yet |
| 3B-3 | KEEP G-W | proof-app images |
| 3C | LATER | ShelfCursor dedupe; FlatMap staging folds into 1.5H3 step 3 if same path |
| 4A | KEEP G-W | integration harness |
| 4C | KEEP G-W | untrusted image bytes (security) |
| 5A | KEEP G-W | → E-A11Y1 |
| 5B | LATER | maintenance |
| 5C | KEEP G-W | Apache/wgpu notices mandatory |
| gate1 freeze | replaced | gate-f / gate-w freezes |
| 1.5P, 1.5V, 1.5T | KEEP G-W | path AA, material shadows, Thai/Lao breaks (F15) |
| 1.5U | KEEP G-W | attribution mandatory |
| 1.5L, text stack | KEEP non-gate | LP64 drift, F15 goldens; before second OS |
| Phase B: inspector | → FW-G | framework dev tool over engine dumps |
| Phase B: TOOLS-05, REVIEW items | DROP | parity bookkeeping |
| Phase B: platform boundary | LATER | second OS (C12) |
```

### C. docs/windows-gate-waves.md
- **L1-5** → replace with:
  ```markdown
  # Engine track: item detail (Windows first)

  Status: engine detail 2026-11-13. Boxes + progress: ROADMAP.md. Gates + triage: windows-framework-gate.md.
  Pinned GPUI f0d896f2 at `.local/gpui-pinned/crates/gpui` (+ `gpui_windows`, 0C).
  ```
- **L7-14** → replace with:
  ```markdown
  **Direction (user 2026-11-13): fork, own direction; Ptah = engine + framework.** Pin f0d896f2 = fork point.
  - Gates G-F / G-W (two-track-plan.md). Triage in the gate doc.
  - Upstream after pin = idea source; adopt on merit (kept: 1.5P, 1.5V, #66811 → 4B). No drift tracking, no
    per-module upstream pins.
  - API parity audit stopped; gaps ranked in api-gaps-w15.md.
  - Redesign allowed with reason + design doc. Apache-2.0 attribution + notices mandatory.
  ```
- **L16-48** (Gap table) → delete. Replacement line: `Triage: windows-framework-gate.md.`
- **L53-55** → append `config/engine-public-modules.json`, `STATE.md` to the lead-only list.
- **After L60** → add:
  `- After E-L lands: python -I tools/check-layers.py in focused + full checks. Framework lanes own framework/**,
  tests/framework/** only.`
- **L69-151** → replace with the block below. `<<Lnn>>` = paste that existing line unchanged, minus its leading
  indent, prefixed with `- `.
  ```markdown
  ## Items (boxes in ROADMAP.md)

  **Done, open follow-ups (LATER unless noted)**
  - 1.5A: tooltip as own layout root (upstream `layout_as_root`) lifts list/CachedView/container-query/Frame.layout
    refusals; cursor/drag occlusion gaps.
  - 1.5F: new_with_mapper fallback on INVALID_MAPPING (or mark partial); unify load CAPACITY faults; accept test at
    4 keystrokes; NamedKeymap.add_key_binding meta/action_input → BindingInfo; port-map section.
  - 1.5S: poisoned-lock unwraps + full COM string marshal before cap → E-A11Y1; vendored LICENSE CRLF hashes → 1.5U.
  - 2B-1: M1 facade_users counter race with Apps on two threads [multi-App]; M2 second Runtime reuses notifier
    identity; shared response queue drops other Runtime's responses (documented).

  **G-F**
  - <<L131>>
  - <<L102>>
  - <<L103>>
  - <<L104>> 3C FlatMap glyph staging folds into step 3 if same path (lead check).
  - GAP-G1/S/S4/W1/T: api-gaps-w15.md §Steps + §Lanes.
  - A11Y-N: accessibility.md NOW 1-4 (GPUI-core only; N2 after 1.5H); N5-N8 ride FW-D/FW-F.
  - 2A text-style cascade (LAYOUT-07; text-style-cascade.md, 7 steps; must accept direction/writing-mode).
  - <<L135>>
  - 4B memory/frame cost (per-poll 379 KB alloc, per-row layout tree, atlas re-upload) + profile scopes, A/B vs wave
    12; upstream renderer perf PRs #66806/07/10/11/98 + #66811 after measurement; output = budget proposal (C4).
  - E-L, E-R, E-A, E-A1, E-A2: two-track-plan.md.

  **G-W**
  - 3B-3 ImageCache (image-cache.md; Img fallback/loading, ObjectFit ScaleDown/None, Svg data/external/transform).
  - 2B-2 custom chrome: start_window_move/resize, decorations, insets, window_controls, show_window_menu,
    request_attention.
  - <<L111>>
  - <<L112>>
  - <<L113>>
  - <<L114>>
  - E-M materials, E-T transitions, E-CSS gaps: design docs first (research lane); inputs framework-language.md
    CSS table + docs/reference/veryaos/docs/Materials.md + Vortex reference.
  - <<L141>>
  - <<L142>>
  - <<L133>>
  - <<L140>> Also `.gitattributes -text` for vendored LICENSE blobs.
  - 4C PNG/QOI via stdx ByteCursor (security) + guarded allocator for test builds.
  - E-A11Y1/2: accessibility.md §Steps FW-A11Y 1-3, 5-6 (engine half; probe on workbench) + 5A real-UIA
    Focus/SetTextSelection/ScrollIntoView; step 8 only on Q evidence; slice probe stays FW-A11Y.
  - 5C packaging notices. 4A workbench integration last.

  **Non-gate**
  - <<L126>>
  - <<L124>>
  - <<L145>>

  **E-D** single ptah.dll (two-track-plan.md §E-D), user approved 2026-11-13, after E-R + E-A1.

  **Framework early start (user 2026-11-13):** FW-C after FW-B approved + E-L; FW-E after FW-B + E-A design. No
  engine files touched.
  ```
- **L153-161** (Gate checklist) → replace with:
  ```markdown
  ## Gates
  G-F / G-W: windows-framework-gate.md. Sign-off: ROADMAP.md §Sign-off.
  ```
- **L170** (C6) → replace with:
  `- C6 platform-boundary refactor = engine LATER (second OS); a11y seam in E-A11Y1 (changed 2026-11-13, plan C12).`
- **After L172** → add: `- C9-C20: two-track-plan.md §Open calls.`

### D. STATE.md (new)
```markdown
# Ptah status
Current: engine E1/E2. In flight: w15/15h 1.5H, w15/15s2 1.5S2, w3/3b3 3B-3. Research: E-A design
(engine-abi.md split), FW-B approval, E-M/E-T/E-CSS docs.
Next:
1. Free build lane → GAP-G1 (api-gaps-w15.md §Steps 1), then E-L (two-track-plan.md §E-L).
2. All three merged → sync point → E-R (§E-R); no branch open.
3. After E-R → H0 (lead) → lanes A 1.5H2→1.5H3→4B · B GAP-S→GAP-S4 · C 2A→A11Y-N→E-A1.
Open: C9-C20 (two-track-plan.md); E-D awaiting OK; K1-K14 conflicts to confirm.
Paths: ROADMAP.md, docs/windows-gate-waves.md, docs/windows-framework-gate.md, docs/architecture/.
Gotchas: unlink .local junction before git worktree remove; lead-only files in waves §Rules.
```

### E. Follow-up edits (lead, or E-A step)
- `framework-direction.md`:
  - `:28` F10 → "Engine = C3 fork of GPUI at f0d896f2, own direction; framework uses only engine public API (E-L)."
  - `:33` F16 "Later: … FW-A11Y after FW-F" → "Later: UIA provider + text pattern = engine E-A11Y1/2 (G-W); slice
    probe + AT checks = FW-A11Y after FW-F; both block FW-I and public release."
  - `:74` heading → "(framework track; FW-D after G-F, FW-I after G-W)".
  - `:76-78` add "+ E-L landed"; "FW-D/FW-F still wait for the gate" → "FW-D waits for G-F".
  - `:80-81` FW-A → "host surface over engine ABI (E-A engine-abi.md)".
  - `:94-95` FW-A11Y → "slice a11y: UIA probe on slice, inspector pane, Q14-Q16".
  - `:115-116` → "Upstream drift accepted (fork); adopt on merit; no drift tracking."
- `framework-abi.md`: status line notes the split. File map `:246-250` and D1 `:294` per K4 (in E-A step).
- `api-gaps-w15.md:37` path per K5.
- `accessibility.md:230-234` Q renumber per K11; `:258` A12 → engine table.
- `human-check-backlog.md`: add Q14-Q16 rows.
- `docs/README.md:9` "planning ledger" → "roadmap + progress".
- `port-progress.json` `status` field.
- SPEC.md 48 h text (`:17`): ask the user.

## Steps (one session each)
1. [S] `tools/roadmap-progress.py` (stdlib) + `tests/tools/test_roadmap_progress.py` fixtures. Cases: ticked,
   unticked, qual, gate tags, uncounted conditional, malformed box → error, stale header → `--check` red. Plus
   `port-progress.json` status field and `report-progress.py` printing it.
   Check: tests green; mutating the header makes `--check` red.
2. [S] Lead applies edits A-D (+ E where lead-only).
   Check: `roadmap-progress.py --check` prints `Engine 14/55 · G-F 0/16 · G-W 0/23 · Framework 0/9 · Qual 0/18`;
   `git grep -n -E '62%|69%|48 ?h' ROADMAP.md docs/windows-framework-gate.md` empty; every doc path named in
   ROADMAP exists.
3. [O] E-A design `engine-abi.md` + `framework-abi.md` rescope + allowlist v1 candidates. Research lane; security
   review section.
   Check: reviewer high; every framework-abi §Security item has exactly one owner.
4. [O] E-L: script + `tests/tools/layers/{ok,r1..r9}` fixtures + wire into `check.ps1`.
   Check: each fixture red with its exact rule id; ok fixture (incl. allowlisted `import x @norecurse`) green;
   master clean; mutation "recursion off" turns the r4 fixture green → test red; full-repo scan time recorded.
5. [S] E-R at the sync point per §E-R. Check per §E-R.
6. [O] E-M / E-T / E-CSS design docs (research lane).
   Check: ≤ 7 steps each; consumer cited (reference file:line); security point stated.
7. [O] E-D design, only after the user's OK.

## Verification
- Plan-level: steps 1-2 checks.
- E-L and E-R: as above. No qualification claimed. Gates tick only via ROADMAP §Sign-off.

## Format / bump plan
- Nothing persisted by this plan.
- `port-progress.json`: additive `status` field, schema 1 unchanged, data frozen.
- `config/engine-public-modules.json` v1: append-only; removing a module = version bump + framework fix in the same
  commit.
- ROADMAP box grammar = script input; grammar change → script + doc in one commit.
- E-R kernel exports keep version suffixes. The engine↔kernel ABI is private, so no bump; facts tests regenerated.
- Env-var, window-class and UIA-property renames are produced and consumed by the same binary → no compatibility
  shim.
- C ABI v1.0 not shipped → `ptah_` fixed before freeze, no bump.

## Security review points
- E-A design + E-A1/E-A2 (high): untrusted host input.
- E-A11Y1/2 (high): UIA input from other processes.
- 4C (high): untrusted image bytes.
- E-D (high): supply chain + export surface.
- E-R: restart env vars renamed producer + consumer together, tested; no new boundary.
- E-L, E-M, E-T, progress script: no trust boundary.
