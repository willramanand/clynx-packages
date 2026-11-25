# Rhift status

## NOW
- **G1 COMPLETE** (G1.0–G1.6 all merged to `master`; cold reviewers + cold verifiers + phase-end trust-boundary security review PASS).
- Direct Crux → D3D12 (Windows WARP + RTX 5090, D3D12 debug layer clean, D-C363 sealed command-list/RTV/fence wrappers) and Direct Crux → Vulkan 1.3 (Windows RTX 5090 + Linux WSL Mesa lavapipe, dynamic loader, dynamic rendering + sync2, Khronos validation + sync validation clean).
- Offscreen golden readback matches `reference/c3/` `triangle.pam` with **tolerance 0** across WARP, RTX 5090 (D3D12 + Vulkan), and Linux lavapipe.
- Win32 HWND + Linux xcb swapchain window demos pass on Windows, WSLg, and Xvfb (dev + release).
- Bindings (`d3d12`, `win32`, `linux`) and shaders (`DXIL`, `SPIR-V`) hash-locked, 100% clang layout parity, byte-identical regen verified.

## NEXT
- User play-test of G1 (`samples/triangle` on D3D12 + Vulkan, Windows + Linux) and review of `docs/crux-friction.md` (`F-001..F-025`) + `docs/architecture/rhift-design.md` §7 H4/H7 inputs.
- **G2** (Rhift core in Crux): wait for Crux H4 + H7 (and high-leverage G1 friction fixes `F-004`, `F-005`, `F-007`, `F-008`, `F-009`, `F-012`, `F-020..F-022`), then start `hal::Backend`, `hal::Null`, `Instance`/`Device`/tokens.

## User review
- `docs/crux-friction.md` (`F-001..F-025`, folded into `docs/architecture/rhift-design.md` §7): 10 `ugly` items (`F-004..F-009`, `F-012`, `F-020..F-022`; 4 with `TEMP WORKAROUND`), 15 `minor` items (`F-001..F-003`, `F-010`, `F-011`, `F-013..F-019`, `F-023..F-025`), plus H4/H7 empirical inputs.

## Friction
- Count: 25 (`docs/crux-friction.md`: 10 `ugly`, 15 `minor`).
