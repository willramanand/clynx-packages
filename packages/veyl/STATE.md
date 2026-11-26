# Ptah status (Crux rewrite, 2026-11-25)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1 COMPLETE (P1.0–P1.6):** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`).
- **P2 COMPLETE (P2.1–P2.3):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, lock-free/panic-free), `tools/bindgen/` (`c`/`cpp`/`crux`), linked C11 / C++17 / Crux / Win32 `host_loop.c` Counter executables, 1M ABI fuzz.
- **P3/P4 Windows Platform Core DONE (`src/platform/win32/`):** Real Win32 `HWND`, `WM_NCHITTEST` custom chrome + Snap Layouts, `IMM32` IME composition & caret positioning, Win32 clipboard, and DirectWrite COM `DirectWriteBackend` implementing `TextBackend`.
- **P4.1 & P4.2 COMPLETE (`1ea13a6`, `5990529`):** `.uix` compiler (`src/uix/`), native `ptah` CLI (`src/cli/`, `tools/ptah-cli/`), F11 behaviors (`src/behavior/`).
- **P5.1 COMPLETE (`src/platform/win32/desktop.cx`):** OS prefs/dark mode/DWM attributes, native `HMENU` menu bar (`WM_COMMAND`), `TrayIcon` (`Shell_NotifyIconW`, no `Shell_TrayWnd` in headless CI), COM `IFileOpenDialog`/`IFileSaveDialog`/`FOS_PICKFOLDERS` (headless config tested; visual Mica/modal UI pending desktop+P3).
- **Gate:** `tools/check.ps1` + `-Release` **54/54 PASS**; `tests/tools` **16/16 OK**.

## NEXT
- **P5.2 Pure-Crux Windows UIA provider + C++ `IUIAutomation` probe**, then **P4.3 headless workbench parity + baselines**.
- **P3 GPU:** Rhift swapchain/shaders (blocked on Rhift G2).

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, Windows, read-only): `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`).
- Rhift (`C:/repos/rhift`, read-only): G1 complete, waiting user go-ahead for G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-009`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
