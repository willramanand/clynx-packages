# Ptah status (Crux rewrite, 2026-11-26)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10).
- **P1 COMPLETE (P1.0–P1.6):** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`).
- **P2 COMPLETE (`8804976`):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, Framework ABI `1.1`), `tools/bindgen/` (`c`/`cpp`/`crux`/`csharp`), linked C11/C++17/Crux/C# hosts, 1M ABI fuzz, `--deny-panic-from`.
- **P3 COMPLETE (P3.0–P3.3, `RhiftRenderer<B>`):** Pure-Crux `rhift` dependency (`../rhift`), 10 Slang DXIL (`sm_6_0`) + SPIR-V 1.6 shaders, `SwapchainSurface<B>` (HWND/DComp/waitable/XCB/Headless, idle zero-present, occluded recovery), full paint passes (solid, per-side/dashed borders, linear/radial gradients, Levien shadows, Slug SVG paths, QOI `ImageCache`, `GlyphAtlas` A8), W3C blend layers (`0..11`), Kawase backdrop blur + `reduce_transparency` fallback, `ADOPT` interop (`open_adopted` + `render_into_adopted_texture`), and `FrameGraph` pass culling/readback.
- **P4 COMPLETE:** F11 behaviors + plugins, `.uix` multi-file compiler + `ptah` CLI/LSP, workbench/Lumen/Ember parity (`docs/perf-baselines-p4.json`).
- **P5 & P6.1 / P6.2 WSL COMPLETE:** Win32 desktop + COM UIA (`IUIAutomation`), Linux F15 text stack, XCB/AT-SPI2 D-Bus probe, and WSL Vulkan 1.3 GPU rendering (`0` validation msgs).
- **Gate:** Windows Debug+Release **80/80 PASS** (`0` D3D12/Vk debug msgs, `0` Validated hazards, `0` Faulty leaks); `tests/tools` **23/23 OK**; `check_perf_gate.py` `failures: []`; WSL `check-linux.sh` **71/71 + P6 + AT-SPI2 PASS**.

## NEXT
- Live swapchain backbuffer blit awaits Rhift `submit_present`; P6.2 live Wayland compositor & `dmabuf`/`syncobj`, P5.1 visual Mica/Explorer tray session, P7 macOS, P8.1 publish, and human AT remain unexecuted/pending.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, read-only): Windows `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc` (`crux`).
- Rhift (`C:/repos/rhift`, read-only): pure Crux package dep (`../rhift`, locked offline).
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-011`.

## Rules
- Never edit `C:/repos/cairn`, `rhift-cc`, or `C:/repos/rhift`. Never link or port `reference/c3/`.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
