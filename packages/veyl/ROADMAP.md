# Ptah Roadmap (Crux)

Design: [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) (P0 G0 user review gate).
Binding framework specs: [framework-direction.md](docs/architecture/framework-direction.md) (F1–F17),
[framework-contract-draft.md](docs/framework-contract-draft.md),
[framework-language.md](docs/architecture/framework-language.md),
[framework-bundle.md](docs/architecture/framework-bundle.md),
[framework-abi.md](docs/architecture/framework-abi.md),
[accessibility.md](docs/architecture/accessibility.md).
Archived C3 tree: `reference/c3/` (tag `c3-final`; reference only, never linked or ported line-by-line).
Friction log: [docs/crux-friction.md](docs/crux-friction.md) (`P-001..`).

## P0 — G0 Design (User Review Gate)
- [x] **P0.0 Backup & archive C3**: tag `c3-final`, push `master` + tag + `perf/15h3` + `a11y/n3`, archive C3 tree to `reference/c3/`.
- [x] **P0.1 G0 design doc**: `docs/architecture/ptah-design.md` (decisions D1–D10) walked through and approved by user before any Crux code (approved 2026-11-25).

## P1 — Headless Engine (Windows, in-process)
- [x] **P1.0 Package skeleton**: `crux.toml`, `src/` layout, gate script, `crux test` smoke green on `ptah-cc`.
- [x] **P1.1 App, loop, timers, retained `NodeStore`**: `App`, `Window`, `FakeClock`, `TimerHeap`, `HeadlessPlatform`, generational SoA `NodeStore` (~268 B/node hot + cold handles), 4-level dirty bits with layout-boundary containment, dev + release tests green.
- [x] **P1.2 Crux-native Flex + Grid layout (`ptah::layout`)**: Flexbox + Grid + Block + Absolute, multi-slot layout cache, real baselines, dirty subtree pruning, CSS/Taffy conformance tests green (dev + release).
- [x] **P1.3 Text & editing (`ptah::text`)**: `TextBackend` seam, `MockTextBackend` (wrap/baseline/hit-test/strict mode), UTF-8 grapheme/word nav, F17 `EditController` (selection, undo burst grouping, IME composition, F12 `@bind` queue/reject/echo suppression), growable `GlyphAtlas` with graceful epoch reset (Windows DirectWrite COM backend wired behind `TextBackend` in P3).
- [x] **P1.4 Input, a11y hooks & `NullRenderer`**: hit-testing, pointer capture, focus scopes, keymaps/contexts/actions, `A11yNode`/`A11ySnapshot`/`a11y-dump/1` + semantic actions in shared input queue, `NullRenderer` draw/clip/damage validation.
- [x] **P1.5 Bundle validator, VM, store & keyed patches**: `.uib` zero-trust iterative loader (`framework-bundle.md`), Expression ISA v1 VM (totality, budgets, arena), static DAG + `linear BatchTxn`, keyed `list<R>` & virtualized `model<R>`, hot reload.
- [x] **P1.6 P1 headless vertical slice gate**: Counter + `@bind` text input + conditional + 10k virtual list + theme-token switch end-to-end headless; dependent-only eval counters, 0 leaks, OOM rollback, `a11y-dump/1` goldens, 1e6 bundle fuzz.

## P2 — C ABI + Generated Veneers
- [x] **P2.1 C ABI core**: `ptah_get_api` (ENGINE + FRAMEWORK + DEBUG), generational handle table, thread/reentrancy guards, `PtahDiag` ring, `ptah_post` + `app_wait_source` (`os-shell.md R-3`), `include/ptah/{ptah.h,ptah_framework.h}` + `*.abi.json`, `_Static_assert` facts.
- [x] **P2.2 Generated veneers**: metadata-driven generator emitting **C11**, **C++17** (header-only RAII), **Crux** (`c enum` sets, closed `PtahError` enum, typed `Slot`/`Event` enums, RAII `drop fn` handles), and **C#** (`--lang csharp`, `bindings/csharp/Ptah.cs`).
- [x] **P2.3 Multi-host & DLL gate** (object-linked C11, C++17, external Crux, `host_loop.c`, 1M fuzz, and `--deny-panic-from` gate pass; full DLL link activates once Cairn `RF2.a`/`RF2.b` lands): Counter vertical slice driven from C, C++, and Crux hosts; `host_loop.c` wait-source test; 1e6 forged-handle & ABI fuzzing; never-abort reachability gate. Backwards-compatible Framework C ABI `1.1` adds `plugin_register`.

## P3 — Rhift Renderer
- [x] **P3.0 Rhift dependency & Slang shader alignment**: Pure-Crux `rhift` dependency (`../rhift`, locked offline) on `rhift-cc`, 10 Slang shaders (`common`, `quad`, `path_slug`, `composite`, `backdrop_blur_down`, `backdrop_blur_up`) compiled to DXIL (`sm_6_0`) + SPIR-V 1.6 (`spirv-val --target-env vulkan1.3`) with reflection size verification and `@build::embed` blobs in `src/render/shaders.cx`.
- [x] **P3.1 Win32 windowing + `RhiftRenderer<B>` & Desktop Hosts**: Win32 HWND/DPI/`WM_NCHITTEST`/`IMM32`/DirectWrite `TextBackend` (`src/platform/win32/`), `SceneHost` + `Win32DesktopHost<B>` / `LinuxDesktopHost<B>` (`src/render/`), `DamageTracker` (`src/render/backend.cx`), `F-037` resource cache (`src/render/rhift_cache.cx`), and `RhiftRenderer<B>` + `SwapchainSurface<B>` (`src/render/rhift_renderer.cx`: HWND, DComp premultiplied, waitable, Linux XCB/Wayland seams, Headless, idle zero-present gating, 0x0 occluded resize recovery). Verified on `Validated<Null>` (0 hazards), `Faulty<Null>` (40-step OOM sweep + `device_lost` rebuild, 0 HAL leaks), and D3D12 WARP vs Vulkan quad & desktop-host readback (`0` debug messages). *(Note: Rhift swapchains verify surface/latency/present lifecycle; swapchain backbuffer blit awaits Rhift `submit_present`.)*
- [x] **P3.2 Full modern UI paint pipeline**: GPU pixel-readback verification and D3D12 WARP vs Vulkan cross-backend parity (`<= 3/255`, `0` debug messages across Win D3D12, Win Vulkan, and WSL Linux Vulkan) for sparse cold `PaintExt`/`TextExt` CSS properties, rounded rects, per-side & dashed borders, linear & radial multi-stop gradients, Levien analytic box shadows, Slug/GPUI `#66809` SVG/quadratic-Bezier paths, QOI + PNG + Windows `WicDecoder` (BMP/PNG/JPEG) `ImageCache` GPU upload/evict, real DirectWrite & FreeType `GlyphAtlas` A8 rasterization + GPU upload, and strict z-order batching.
- [x] **P3.3 Layers, Kawase blur, `ADOPT` & `FrameGraph`**: Offscreen W3C blend-mode layer stack (`BLEND_NORMAL`..`EXCLUSION`, depth `<= 8`, `composite.slang`), dual-filter Kawase backdrop blur (`backdrop_blur_down` + `backdrop_blur_up` + `reduce_transparency` solid fallback), `ADOPT` external-surface interop (`open_adopted` + `render_into_adopted_texture` roundtrips verified on `Null`, Win D3D12 WARP, Win Vulkan, WSL Linux Vulkan), and `rhift::FrameGraph` transient allocation + dead-pass culling + readback. *(Live DWM visual Mica compositing & dedicated-HW golden frames remain unexecuted/pending.)*

## P4 — Behavior Primitives, `.uix` Compiler & Workbench Parity
- [x] **P4.1 F11 behavior primitives + plugins** *(headless behaviors + end-to-end `@import plugin`/`SITE_PLUGIN` runtime & C ABI 1.1 `plugin_register` done; Win32 `IMM32` bridge wired with Win32 `HWND` slice)*: `text-input` (`behavior::text_input`), `scroll` & `virtual-list` (`behavior::scroll`), `popover` / `focus-scope` / `tooltip` (`behavior::overlay`), `drag-source`/`drop-target` (`behavior::dnd`), host plugin registry (`behavior::plugin`).
- [x] **P4.2 `.uix` compiler & dev loop**: Crux `.uix` compiler (`src/uix/`, single-file & `compile_uix_project` multi-file `@import`/`<slot>`/`<fill>`/`BIND_CHILD_PROP`), native `ptah` CLI (`tools/ptah-cli/`, `src/cli/`: `check`, `build [ptah.json --meta-dir]`, `inspect --a11y`, `watch`, `bindgen`, `lsp`) sharing `ptah::bundle`.
- [x] **P4.3 Workbench parity & perf gate** *(headless workbench + VeryaOS Lumen + Vortex Ember & Ash proof screens in `examples/workbench/`, 10k incremental layout & keyed-patch stress tests in `src/framework/workbench_test.cx`, and Release baselines in `docs/perf-baselines-p4.json` vs C3 verified; GPU swapchain frame/VRAM timing awaits P3 Rhift G2)*: port `reference/c3/` workbench scenarios + Lumen / Ember & Ash proof screens; record frame time, startup, idle wakes/CPU, private/WS/GPU memory, and binary size vs C3 baselines.

## P5 — Desktop Integration + Accessibility (Windows)
- [x] **P5.1 Desktop integration**: OS preferences & dark mode (`RegGetValueW`, `SystemParametersInfoW`), DWM dark titlebar & Mica/Acrylic backdrop attributes (`DwmSetWindowAttribute`), opt-in native menu bar (`HMENU` + `WM_COMMAND`), system tray + notifications (`Shell_NotifyIconW` + `is_shell_tray_available()`), COM native file dialogs (`IFileOpenDialog` / `IFileSaveDialog` / `FOS_PICKFOLDERS`). *Note: visual Mica/backdrop compositing awaits P3 Rhift swapchain, and live `Shell_TrayWnd` popup / interactive modal file picker UI require a desktop session (Explorer `Shell_TrayWnd` was absent in headless CI).*
- [x] **P5.2 Windows UIA accessibility**: pure-Crux COM UIA provider (`src/platform/win32/uia.cx` per D7a: `IRawElementProviderSimple`, `Fragment`, `FragmentRoot`, `Invoke`, `Toggle`, `Value`, `Text`, `TextRange`), F16 A10 IME composition write guard, and automated cross-process C++ `IUIAutomation` probe (`tests/uia/uia_slice.cpp` + `test_uia_probe.py`) verified. *Human AT qualification (Narrator, NVDA, Magnifier, Voice Access) remains UNEXECUTED/PENDING.*

## P6 — Linux
- [x] **P6.1 Portable F15 text stack**: `PortableTextBackend` (`src/platform/linux/text_f15.cx`) via Fontconfig + HarfBuzz + ICU4C bidi (`ubidi_*`) & UAX #14 line breaking (`ubrk_*`) + FreeType A8 rasterization -> `GlyphAtlas` -> Vulkan GPU text parity (`rhift_m2_*`), verified Debug & Release on WSL Ubuntu (`tools/ptah-linux-tests`).
- [ ] **P6.2 Wayland + Rhift Vulkan + AT-SPI**: WSL-verified subset (`tools/check-linux.sh` Debug+Release under `xvfb-run` + `dbus-run-session`): Rhift Vulkan 1.3 GPU quad/text/layer/backdrop/`ADOPT`/`FrameGraph` rendering + XCB `LinuxDesktopHost<Vulkan>` (`0` validation messages), XCB/`xkbcommon` windowing, native Wayland protocol bindings (`WlMessage`/`WlInterface`/`WaylandSession`/`WaylandSurface` covering `xdg-shell`, `zwlr_layer_shell_v1`, `wp_fractional_scale_v1`, `zwp_text_input_v3` with live WSLg Weston `xdg-shell` `WAYLAND_LIVE_OK`), D-Bus AT-SPI2 adapter + F16 A10 IME guard (`src/platform/linux/atspi.cx`) verified by cross-process C `tests/linux/atspi_probe.c` <-> `tools/ptah-atspi-probe/main.cx`, and VeryaOS Lumen shell proof. *Remaining (unexecuted): `dmabuf`/`syncobj` swapchain path, live wlroots compositor testing for `wlr-layer-shell`/`fractional-scale`/`text-input-v3` (only `xdg-shell` exercised live on WSLg Weston), `ext-background-effect-v1`, and human Orca AT verification.*

## P7 — macOS
- [ ] **P7.1 macOS platform**: AppKit windowing, CoreText rasterizer, Rhift Metal/MoltenVK rendering, NSAccessibility adapter, cross-OS goldens.

## P8 — Package Publish
- [ ] **P8.1 Distribution & release** *(`THIRD_PARTY_NOTICES.md`, `--lang csharp` + `bindings/csharp/Ptah.cs`, and `tools/check_perf_gate.py` done; Crux package publish & prebuilt native binaries await P3 Rhift + P7 macOS)*: Crux package publish, prebuilt `ptah.dll`/`.so`/`.dylib` + `ptah.h` + C++/Crux/C# veneers, third-party notices, CI perf/size regression gates.
