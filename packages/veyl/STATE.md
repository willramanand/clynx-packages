# Veyl status (Crux rewrite, 2026-11-28)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/veyl-design.md](docs/architecture/veyl-design.md) approved (D1–D10).
- **P1–P2 COMPLETE:** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`), C11 ABI (`include/veyl/*.h`, `veyl_get_api`, Framework ABI `1.1`), `tools/bindgen/` (`c`/`cpp`/`crux`/`csharp`), 1M ABI fuzz.
- **P3 COMPLETE (`RhiftRenderer<B>`, synced Rhift `master d0ca8d7`):** Pure-Crux `rhift` dep (`../rhift`), 10 Slang DXIL + SPIR-V 1.6 shaders, live `SwapchainSurface<B>`, persistent 3-slot `SsboRing` (`Buffer?` + `drop fn`), direct linear `GpuTextureTable` / `TransientBgPool` (`drop fn` + `memory::replace`, zero `Raw*Parts`), `Format.r8_unorm` sub-rect `GlyphAtlas`, generic `FrameGraph<B>` (`GraphRenderPass<B>` / `GraphCommandPass<B>`), WIC, `ADOPT`, `dmabuf`/`sync_fd` interop, and multi-window `Win32MultiWindowHost<B>`.
- **P4 Framework, Layout, Controls, Input & DevTools COMPLETE (Waves A–D):**
  - *Text & Input:* OS clipboard (`Ctrl+C/X/V`), drag & double/triple-click selection, Win32 IMM + Wayland `text_input_v3` IME preedit, BiDi/RTL + rich spans + variable font axes, piece-table `TextDocument`, and `Slice<StringView>` `Keymap` chords + `ContextStack` bubbling.
  - *Layout, Painting & Popups:* `z-index`, `top-layer` portals, `OVERFLOW_AUTO` scrollbars, `fixed`/`sticky`, `calc()`/`min()`/`max()`/`clamp()`/`vw`/`vh`, Grid `repeat(auto-fit/auto-fill, minmax(...))`, `@container`, `box-shadow: inset`, multi-stop gradients, `clip-path`, 4× RGSS rounded SDF/Slug AA + quad bleed + optical cap-center alignment.
  - *Controls, DnD, Async & Tooling:* 14 primitive + 8 enterprise controls, DnD, `TaskScheduler`, `hot_reload_uix`, `F12` `DevToolsInspector`, and `tools/veyl-showcase`.
- **Design Systems, Samples & Author Docs COMPLETE:**
  - *Design Systems (`design_systems/`):* **Lumen** (`lumen/`, 14 files), **Material 3** (`material/`, 28 files, notched/filled floating labels), and **Fluent 2** (`fluent/`, 31 files) + Light/Dark/Teal/HC themes.
  - *Samples (`examples/samples/`) & Guides (`docs/guides/`):* `settings_app`, `tasks_app`, `system_monitor`, `hello_crux`, and authoring guides ([docs/README.md](docs/README.md)).
- **P5, P6.1 / P6.2 WSL & Perf Waves 1–2:** Win32 desktop + COM UIA (`IUIAutomation`), Linux F15 text stack, XCB/AT-SPI2 D-Bus probe, Wayland, paint-only pseudo-class fast path, lazy media/fonts, RHPC `PipelineCache`, single-`RenderPass` batching.
- **Crux `060d01f7` & Rhift `d0ca8d7` Sync Gate:** Windows Debug **135/135 PASS** & Release **135/135 PASS** (`check.ps1`); `veyl-showcase` Release build + D3D12 & Vulkan `--smoke` PASS (`SHOWCASE_SMOKE_OK`); `hello_crux` & `veyl-gpu-bench` `crux check --offline --locked` PASS; prior `tests/tools` **25/25 OK** (incl. `--deny-panic-from=veyl_get_api`, C11/C++17/Crux multihost).

## NEXT
- Rerun WSL `tools/check-linux.sh` once Cairn's Linux compiler rebuild is verified.
- Remaining/unexecuted: kernel/HW `dmabuf`/`sync_fd`/`syncobj` zero-copy swapchain, live wlroots compositor tests, P5.1 visual Mica/Explorer tray session, P7 macOS, P8.1 publish, and human AT.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, `cairn main 060d01f7`, read-only): Windows `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc` (`crux`).
- Rhift (`C:/repos/rhift` at `d0ca8d7`, read-only): pure Crux package dep (`../rhift`, locked offline).
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-011` closed (`P-004`/`P-009`/`P-011` limits noted).

## Rules
- Never edit `C:/repos/cairn`, `rhift-cc`, or `C:/repos/rhift`. Never link or port `reference/c3/`.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
