# Ptah roadmap

Ptah = one repo, two layers (user 2026-11-13). **Engine** (`src/`, `native/`): fork of Zed GPUI at f0d896f2, own
direction, full GPU-driven native UI foundation; upstream = idea source, no parity goal. **Framework** (`framework/`):
markup + expressions + CSS subset + host code-behind over the C ABI; engine public API only; engine never imports
framework (E-L). Status: [STATE.md](STATE.md). Engine item detail: [waves](docs/windows-gate-waves.md). Gates + triage:
[gate doc](docs/windows-framework-gate.md). Plan: [two-track-plan](docs/architecture/two-track-plan.md). Git = log.

Progress (`tools/roadmap-progress.py`): Engine 25/69 · G-F 9/20 · G-W 2/24 · Framework 2/11 · Qual 0/15 · Steps 9/40.
Box = one wave item / design-doc phase; ticked when merged with checks green + reviewer PASS. Qual ticked only after
user run recorded. LATER = Backlog, no box. No percentages. Steps nest under an item (two-space indent) once its first
step merges; the item box ticks when all steps are done.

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
- [x] 1.5S2 AccessKit consumer guards
- [x] 1.5H element tree capacity
- [ ] 1.5H2 NodeData slimming — node-storage.md
- [ ] 1.5H3 Scene capacity — scene-capacity.md
- [x] GAP-G1 colour helpers — api-gaps-w15.md step 1
- [ ] GAP-S state styles H0+S1-S3 — api-gaps-w15.md steps 2-5
- [ ] A11Y-N a11y hooks N1-N4 — accessibility.md NOW 1-4
  - [x] N1 a11y-dump/1 text + JSON dump
  - [ ] N2 overflow policy (A6), tree.c3 commit hook (after 1.5H3)
  - [ ] N3 builtins EXPAND/COLLAPSE/SCROLL_INTO_VIEW + element CLICK (A3)
  - [ ] N4 virtual/keyed row semantics, focused-row pin (A5)
- [ ] 2A text-style cascade — text-style-cascade.md
- [x] 1.5M no-copy in-memory fonts
- [ ] E-SB-A startup/idle measurement: trace, wake counters, GPU memory, floor probes, harness, baseline — engine-startup-idle-budgets.md SB1-SB6 (before 4B)
  - [ ] SB1 StartupTrace + process-creation anchor
  - [ ] SB2 LoopCounters + `--production-wait` idle mode
  - [ ] SB3 GPU memory + cycles in process_memory.c; MEMORY_STAGE; WGPU_REPORT
  - [x] SB4 P-dx + P-wg probes, same log schema
  - [ ] SB5 Harness + lib + budgets.json + fixtures
  - [ ] SB6 Attribution run sb0 on master (post E-R / D0); -Report
- [x] E-SB-L4a wgpu maxNonSamplerBindings in engine + floor probe, A/B (−30 MiB; no patch; after E-R) — engine-startup-idle-budgets.md L4a
- [ ] 4B memory/frame cost, profile scopes, budget proposal
### E2 boundary (G-F)
- [x] E-L layer-boundary check
- [x] E-L2 check-layers in focused + frozen-wave checks — owner: next build lane (E-L follow-up)
- [x] E-R rename gpui_c3 → ptah
- [x] E-A engine API boundary design — engine-abi.md
- [ ] E-A1 export spike, ptah_get_api, handles, app core, status, diag, strings, callbacks, post — engine-abi.md steps 1-3
- [ ] E-A2 windows/run, provider seam, plugin registry, allowlist abi::*, C3 host; host-loop hooks (wait source,
  watch, pump(0), HOST_DRIVEN) + reserved role/scale/surface fields — engine-abi.md steps 4-6, os-shell.md §3
- [ ] E-A3 public C3 surface snapshot + module sweeps, allowlist fill (before FW-D) — engine-abi.md steps 7-9
### E3 proof-app engine features (G-W)
- [x] 3B-3 ImageCache
- [ ] GAP-S4 Refinement SHADOW
- [ ] GAP-W1 vertical wheel → horizontal rows
- [ ] GAP-T static text queries, inline links, keyboard/a11y
- [ ] 2B-2 custom window chrome
- [ ] 2.5B blend modes + layer groups — blend-layers.md
- [ ] E-M materials (backdrop blur/saturate, fallback, reduced transparency) — engine-materials.md M1-M7 + blur-region hook
  M6b (os-shell.md R-6)
  - [ ] M1 Scene + UI, CPU only: Material, Backdrop records, mode-10 quad, validation
  - [x] M2 Math + CPU twin: material_math.c3, material_reference.c3
  - [ ] M3 Renderer chain: material.wgsl, fs_backdrop, lazy pipelines (needs 2.5B step 2)
  - [ ] M4 Batching, nesting, groups, deferred
  - [ ] M5 Fallback + reduced transparency
  - [ ] M6b Blur-region hook (os-shell.md R-6)
  - [ ] M6 Window ACRYLIC
  - [ ] M7 Gate
- [ ] E-T style transitions — engine-css-transitions.md phase B
- [ ] E-CSS gradients multi-stop/radial, per-side border colour, justify around/evenly, baseline — engine-css-transitions.md phase A
- [ ] 1.5P path coverage renderer — path-coverage.md
- [x] E-RHI design: own thin GPU layer, Slang, D3D12 + DComp; Vulkan vs D3D12 floor probes — gpu-rhi.md
- [ ] E-RHI1 core: Slang toolchain + migration, D3D12 device, DComp present, quad/sprite/subpixel, recovery; pixels =
  wgpu oracle — gpu-rhi.md R1.1-R1.7 (parallel with 1.5P / 2.5B / E-M; user 2026-11-13: start early); Target/Fence
  kinds, ADOPT desc reserved, API-neutral backend table (os-shell.md R-5, R-17, R-18)
  - [x] R1.1 Shader toolchain: slangc + dxc pins, build-shaders.py (security review)
  - [ ] R1.2 Migrate quad + subpixel to Slang; wgpu renderer consumes SPIR-V
  - [ ] R1.3 RHI core + D3D12 device
  - [ ] R1.4 Pipelines + passes
  - [ ] R1.5 Presentation: DComp swapchain, premul, waitable, resize, occlusion
  - [ ] R1.6 Recovery + multi-window
  - [ ] R1.7 Phase end: rhi1 vs wg A/B, B1-B9 eval, gates, security review
- [ ] E-RHI1b feature pipelines (1.5P, 2.5B, E-M as each lands), timestamps, cache-if-over, ship switch (wgpu →
  test-only on Windows) — gpu-rhi.md R2.1-R2.6
- [ ] 1.5V Levien shadow, placement on active display
- [ ] 1.5T complex-script line breaks
### E4 hardening + release (G-W)
- [ ] 1.5U attribution cleanup
- [ ] 4C PNG/QOI ByteCursor, guarded test allocator
- [ ] E-A11Y1 UIA actions (5A), a11y capacity, platform seam, publish measure
- [ ] E-A11Y2 UIA text pattern + UIA probe on workbench
- [ ] 5C packaging + third-party notices
- [ ] E-D single ptah.dll: one Rust crate → static ptah.dll (§E-D); wgpu-from-source + MemoryHints backport (L4)
  dropped 2026-11-13 (user: no working around wgpu) → E-RHI1 replaces
- [ ] E-SB-B budget ladder L1-L3 + L4a (only if over); verdict V1-V5 superseded by E-RHI (user 2026-11-13) → R1.7
  regression guards — engine-startup-idle-budgets.md SB7-SB13
- [ ] 4A workbench exercises every KEEP feature
### E5 non-gate (before second OS)
- [ ] 1.5L Linux portable lane
- [ ] E-RHI2 Vulkan backend (Linux, macOS via MoltenVK) vs wgpu oracle; then wgpu test-only everywhere — gpu-rhi.md R3
- [ ] TXT text stack S1-S8 — text-stack.md
- [ ] E-OS1 Wayland driver L1-L3 (evidence for G-W platform-boundary decision) — os-shell.md
- [ ] E-OS2 Linux text/RHI/shell/embed/a11y L4-L8 (after G-W) — os-shell.md
### E6 polish: perf + size pass (non-gate; after E-SB-A, 4B, E-D; user 2026-11-15)
- [ ] P0 perf inventory: one JSON over proof apps (heap + GPU bytes, frame CPU/GPU per phase, bundle bytes per
  component, startup, idle wakes/CPU, input latency); reuse E-SB-A harness + scene-capacity-results.json;
  design doc polish-perf.md
- [ ] P1 memory pass: top measured heap/GPU consumers, A/B vs P0, regression guards
- [ ] P2 frame-time pass: hottest profile scopes (text shaping, atlas upload, batching, layout), A/B vs P0
- [ ] P3 bundle-size pass: per-component size map (ptah.dll/wgpu, Rust a11y, Unicode tables, shaders), LTO/strip/
  opt-size, drop unused; after E-D, E-RHI1b
- [ ] P4 startup + idle + input-latency pass, A/B vs P0
- [ ] P5 CI budget gates: committed budgets per metric, fail on regression
### Gates
- [ ] G-F framework-runtime gate → unlocks FW-D
- [ ] G-W Windows engine gate → unlocks FW-I, public release

## Framework track
- [x] FW-B language spec approved — framework-language.md (user 2026-11-13, U1-U7 defaults)
- [x] FW-BD bundle format doc framework-bundle.md: sections, ISA, validation caps (U5; research lane, before FW-C 8)
- [ ] FW-C compiler front end + bundle writer (early; after FW-B, E-L; step 8 = framework-bundle.md step 7)
  - [x] FW-C1 Lexer + parser for `.uix` to AST with byte ranges (security review)
  - [x] FW-C2 Expression checker: types, optionals, builtins, folding, static cost bound, handlers
  - [ ] FW-C3 Template + interface + a11y checker: schemas, slots, @bind, @foreach key, UI33xx
  - [ ] FW-C4 Dependency graph: read sets, derived DAG, cycles, row scopes, token map
  - [ ] FW-C5 CSS subset parser + support table as data + selector/property/value validation
  - [ ] FW-C6 Manifest + token loader + Lumen tokens.json importer + utility vocabulary (security review)
  - [ ] FW-C7 Cascade to style programs: layers, specificity, order, condition masks, transitions
  - [ ] FW-C8 IR lowering + source maps + `ptah check/build` CLI + JSON diagnostics + bundle writer
- [ ] FW-BI bundle impl: container, vocab, ISA verifier, VM, tables, styles/tokens, load + fuzz — framework-bundle.md
  steps 1-6, 8 (early, B7)
  - [x] FW-BI1 Container core: format, strings, sections, CRC, caps, UI51xx diag (security review)
  - [x] FW-BI2 Vocab: stable ids in primitives.json, generator, drift check vs engine names
  - [x] FW-BI3 ISA table + encoder + verifier (security review)
  - [ ] FW-BI4 Interpreter fw::vm: cells, arena, builtins, fmt, totality, budget, fallback counters
  - [ ] FW-BI5 Section write + decode + validate (TYPE..A11Y); deps derivation; interface hash
  - [ ] FW-BI6 STYL/TOKN/THEM/ASST write + decode + validate; mode index; degrade rules
  - [ ] FW-BI8 Load pipeline fw::bundle::load + 1e6 mutation fuzz + phase-end security review
- [ ] FW-E generators C/C3/C++ (early; after FW-B, E-A design)
- [ ] FW-A host surface over engine ABI — framework-abi.md (after E-A2)
- [ ] FW-D runtime: validation, VM, store, keyed patches, a11y N5-N7 (after G-F)
- [ ] FW-F vertical slice + a11y N8; budgets gate-blocking
- [ ] FW-G dev loop: hot reload, inspector, CLI, LSP
- [ ] FW-A11Y slice a11y: UIA probe on slice, inspector pane, Q14-Q16
- [ ] FW-I design proofs: Lumen, Ember & Ash (after G-W; Lumen proofs = VeryaOS shell bundles: Shelf, Launcher, QS)
Conditional, uncounted: FW-H AOT (only if FW-F/FW-G profiling shows VM cost).

## Qualification (user-run; docs/human-check-backlog.md)
- [ ] Q2 real IME, emoji panel, clipboard (G-F)
- [ ] Q1 · [ ] Q3 · [ ] Q5 · [ ] Q6 · [ ] Q7 · [ ] Q9 · [ ] Q11 · [ ] Q12 · [ ] Q13 (G-W)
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
- Platform boundary (renderer owns window, input via renderer) [second OS; hooks reserved now + L1-L3 spike —
  os-shell.md §3/§4]
- MAC-01..05, A11Y-04 [G-W + FW-F done]; LINUX-01..04 → os-shell.md L1-L8, LINUX-05 = user-run Qual
- Q4 touch/pen, Q8 visible driver loss [hardware / optional]
- Engine facade modules [allowlist > 25 or churn]
- 2.5A RTL direction, 2.5C vertical writing modes — layout-direction.md / writing-modes.md [user postponed 2026-11-13; trigger: proof app or framework needs RTL/vertical]
- Q10, Q10a, Q10b RTL/vertical human checks (docs/human-check-backlog.md) [with 2.5A/2.5C; user postponed 2026-11-13, K10]
- Embedded mode for host engines (Vortex C++ game engine, user 2026-11-13; shares hooks with VeryaOS compositor
  embedding) = E-EMB: HOST_DRIVEN app + EXTERNAL surfaces, adopted device (a1) / shared-handle target (a2), host RHI
  backend table (b') — os-shell.md §2b/§2c [Vortex commits to embedding + its GPU API known; user: long-term, not
  immediate]
- Done-item follow-ups: waves §Items "Done, open follow-ups"

## Sign-off
G-F
- [ ] Frozen `gate-f`: check-runtime -Wave, check-portable -Unchecked -Wave, build-prototype -Wave --headless
  --hidden-verify, check-native-close-callback -Wave, compile_fail, tests/tools, Vulkan + D3D12 pixels,
  check-layers, check-fp-math, check-framework -O1 (skipped by -Wave runs)
- [ ] 100k-node budget (node-storage.md) + 100k-quad DX12 pixels (scene-capacity.md) green
- [ ] 4B numbers recorded: startup, idle wakes/CPU, private/WS/GPU memory, frame p50/p95
- [ ] Manual: user sets thresholds (C4); Q2 recorded; unqualified list reviewed
G-W
- [ ] Frozen `gate-w`: all G-F commands + check-native-accessibility + UIA probe + package-prototype + check-rhi
  (incl. RemoveDevice recovery case)
- [ ] Budgets within thresholds vs G-F baseline
- [ ] Manual: Q1, Q3, Q5-Q7, Q9, Q11-Q13 recorded; workbench visible review; platform-boundary decision recorded;
  unqualified list explicit
