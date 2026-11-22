# Shader build tools (build-time only, never shipped)

RQ-13 (`docs/architecture/rq13-shader-tool.md`) compiles shaders offline with pinned Slang, DXC and SPIRV-Tools
builds (`dependencies.json` keys `slang`, `dxc`, `spirv_tools`; fetched by
`python -I tools/shaders/rhift-shaders.py fetch` into `.local/toolchain/<name>-<version>/`). No tool binary is
committed, linked or redistributed: Rhift and its consumers ship only compiler output of their own shader sources.

Each install keeps the archive's notice files under `.local/toolchain/<name>-<version>/licenses/<name>/`
(hash-stamped in `pins.json`, checked by `verify-tools`). The SPIRV-Tools CI archive carries no notice, so its
license text is committed here.

| Tool | Version | Files used | License / notices (archive paths) |
|---|---|---|---|
| Slang | v2026.22 | `slangc.exe`, `slang-compiler.dll`, `slang-glslang.dll`, `slang-glsl-module.dll` | Apache-2.0 WITH LLVM-exception: `LICENSE`; `LICENSES/` (Apache-2.0, BSL-1.0, CC-BY-4.0, LLVM-exception, LicenseRef-UOI-NCSA, MIT, Unlicense); bundled components `third-party-notices/` (cmark, glslang, lz4, mimalloc, miniz, SPIRV-Tools, unordered_dense) |
| DirectX Shader Compiler | v1.9.2609 | `bin/x64/dxcompiler.dll` | `LICENSE-LLVM.txt` (NCSA) + `LICENCE-MIT.txt` (MIT) + `LICENSE-MS.txt` (Microsoft Software License Terms) |
| SPIRV-Tools | v2026.4 (commit `ef96ed76`) | `install/bin/spirv-val.exe`, `install/bin/spirv-dis.exe` | Apache-2.0: [shader-tools/spirv_tools/LICENSE](shader-tools/spirv_tools/LICENSE), copied from the repo at the pinned commit (sha256 `cfc7749b...3d30`, canonical Apache-2.0 text; no NOTICE file at that commit) |

- DXC: the package does not say which binaries the Microsoft terms cover → treated as covered by all three
  texts. The Microsoft terms allow use "solely for use on Windows" → DXC is a Windows build-host tool only, never
  shipped, never run on other hosts (Linux / macOS CI use of this package is not covered).
- Slang: the LLVM exception covers runtime pieces embedded in compiled output → shipped blobs carry no extra
  notice duty.
- SPIRV-Tools: Khronos CI build (Kokoro `windows-vs2022-amd64-release` continuous #203, built from the v2026.4
  tag commit; SLSA provenance URL in the pin). The project README calls these "untested automated builds", with
  the Vulkan SDK as the official release channel; the SDK ships only as an installer, so it cannot be pinned.
