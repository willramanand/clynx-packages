# Ptah status (Crux rewrite, 2026-11-26)

## NOW
- **P0 DONE (`e6bd530`):** C3 archived to `reference/c3/`; G0 [docs/architecture/ptah-design.md](docs/architecture/ptah-design.md) approved (D1–D10; C3 veneer dropped).
- **P1 COMPLETE (P1.0–P1.6):** Headless Crux engine + reactive runtime (`core`, `tree`, `layout`, `text`, `input`, `a11y`, `render`, `bundle`, `framework`).
- **P2 COMPLETE (P2.1–P2.3, `8804976`):** C11 ABI (`include/ptah/*.h`, `ptah_get_api`, Framework ABI `1.1` w/ `plugin_register`), `tools/bindgen/` (`c`/`cpp`/`crux`/`csharp`), idiomatic Crux veneer (`c enum` sets, closed `PtahError`, RAII `drop fn` handles), linked C11 / C++17 / Crux / `host_loop.c` Counter hosts, 1M ABI fuzz.
- **P3/P4 Windows Core & Pre-G2 Framework DONE (`1ea13a6`, `5990529`, `28d4375`, `a8decfc`):** Win32 `HWND`/`WM_NCHITTEST`/`IMM32`/DirectWrite COM, F11 behaviors + end-to-end `@import plugin`/`SITE_PLUGIN` runtime & ABI `1.1`, multi-file `.uix` composition (`@import`, `<slot>`/`<fill>`/fallback, `BIND_CHILD_PROP`, child event bubbling), `ptah.json` builds (`ptah build --meta-dir`), workbench/Lumen/Ember proof screens (`docs/perf-baselines-p4.json`).
- **P5.1 & P5.2 COMPLETE (`a07c621`, `ee03ab5`):** Win32 desktop integration + pure-Crux COM UIA verified cross-process via `IUIAutomation` (human AT pending).
- **P6.1 COMPLETE (`0a8e0cf`) & P6.2 WSL SUBSET VERIFIED (`42a2dcd`):** `PortableTextBackend`, XCB/`xkbcommon`/Wayland seam, D-Bus `AtspiAdapter` + Lumen proof (`tools/check-linux.sh`).
- **Pre-Rhift P3 CPU/Shader & P8.1 Prep DONE (`f99889d`, `f846b5d`, `f362ebf`):** `src/render/{path,image,backend}.cx`, `shaders/*.slang` (DXIL+SPIR-V + reflection gate), `THIRD_PARTY_NOTICES.md`, `bindings/csharp/Ptah.cs`, `tools/check_perf_gate.py`.
- **Gate:** Windows Debug+Release **69/69 PASS**; `tests/tools` **23/23 OK**; `check_perf_gate.py` `failures: []`; WSL `check-linux.sh` **ALL PASS**.

## NEXT
- **BLOCKED ON RHIFT G2 (`C:/repos/rhift` at G1):** P3 GPU swapchain/render-graph/shaders wiring (D3D12 + Vulkan), P6.2 Vulkan/`dmabuf`/`syncobj` & live Wayland compositor/Orca proofs, P5.1 visual Mica backdrop, P6.1 cross-OS GPU glyph pixel parity, and final P8.1 packaging await `C:/repos/rhift` G2 go-ahead.

## Toolchain & Friction
- Crux compiler (`0.4.1-prototype`, read-only): Windows `C:/repos/cairn/.claude/worktrees/ptah-cc/build-release/cruxc.exe` (+ `crux.exe`); Linux WSL `/mnt/c/repos/cairn/.claude/worktrees/rhift-cc/build-linux-release/cruxc`.
- Rhift (`C:/repos/rhift`, read-only): G1 complete, waiting user go-ahead for G2.
- Friction log ([docs/crux-friction.md](docs/crux-friction.md)): `P-001..P-010`.

## Rules
- Never edit `C:/repos/cairn` or `C:/repos/rhift`. Never link or port `reference/c3/` line-by-line.
- Focused conventional commits, no attribution trailers. Keep `STATE.md` <= 40 lines.
