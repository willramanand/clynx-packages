# Rhift status

AUTORUN: target G1, started 2026-11-25

## NOW
- Completed **G1.1 Bindings** (cold reviewer + cold verifier PASS): `bindings/d3d12` (D3D12+DXGI COM, 215 sealed ifaces, 745 clang-matched records, D-C360/D-C362/D-C363), `bindings/vulkan` (Win32 1368 + Linux xcb 1346 clang-matched records), `bindings.lock.json` (7/7), `tools/gen-bindings.py`, `tests/bindings_layout.cx`, `tests/test_gen_bindings.py` (10/10).
- Gate green Win + Linux (WSL) dev & release; byte-identical regen verified both OSes.

## NEXT
- **G1.2 Sample window helpers**: `docs/architecture/rhift-design.md` §9 (L1169-1170), §10 R-G21 (L1260); `ROADMAP.md` G1.2; `C:/repos/cairn/.claude/worktrees/rhift-cc/tests/bind_c/sdk_main.cx` (L9-55).
- Gate: minimal Win32 (`WndProc`) + Linux xcb window helpers in `samples/common/`; window opens, handles resize/close events, closes cleanly on Windows and Linux (WSLg / Xvfb).

## User review
- None yet.

## Friction
- Count: 3 (`docs/crux-friction.md`: F-001..F-003 — all `minor`).
