# Rhift status

AUTORUN: target G1, started 2026-11-25

## NOW
- Completed **G1.0 Repo skeleton**: `crux.toml`, `crux.lock`, `src/lib.cx`, `tests/smoke.cx`, `tools/check.ps1`, `tools/check-linux.sh`.
- Gate green Win + Linux (WSL) dev & release (`1/1` unit test + `1/1` standalone test).
- Compiler worktree `C:/repos/cairn/.claude/worktrees/rhift-cc` built Win + Linux Release (`04b3b01c`).

## NEXT
- **G1.1 Bindings**: `docs/architecture/rhift-design.md` §3 (L88-94), §9 (L1166-1168); `ROADMAP.md` G1.1; `C:/repos/cairn/.claude/worktrees/rhift-cc/tests/bind_c/{test_bind_com_sdk.py,test_bind_c_sdk.py,sdk/com-overlay.toml}`.
- Gate: `crux bind-c` D3D12/DXGI (`--com` + overlay, D-C363), Vulkan (+ Win32 / xcb surface, `vk.xml` overlay), layout parity vs clang (`--emit-layout`), regen byte-identical, Win + Linux check green.

## User review
- None yet.

## Friction
- Count: 2 (`docs/crux-friction.md`: F-001, F-002 — both `minor`).
