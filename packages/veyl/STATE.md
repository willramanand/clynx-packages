# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1 COMPLETE (P1.0–P1.6):** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`).
- **P2 COMPLETE (P2.1–P2.3):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, lock-free/panic-free), `tools/bindgen/` (`c`/`cpp`/`crux`), linked C11 / C++17 / Crux / Win32 `host_loop.c` Counter executables, 1M ABI fuzz.
- **P3/P4 Windows Platform Core DONE (`src/platform/win32/`):** Real Win32 `HWND`, `WM_NCHITTEST` custom chrome + Snap Layouts, `IMM32` IME composition & caret positioning, Win32 clipboard, and DirectWrite COM `DirectWriteBackend` implementing `TextBackend`.
- **P4.1–P4.3 COMPLETE (`1ea13a6`, `5990529`):** `.uix` compiler (`src/uix/`), native `ptah` CLI (`src/cli/`, `tools/ptah-cli/`), F11 behaviors (`src/behavior/`), headless workbench / Lumen / Ember proof screens (`examples/workbench/`, `src/framework/workbench_test.cx`), and Release baselines vs C3 (`docs/perf-baselines-p4.json`: 374 us startup, 3 us workbench CPU tick, 261 us / 6 us 10k full/incremental layout, 13.6 MB WS vs C3 218 MB, 8.9 MB private vs C3 430 MB, ~573–612 KB binaries).
- **P5.1 & P5.2 COMPLETE (`a07c621`, `ee03ab5`):** Win32 desktop integration (`desktop.cx`) + pure-Crux COM UIA (`uia.cx` per D7a) verified by live cross-process C++ `IUIAutomation` `uia_slice.cpp` probe (human AT Narrator/NVDA/Magnifier/Voice Access pending; live `Shell_TrayWnd` tray & modal picker need desktop session).
- **P6.1 COMPLETE (`0a8e0cf`) & P6.2 WSL SUBSET VERIFIED:** `PortableTextBackend` (`src/platform/linux/text_f15.cx`: Fontconfig, HarfBuzz, ICU bidi & UAX #14 break, FreeType A8 -> `GlyphAtlas`), `LinuxWindow`/`XkbState`/`WaylandSession`/`SurfaceRole` (`src/platform/linux/window.cx`), and D-Bus `AtspiAdapter` (`src/platform/linux/atspi.cx` + live cross-process C `tests/linux/atspi_probe.c` <-> `tools/ptah-atspi-probe` + Lumen proof) verified via `tools/check-linux.sh` (`[check-linux] ALL PASS`, Debug+Release under `xvfb-run` + `dbus-run-session`). Remaining unexecuted: Rhift Vulkan/`dmabuf`/`syncobj`, live Wayland compositor protocols, human Orca AT.
- **Gate (Windows):** `tools/check.ps1` + `-Release` **59/59 PASS**; `tests/tools` **19/19 OK**. **Gate (Linux WSL):** `tools/check-linux.sh` **ALL PASS**.

## NEXT
- **BLOCKED ON RHIFT G2 (`C:/repos/rhift` at G1):** P3 GPU swapchain/shaders (D3D12 + Vulkan), P6.2 Vulkan/`dmabuf`/`syncobj` & live Wayland compositor/Orca proofs, P5.1 visual Mica backdrop, and P6.1 cross-OS GPU glyph pixel parity await `C:/repos/rhift` G2 go-ahead.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, read-only): Windows `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc`.
- Rhift (`C:/repos/rhift`, read-only): G1 complete, waiting user go-ahead for G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-010`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
