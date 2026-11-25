# Rhift status

## NOW
- **G1 COMPLETE** (G1.0–G1.6 merged + G1 post-review cleanup adopting Crux team feedback: `wraps AllocError`, `memory::set_bytes`, `Slice.eq`, `std::collection::extend_from_slice` / `try_extend_from_slice`, and formatted `io::println($"...")` / `io::eprintln($"...")`).
- Direct Crux → D3D12 (Windows WARP + RTX 5090, D3D12 debug layer clean, D-C363 sealed command-list/RTV/fence wrappers) and Direct Crux → Vulkan 1.3 (Windows RTX 5090 + Linux WSL Mesa lavapipe, dynamic loader, dynamic rendering + sync2, Khronos validation + sync validation clean).
- Offscreen golden readback matches `reference/c3/` `triangle.pam` with **tolerance 0** across WARP, RTX 5090 (D3D12 + Vulkan), and Linux lavapipe.
- Win32 HWND + Linux xcb swapchain window demos pass on Windows, WSLg, and Xvfb (dev + release).

## NEXT
- Wait for user go-ahead before starting **G2** (Crux team landing `RF1.a`–`RF1.m` + H4/H7 prerequisites in `cairn`).
- Until then: G1 cleanup, docs, tests, and friction tracking only.

## User review
- `docs/crux-friction.md` (`F-001..F-028`) updated with Crux team 2026-11-25 dispositions: 1 fully rejected (`F-027`, bind-c header fix coming), 3 partially rejected (`F-015`, `F-020`, `F-022`), 2 partially resolved as already existing (`F-023`, `F-024`), 22 fully accepted (`RF1`) + accepted halves of the 5 partial entries.

## Friction
- Count: 28 total — 1 rejected (`F-027`), 2 partially resolved/exists (`F-023`, `F-024`), 3 partially rejected (`F-015`, `F-020`, `F-022`), 22 accepted/open (`RF1`).
