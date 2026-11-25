# Rhift roadmap (Crux)

Design: `docs/architecture/rhift-design.md` (G0, accepted 2026-11-21; §2 Principle 12 Design bar, §11 U1-U10).
Archived C3 tree: `reference/c3/` (reference only, never linked or ported line by line).
Friction log: `docs/crux-friction.md`.

## G1: Direct D3D12 + Vulkan from Crux (window + triangle, Windows + Linux)

- [x] **G1.0 Repo skeleton**: Crux package `rhift` (`crux.toml`, `src/`, `tests/`, gate scripts `tools/check.ps1` and `tools/check-linux.sh`), `.gitignore` clean, C3 stays in `reference/c3/`.
  - Check: `crux build` + `crux test` smoke suite green on Windows and Linux (WSL).
- [x] **G1.1 Bindings**: `crux bind-c` → `bindings/vulkan` (+ Win32 / xcb surface headers, `vk.xml` overlay), COM mode (`--com` + overlay) → `bindings/d3d12` (bundles DXGI for shared nominal types); lock file + regen script; generated layout tests vs clang (`size_of` / `offset_of`).
  - Check: layout tests green on Windows + Linux; regen byte-identical; D3D12 command-list methods stay `unsafe` (D-C363).
- [x] **G1.2 Sample window helpers**: minimal Win32 (`WndProc`) and Linux xcb helpers in `samples/common/` (not Rhift core).
  - Check: window opens, receives resize/close events, closes cleanly on Windows and Linux (WSLg / Xvfb).
- [ ] **G1.3 Shaders**: `shaders/triangle.slang` → DXIL + SPIR-V via pinned `slangc` / `dxc` / `spirv-val` (reusing C3 tool pins as data), hash lock + `@embed` in Crux.
  - Check: blobs hash-locked, `spirv-val` clean, regen deterministic, Crux test verifies embedded magic headers.
- [ ] **G1.4 D3D12 triangle**: device (WARP + real GPU), queue, fence, swapchain (HWND flip), root signature, PSO, draw, present; small safe Rhift command-list layer owning lifetimes (D-C363); offscreen render + readback golden.
  - Check: golden PAM matches `reference/c3/` triangle golden (tolerance 0) on both WARP and real GPU; D3D12 debug layer clean; window demo builds and runs.
- [ ] **G1.5 Vulkan triangle (Win + Linux)**: instance (dylib loader), device, dynamic rendering, sync2, swapchain (Win32 / xcb), offscreen render + readback golden.
  - Check: same golden as G1.4 (tolerance 0) on Windows real GPU + software/WARP (where available) and Linux WSL lavapipe; Vulkan validation + sync validation clean.
- [ ] **G1.6 G1 review**: fold `docs/crux-friction.md` into `docs/architecture/rhift-design.md` §7 + H4 / H7 inputs; trust-boundary security review (shader blobs, bindings/overlay parsing, image readback); full Win + Linux gate green.
  - Check: fresh reviewer PASS; full gate green; ready for user play-test (window + triangle on D3D12 + Vulkan, Windows + Linux).

## Later milestones (see `docs/architecture/rhift-design.md` §9)

- **G2**: Rhift core in Crux (`hal::Backend`, `hal::Null`, `Instance`/`Device`/tokens, queues/retire, OffsetAllocator, resources/bindings/pipelines, recording, swapchain/frames, Crux shader tool, `rhift::graph` v1, S3 compile-time/size check, ≤ 5% vs raw twin).
- **G3**: Parity with C3 scenarios, goldens, perf vs `c3-final`, T1 Vortex-shaped sample.
- **G4**: C ABI export (`rhift.h`), 1e6 fuzz, panic reachability gate, ADOPT/export, Ptah/Vortex adapter smoke, package publish.
