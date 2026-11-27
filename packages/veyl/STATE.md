# Ptah status (Crux rewrite, 2026-11-26)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10).
- **P1 COMPLETE (P1.0–P1.6):** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`).
- **P2 COMPLETE (`8804976`):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, Framework ABI `1.1`), `tools/bindgen/` (`c`/`cpp`/`crux`/`csharp`), linked C11/C++17/Crux/C# hosts, 1M ABI fuzz, `--deny-panic-from`.
- **P3 COMPLETE (`RhiftRenderer<B>`, M1–M4 + Rhift `2628766` P1–P3):** Pure-Crux `rhift` dep (`../rhift`), 10 Slang DXIL + SPIR-V 1.6 shaders (`StructuredBuffer`, `discard;`), `SwapchainSurface<B>` live `FrameImage.view_key()` rendering + `DamageTracker` `submit_and_present_dirty` (HWND, DComp premultiplied, waitable, Linux XCB), unchunked RO SSBOs, `Format.r8_unorm` `GlyphAtlas` sub-rect uploads (`copy_buffer_to_texture_region` + WAW barrier), W3C blend layers + Kawase blur on `FrameGraph`, `clear_color_unspecified()`, WIC decode, `ADOPT`, and `dmabuf`/`sync_fd` interop wrappers.
- **P4 COMPLETE:** F11 behaviors + plugins, `.uix` multi-file compiler + `ptah` CLI/LSP, workbench/Lumen/Ember parity (`docs/perf-baselines-p4.json`).
- **P5 & P6.1 / P6.2 WSL COMPLETE (M5):** Win32 desktop + COM UIA (`IUIAutomation`), Linux F15 text stack, XCB/AT-SPI2 D-Bus probe, native Wayland protocol bindings (`xdg-shell`, `wlr-layer-shell`, `fractional-scale`, `text-input-v3` with live WSLg Weston `xdg-shell` configure), and WSL Vulkan 1.3 GPU rendering + live XCB swapchain readback (`0` validation msgs).
- **Gate:** Windows Debug+Release **92/92 PASS** (`0` D3D12 WARP/HW & Vk debug msgs, `0` Validated hazards, `0` Faulty leaks); `tests/tools` **23/23 OK**; `check_perf_gate.py` `failures: []`; WSL `check-linux.sh` **81/81 + P6 + Wayland (`WAYLAND_LIVE_OK`) + AT-SPI2 PASS**.

## NEXT
- Remaining/unexecuted: kernel/HW `dmabuf`/`sync_fd`/`syncobj` zero-copy swapchain path (beyond driver capability check), live wlroots compositor tests (`wlr-layer-shell`/`fractional-scale`/`text-input-v3`/`ext-background-effect-v1`), P5.1 visual Mica/Explorer tray session, P7 macOS, P8.1 publish, and human AT.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, read-only): Windows `C:/repos/cairn/.claude/worktrees/rhift-cc/build-release/cruxc.exe` (`crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc` (`crux`).
- Rhift (`C:/repos/rhift`, read-only): pure Crux package dep (`../rhift`, locked offline).
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-011`.

## Rules
- Never edit `C:/repos/cairn`, `rhift-cc`, or `C:/repos/rhift`. Never link or port `reference/c3/`.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
