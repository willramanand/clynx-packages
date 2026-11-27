# Ptah status (Crux rewrite, 2026-11-26)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10).
- **P1 COMPLETE (P1.0–P1.6):** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`).
- **P2 COMPLETE (`8804976`):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, Framework ABI `1.1`), `tools/bindgen/` (`c`/`cpp`/`crux`/`csharp`), linked C11/C++17/Crux/C# hosts, 1M ABI fuzz, `--deny-panic-from`.
- **P3 COMPLETE (`RhiftRenderer<B>`, Rhift `2628766` P1–P3 + `GpuTelemetry`):** Pure-Crux `rhift` dep (`../rhift`), 10 Slang DXIL + SPIR-V 1.6 shaders, live `SwapchainSurface<B>` (`FrameImage.view_key()`, `DamageTracker` `submit_and_present_dirty`), unchunked RO SSBOs, `Format.r8_unorm` sub-rect `GlyphAtlas`, `FrameGraph` W3C blend layers + Kawase blur, `clear_color_unspecified()`, WIC, `ADOPT`, `dmabuf`/`sync_fd` interop, and live VRAM/frame telemetry.
- **P4 COMPLETE + Interactive UI/Media/Motion/Controls Upgrades:** Multi-file `.uix` (`:root`/`[data-theme]`, `var()`, `rgba()`, `class:*`/`style:*`, nested pre-order `@if`, UTF-8 parser), HiDPI Geist/Geist Mono font loading + `tabular-nums` + 4-bin subpixel text, interactive pseudo-classes (`:hover`, `:active`, `:focus`, `:focus-visible`, `:focus-within`, `:disabled`), `pointer-events: none`, 2-layer shadows/outlines/transforms/OS cursors, live `<text-input placeholder>` + multi-line `<textarea>` (caret/selection/nav/reset-on-blur), interactive `<slider>` (`min`/`max`/`step` drag + keyboard `@bind:value`), anchored flip/clamp overlays (`id`/`anchor`/`placement`) + toggleable `dismiss-on-outside-click` + `Esc` dismiss, `<svg>` arc/stroke + `<img>` (PNG/GIF89a/QOI), CSS `transition:` + `@keyframes` `MotionEngine` (`monotonic_ms`), sticky-bold `TextExt` reset fix, 14 headless primitives + 37-component VeryaOS Lumen showcase ([lumen_full_showcase.uix](examples/design_systems/lumen/lumen_full_showcase.uix)) & Vortex Ember & Ash (`0/255` D3D12-vs-Vk diff), `tools/ptah-showcase`, and `tools/ptah-gpu-bench/`.
- **P5 & P6.1 / P6.2 WSL COMPLETE (M5):** Win32 desktop + COM UIA (`IUIAutomation`, live pointer/wheel + `Present1` `FLIP_DISCARD` workaround), Linux F15 text stack, XCB/AT-SPI2 D-Bus probe, native Wayland (`xdg-shell`, `wlr-layer-shell`, `fractional-scale`, `text-input-v3`) + `wl_seat` pointer/keyboard/fractional-scale swapchain in `LinuxDesktopHost<Vulkan>` (`WAYLAND_LIVE_OK`), and WSL Vulkan 1.3 readback (`0` validation msgs).
- **Gate:** Windows Debug+Release **109/109 PASS** (`0` D3D12 WARP/HW & Vk debug msgs, `0` Validated hazards, `0` Faulty leaks); `ptah_showcase --smoke` D3D12+Vulkan PASS (`8` PNGs dumped + inspected); `tests/tools` **24/24 OK**; `check_perf_gate.py` `failures: []`; WSL `check-linux.sh` **99/99 + Wayland (`WAYLAND_LIVE_OK`) + AT-SPI2 PASS**.

## NEXT
- Remaining/unexecuted: fix Rhift D3D12 `FLIP_DISCARD` vs `Present1` dirty-rect error upstream in `rhift` (temporary active full-present workaround in `Win32DesktopHost`), kernel/HW `dmabuf`/`sync_fd`/`syncobj` zero-copy swapchain path, live wlroots compositor tests (`wlr-layer-shell`/`fractional-scale`/`text-input-v3`/`ext-background-effect-v1`), P5.1 visual Mica/Explorer tray session, P7 macOS, P8.1 publish, and human AT.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, read-only): Windows `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc` (`crux`).
- Rhift (`C:/repos/rhift`, read-only): pure Crux package dep (`../rhift`, locked offline).
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-011`.

## Rules
- Never edit `C:/repos/cairn`, `rhift-cc`, or `C:/repos/rhift`. Never link or port `reference/c3/`.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
