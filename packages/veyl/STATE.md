# Ptah status (Crux rewrite, 2026-11-26)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10).
- **P1 COMPLETE (P1.0–P1.6):** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`).
- **P2 COMPLETE (`8804976`):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, Framework ABI `1.1`), `tools/bindgen/` (`c`/`cpp`/`crux`/`csharp`), linked C11/C++17/Crux/C# hosts, 1M ABI fuzz, `--deny-panic-from`.
- **P3 COMPLETE (`RhiftRenderer<B>`, M1–M4):** Pure-Crux `rhift` dep (`../rhift`), 10 Slang DXIL + SPIR-V shaders (dash-fix `quad.slang`), `SwapchainSurface<B>`, `SceneHost` + `Win32DesktopHost<B>` / `LinuxDesktopHost<B>`, cold `PaintExt`/`TextExt` CSS parity (`border`, `shadow`, `backdrop-blur`, `mix-blend-mode`, `gradient`) + `DamageTracker`, `GlyphAtlas` A8 real DirectWrite & FreeType rasterization, Windows `WicDecoder` (BMP/PNG/JPEG -> RGBA8 GPU parity), W3C blend layers `0..11`, Kawase blur, `ADOPT`, and `FrameGraph`. Verified on `Validated<Null>` (`0` hazards), `Faulty<Null>` (`0` leaks), Win D3D12/Vk, and WSL Vk (`0` debug msgs).
- **P4 COMPLETE:** F11 behaviors + plugins, `.uix` multi-file compiler + `ptah` CLI/LSP, workbench/Lumen/Ember parity (`docs/perf-baselines-p4.json`).
- **P5 & P6.1 / P6.2 WSL COMPLETE (M5):** Win32 desktop + COM UIA (`IUIAutomation`), Linux F15 text stack, XCB/AT-SPI2 D-Bus probe, native Wayland protocol bindings (`xdg-shell`, `wlr-layer-shell`, `fractional-scale`, `text-input-v3` with live WSLg Weston `xdg-shell` configure), and WSL Vulkan 1.3 GPU rendering (`0` validation msgs).
- **Gate:** Windows Debug+Release **89/89 PASS** (`0` D3D12/Vk debug msgs, `0` Validated hazards, `0` Faulty leaks); `tests/tools` **23/23 OK**; `check_perf_gate.py` `failures: []`; WSL `check-linux.sh` **79/79 + P6 + Wayland (`WAYLAND_LIVE_OK`) + AT-SPI2 PASS**.

## NEXT
- Live swapchain backbuffer blit awaits Rhift `submit_present`; P6.2 `dmabuf`/`syncobj` & live wlroots compositor tests (`wlr-layer-shell`/`fractional-scale`/`text-input-v3`), P5.1 visual Mica/Explorer tray session, P7 macOS, P8.1 publish, and human AT remain unexecuted/pending.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, read-only): Windows `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc` (`crux`).
- Rhift (`C:/repos/rhift`, read-only): pure Crux package dep (`../rhift`, locked offline).
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-011`.

## Rules
- Never edit `C:/repos/cairn`, `rhift-cc`, or `C:/repos/rhift`. Never link or port `reference/c3/`.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
