# RQ-13 shader toolchain: `rhift-shaders` (design doc)

Status: draft 2026-11-15 (lead). Source: `docs/architecture/rhift-requirements.md` RQ-13, §Security (supply chain),
§Verification (shader tool). Seed: Ptah R1.1 (`ptah:tools/build-shaders.py` 725 lines,
`ptah:tools/fetch-shader-tools.py` 274 lines, design `ptah:docs/architecture/gpu-rhi.md` §3 + R1.1 notes).
Lane: parallel to M0 (touches only `tools/shaders/`, `tests/shaders/`, `dependencies.json` shader block).

## Problem
- Slang = one shader language for Rhift + Ptah + Vortex. Each consumer today has or needs its own build script →
  drift in pins, flags, fix-ups, layout checks. RQ-13: Rhift ships one offline tool (CLI + importable library).
- Runtime takes only precompiled blobs + generated layout (RQ-5) → tool output must be deterministic, hash-locked,
  and match the pipeline layout the RHI will see.

## Approach
- Python 3 stdlib only, run `python -I` (Ptah convention), build-time only, never shipped. Package
  `tools/shaders/rhift_shaders/` + CLI `tools/shaders/rhift-shaders.py`. Consumers call CLI from their build
  (Ptah build scripts, Vortex CMake `add_custom_command`).
- Port Ptah logic, generalize: Ptah specifics (Index-0 patch, `PTAH_VERTEX_ID`, WGSL oracle) become manifest
  options, not code paths. Copy with attribution note (same author; Ptah Apache-2.0).

### S1 pins + fetch
- `dependencies.json` `slang` (v2026.22, pins as Ptah), `dxc` (v1.9.2609), `spirv_tools` (spirv-val; source TBD:
  Khronos SPIRV-Tools release artifact or Vulkan SDK component, pinned sha256 + size; fallback = Ptah option A
  `glslang_validateSPIRV` in hash-checked `slang-glslang.dll`, record why).
- `rhift-shaders fetch`: own empty download dir per tool, size + sha256 before extract, entry-name validation (no
  abs / drive / `..` / symlink / dup), allowlist extract with per-file hash + size caps, staging dir renamed last
  → `.local/toolchain/<name>-<ver>/`.
- Before every compile run: tool dirs hold exactly the pinned files (planted DLL → red) + hashes match.

### S2 compile + lock
- Manifest (`shaders.json`, schema 1, read cap 64 KiB): entries {name, source, entry, stage}, targets per entry
  {dxil: profile sm_6_x, spirv: vulkan 1.3 env, wgsl?: optional}, defines (global + per target), fix-ups
  {index0_dual_source, vertex_id_semantic}, tier (T0..), output dir, host-code languages.
- slangc argv-only, env `{SystemRoot, PATH=slang dir;System32}`, empty temp cwd, `-dxc-path`, `-warnings-as-errors
  all`, `-depfile`; any diagnostic = red; diagnostics mapped to source `file:line`.
- SPIR-V → spirv-val (vulkan1.3 env) after fix-ups. Read caps: source/depfile 1 MiB, reflection 4 MiB, blob 16 MiB.
- Lock (`shaders.lock.json`): tool versions + file sha256, flags, per-target profile/defines, fix-ups, input sha256
  (depfile, manifest-relative), output sha256; no absolute paths. `--check` rebuilds out of tree + compares; red on
  any drift. Two runs byte-identical.

### S3 reflection → binding layout
- `-reflection-json` → normalized layout model: sets/spaces, bindings {kind: cbuffer, srv texture (shape, texel
  type), storage buffer (ro/rw, stride), sampler (static?), push constants (size)}, vertex inputs, outputs.
- Manifest declares pipeline layouts (tool-side schema 1; RQ-6 general layouts: push constants, dyn-offset uniforms,
  tables/sets, static samplers). Each entry names its layout; reflection ⊆ declared layout with exact kinds →
  else build error naming entry + binding. Schema is the contract M1 step 1.7 maps to `RhiftPipelineLayoutDesc`.
- Fixtures: off-layout binding, wrong kind, wrong shape, entry-level uniform → each red.

### S4 generated host code
- From layout model + manifest structs: constant/uniform structs, vertex structs, binding-slot enums, blob tables.
- Languages: C (`.h`, `_Static_assert(sizeof/offsetof)`), C++ (same header + `static_assert`, no STL), C3
  (`$assert $sizeof / $reflect offset`). Packing rules from reflection (std140/std430/scalar per target); mismatch
  between DXIL and SPIR-V layouts for one struct = build error.
- Test: compile generated C with `cl /W4 /WX`, C++ with `cl /std:c++20`, C3 with pinned c3c — asserts pass.

### S5 shared modules + review aids (later, on demand)
- `tools/shaders/modules/rhift/*.slang` (color/premul, sRGB, packing) importable by consumers (`-I`).
- `--dump` per-target disassembly + stats. Dev-only hot reload (Slang API, never in ship builds) = later step.

## File map
| Path | Step |
|---|---|
| `dependencies.json` (`slang`, `dxc`, `spirv_tools`) | S1 |
| `tools/shaders/rhift-shaders.py`, `tools/shaders/rhift_shaders/{fetch,toolchain}.py` | S1 |
| `tools/shaders/rhift_shaders/{manifest,compile,fixups,lock}.py` | S2 |
| `tools/shaders/rhift_shaders/{reflect,layout}.py` | S3 |
| `tools/shaders/rhift_shaders/gen_{c,cpp,c3}.py` | S4 |
| `tests/shaders/` (fixtures, negative manifests, python unittest), `tools/check-shaders.ps1` | all |

## Verification (RQ-13 §Verification)
- Two runs byte-identical; flipped output byte → `--check` red; off-layout binding → red; planted DLL in tool dir →
  red; tampered archive → fetch red; generated C / C++ / C3 asserts compile in each language.
- Python unit tests (`python -I -m unittest discover -s tests/shaders`); gate step added to `tools/check.ps1`
  only after M0 lane merges (avoid gate conflicts) — until then `tools/check-shaders.ps1` standalone.
- Security review (supply chain + untrusted archive parsing) at S1 and S2.

## Open calls (defaults taken)
- S-OC1 spirv-val source: pinned SPIRV-Tools artifact [default] vs Ptah option A (glslang validate in slang DLL).
- S-OC2 Python tool [default] vs C3 tool (C3 would share code with Rhift, but subprocess/JSON/zip need std; build-
  time only → Python fine).
- S-OC3 WGSL output: optional target kept for Ptah oracle [default]; Slang WGSL bugs (Ptah §3) documented.

## Implementation notes
(filled per step)
