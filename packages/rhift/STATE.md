# Rhift status

AUTORUN: target G1, started 2026-11-25

## NOW
- Completed **G1.5 Vulkan triangle (Win + Linux)** (cold reviewer + cold verifier PASS): dynamic `vulkan-1.dll` / `libvulkan.so.1` loader (zero import lib), Vulkan 1.3 dynamic rendering + sync2 + `shaderDrawParameters`, negative-height viewport, offscreen golden matching `triangle.pam` (tolerance 0, 0 validation messages with Khronos validation + sync validation ON) on Windows RTX 5090 and Linux WSL lavapipe, Win32 HWND + Linux xcb swapchain demos pass on dev & release.
- Gate green Win + Linux (WSL), dev & release.

## NEXT
- **G1.6 G1 review**: fold `docs/crux-friction.md` (`F-001..F-011`) into `docs/architecture/rhift-design.md` §7 + H4/H7 inputs; run phase-end trust-boundary security review across all G1 code; run full Win + Linux dev + release gates + byte-identical regen checks; close G1 and remove `AUTORUN:` line.

## User review
- None yet.

## Friction
- Count: 11 (`docs/crux-friction.md`: F-001..F-003, F-010, F-011 `minor`; F-004..F-009 `ugly`).
