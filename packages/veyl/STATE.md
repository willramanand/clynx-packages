# Veyl status (Crux rewrite, 2026-11-27)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/veyl-design.md](docs/architecture/veyl-design.md) approved (D1–D10).
- **P1–P2 COMPLETE:** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`), C11 ABI (`include/veyl/*.h`, `veyl_get_api`, Framework ABI `1.1`), `tools/bindgen/` (`c`/`cpp`/`crux`/`csharp`), 1M ABI fuzz.
- **P3 COMPLETE (`RhiftRenderer<B>`, Rhift `2628766` P1–P3 + `GpuTelemetry`):** Pure-Crux `rhift` dep (`../rhift`), 10 Slang DXIL + SPIR-V 1.6 shaders, live `SwapchainSurface<B>`, unchunked RO SSBOs, `Format.r8_unorm` sub-rect `GlyphAtlas` (+ `ColorAtlasPage` RGBA8 color emoji), `FrameGraph` blend layers + Kawase blur, WIC, `ADOPT`, `dmabuf`/`sync_fd` interop, multi-window `MultiWindowHub` + `Win32MultiWindowHost<B>`, and DPI atlas reset.
- **P4 Framework, Layout, Controls, Input & DevTools COMPLETE (Waves A–D):**
  - *Text & Input (`text::rich`, `text::document`, `desktop_host`):* OS clipboard (`Ctrl+C/X/V`), drag & double/triple-click selection, Win32 IMM + Wayland `text_input_v3` live IME preedit + caret rect, BiDi/RTL + rich spans + variable font axes, scalable piece-table `TextDocument` (100k+ lines, undo/redo, token overlays), and declarative `key-context` + `on:action.<name>` chord bubbling.
  - *Layout, Painting & Popups:* `z-index` render/hit-test ordering, unclipped `top-layer` portals, `OVERFLOW_AUTO` overlay scrollbars + thumb drag + wheel + `scroll_node_into_view`, `position: fixed`/`sticky`, `calc()`/`min()`/`max()`/`clamp()`/`vw`/`vh`, Grid `repeat(auto-fit/auto-fill, minmax(...))`, `@container` queries (`StyleExt`), `box-shadow: inset`, multi-stop gradients, and `clip-path`.
  - *Controls, DnD, Async & Tooling:* 14 primitive + 8 enterprise headless controls (`src/controls/enterprise.cx`: DataGrid, TreeView, Combobox, DatePicker, ColorPicker, SplitPane, DockTabs, ContextMenu), in-app & Win32 `WM_DROPFILES` DnD, scoped `TaskScheduler` (`src/core/scheduler.cx`: debounce/throttle/cancel), state-preserving `hot_reload_uix`, `F12` `DevToolsInspector`, and Lumen / Ember & Ash showcases (`tools/veyl-showcase`).
- **P5, P6.1 / P6.2 WSL & Perf Waves 1–2 COMPLETE:** Win32 desktop + COM UIA (`IUIAutomation`), Linux F15 text stack, XCB/AT-SPI2 D-Bus probe, native Wayland, and WSL Vulkan 1.3 (`0` validation msgs). Showcase Wave 1 (`477ms` D3D12 / `431ms` Vk startup) + Wave 2: paint-only `:hover`/`:active`/`:focus` skip layout & A11y/UIA, lazy media decode & lazy DirectWrite secondary faces, persistent RHPC `PipelineCache` (`30KB` D3D12 / `105KB` Vk), single-`RenderPass` `render_quad_range`, persistent 3-slot `SsboRing`, event-driven `MsgWaitForMultipleObjects`/`poll()` idle waits, and Linux host parity (`LinuxTextMeasurerPtr`, dirty-gated AT-SPI2, batch fonts, `tools/regen-showcase-uib.ps1`).
- **Gate:** Windows Debug+Release **127/127 PASS** (`0` D3D12 WARP/HW & Vk debug msgs, `0` Validated hazards, `0` Faulty leaks); `veyl_showcase --smoke` D3D12+Vulkan PASS (`SHOWCASE_SMOKE_OK`); `tests/tools` **24/24 OK**; `check_perf_gate.py` `failures: []`; WSL `check-linux.sh` **117/117 + Wayland (`WAYLAND_LIVE_OK`) + AT-SPI2 PASS**.

## NEXT
- Remaining/unexecuted: fix Rhift D3D12 `FLIP_DISCARD` vs `Present1` dirty-rect error upstream in `rhift` (temporary active full-present workaround in `Win32DesktopHost`), kernel/HW `dmabuf`/`sync_fd`/`syncobj` zero-copy swapchain path, live wlroots compositor tests (`wlr-layer-shell`/`fractional-scale`/`text-input-v3`/`ext-background-effect-v1`), P5.1 visual Mica/Explorer tray session, P7 macOS, P8.1 publish, and human AT.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, read-only): Windows `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc` (`crux`).
- Rhift (`C:/repos/rhift`, read-only): pure Crux package dep (`../rhift`, locked offline).
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-011`.

## Rules
- Never edit `C:/repos/cairn`, `rhift-cc`, or `C:/repos/rhift`. Never link or port `reference/c3/`.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
