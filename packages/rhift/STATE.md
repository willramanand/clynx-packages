# Rhift status

AUTORUN: target G1, started 2026-11-25

## NOW
- Completed **G1.2 Sample window helpers** (cold reviewer + cold verifier PASS): `samples/common/` (`Window` over dynamic Win32 `WndProc` + Linux `libxcb`, `native()` escape hatch, UTF-16 `to_wide_nul`, OOM-safe teardown, strict xcb event/error checks).
- Gate green Win + Linux (WSLg `DISPLAY=:0` + Xvfb), dev & release.

## NEXT
- **G1.3 Shaders**: `docs/architecture/rhift-design.md` §9 (L1171-1172), §10 R-G8/R-G26 (L1241, L1273); `ROADMAP.md` G1.3; `reference/c3/dependencies.json` (L65-118); `reference/c3/tests/gpu/shaders/tri.slang`.
- Gate: `shaders/triangle.slang` -> DXIL + SPIR-V via hash-checked pinned `slangc`/`dxc`/`spirv-val`, `shaders/shaders.lock.json`, deterministic regen, Crux `@build::embed` test verifying DXIL + SPIR-V magic headers Win + Linux.

## User review
- None yet.

## Friction
- Count: 6 (`docs/crux-friction.md`: F-001..F-003 `minor`, F-004..F-006 `ugly`).
