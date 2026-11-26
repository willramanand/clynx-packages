# Ptah

Independent native desktop UI engine and language-agnostic UI framework written in **Crux**.

Ptah separates authoring from host logic across two layers:

1. **Retained UI Engine (`src/`):** Crux-native event loop/timers (`core`), generational SoA scene tree (`tree`), Flexbox + CSS Grid + Block layout (`layout`), text shaping/editing/atlas (`text`), input routing/keymaps (`input`), accessibility tree + snapshots (`a11y`), display list/Slug paths/QOI+PNG `ImageCache`/`DamageTracker` (`render`), OS platform seams (`platform/win32`, `platform/linux`), and GPU integration via **Rhift** (`C:/repos/rhift`, awaiting Rhift G2 for live swapchains).
2. **Framework, Tooling & ABI (`uix`, `bundle`, `framework`, `behavior`, `cli`, `abi`):** Razor-flavored `.uix` markup (single-file & multi-file `@import`, `<slot>`/`<fill>`, and `@import plugin`) with a typed expression language and compile-time reactivity, `ptah.json` project builds, validated `.uib` bytecode bundles + hot reload, `.meta.json` contract metadata, and a single versioned, never-abort C ABI (`ptah_get_api` Framework `1.1` in `include/ptah/`) with generated typed host veneers for **C11**, **C++17** (RAII), **Crux** (`c enum` sets, closed `PtahError`, RAII `drop fn` handles), and **C#**.

Windows x64 is first-class; Linux (WSL/XCB/Wayland/Fontconfig/HarfBuzz/FreeType/ICU/AT-SPI2) has verified platform foundations; macOS (P7) is planned. The archived C3 prototype lives in `reference/c3/` (tag `c3-final`) for reference and baselines only and is never linked.

## Repository Layout

- `src/` — Crux engine & framework modules: `core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`, `behavior`, `uix`, `cli`, `abi`, `platform/{win32,linux}`, `lib.cx`.
- `shaders/` — Offline P3.1–P3.3 `.slang` shaders (`common`, `quad`, `path_slug`, `composite`, `backdrop_blur`) compiled to DXIL (`sm_6_6`) + SPIR-V (`spirv_1_5`).
- `include/ptah/` — Versioned C11 ABI headers (`ptah.h`, `ptah_framework.h`).
- `bindings/` — External typed runtime veneers (`cpp/ptah.hpp`, `crux/ptah.cx`, `csharp/Ptah.cs`).
- `tools/` — `ptah-cli` (`check`, `build`, `inspect`, `watch`, `bindgen`, `lsp`), `bindgen/gen.py`, `compile_shaders.py`, `bench_baselines.py`, `check_perf_gate.py`, `check.ps1`, `check-linux.sh`.
- `examples/workbench/` — `.uix` proof screens (`workbench.uix`, `lumen_shell.uix`, `ember_ash_hud.uix`).
- `tests/` — Cross-process C/C++/Crux/C# ABI hosts, UIA probe (`tests/uia/`), Linux AT-SPI2 D-Bus probe (`tests/linux/`), and Python test suites (`tests/tools/`).

## Build & Verify

### Windows (PowerShell 7)

Requires Crux (`C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/crux.exe` / `cruxc.exe` or `CRUX_BIN`), Python 3.13+, MSVC/LLVM, .NET 10 SDK (`dotnet`), and Vulkan SDK (`slangc`).

```powershell
# Engine & framework Crux test suite (Debug and Release)
pwsh -File tools/check.ps1
pwsh -File tools/check.ps1 -Release

# Full tool/host/shader/bindgen/UIA suite
C:/Users/willr/AppData/Local/Programs/Python/Python313/python.exe -I -m unittest discover -s tests/tools -v

# Individual gates
C:/Users/willr/AppData/Local/Programs/Python/Python313/python.exe tools/compile_shaders.py --check
C:/Users/willr/AppData/Local/Programs/Python/Python313/python.exe tools/check_perf_gate.py
```

### Linux (WSL Ubuntu)

Requires `cruxc` built for Linux, `xvfb-run`, `dbus-run-session`, `clang`, and runtime libraries (`libfontconfig1`, `libharfbuzz0b`, `libfreetype6`, `libicu74`, `libxkbcommon0`, `libxcb1`, `libwayland-client0`, `libdbus-1-3`).

```bash
bash tools/check-linux.sh
```

## Documentation & Status

- [Current Status (`STATE.md`)](STATE.md) — Current verified state (`<= 40` lines) and blockers.
- [Roadmap (`ROADMAP.md`)](ROADMAP.md) — Phases P0–P8 completion and remaining Rhift G2 / platform gates.
- [G0 Architecture Design](docs/architecture/ptah-design.md) — Core decisions (D1–D10).
- [Framework Direction (F1–F17)](docs/architecture/framework-direction.md) — Language, bundle, ABI, and behavior specs under `docs/architecture/`.
- [Crux Friction Log](docs/crux-friction.md) — Toolchain gaps and workarounds (`P-001..`).
- [Performance Baselines (P4.3)](docs/perf-baselines-p4.json) — Headless/Win32 benchmarks & memory footprint vs C3.
- [Third-Party Notices](THIRD_PARTY_NOTICES.md) — Attributions for adapted algorithms and system libraries.

## Current Qualification Limits

- **Verified today:** P0–P2 headless engine + C/C++/Crux/C# ABI hosts & 1M ABI fuzz, P4 behaviors/`.uix` compiler/CLI/workbench parity, P5.1 Win32 desktop integration, P5.2 pure-Crux COM UIA (verified cross-process via `IUIAutomation`), P6.1 Linux F15 text stack, P6.2 WSL subset (XCB/`xkbcommon` windowing + live cross-process D-Bus AT-SPI2 Lumen probe under `xvfb-run` + `dbus-run-session`), CPU-side P3.2 paint/Slug path/QOI+PNG/damage pipeline, and offline Slang DXIL + SPIR-V shader builds.
- **Blocked / unexecuted:** Live D3D12/Vulkan GPU swapchain frames, render-graph compositing, and WIC GPU image upload await **Rhift G2** (`C:/repos/rhift`). Live Wayland compositor protocols (`xdg-shell`, `wlr-layer-shell`, `text-input-v3`), macOS P7, Windows desktop-session tray/dialog UI, and human assistive-technology testing (Narrator, NVDA, Magnifier, Voice Access, Orca) remain unexecuted.
