# Shader build tools (build-time only, never shipped)

E-RHI R1.1 compiles shaders offline with pinned Slang and DXC releases
(`dependencies.json` keys `slang`, `dxc`; fetched by `python -I tools/fetch-shader-tools.py`
into `.local/toolchain/`). No tool binary is committed, linked or redistributed. The committed
DXIL/SPIR-V blobs are compiler output of Ptah's own shader sources.

The license texts below are exact copies from the pinned archives, kept for the record.

| Tool | Version | Files used | License / notices |
|---|---|---|---|
| Slang | v2026.22 | `slangc.exe`, `slang-compiler.dll`, `slang-glslang.dll`, `slang-glsl-module.dll` | [Apache-2.0 WITH LLVM-exception](shader-tools/slang/LICENSE); [license texts](shader-tools/slang/LICENSES/); bundled components (cmark, glslang, lz4, mimalloc, miniz, SPIRV-Tools, unordered_dense): [third-party notices](shader-tools/slang/third-party-notices/) |
| DirectX Shader Compiler | v1.9.2609 | `bin/x64/dxcompiler.dll` | [NCSA](shader-tools/dxc/LICENSE-LLVM.txt) + [MIT](shader-tools/dxc/LICENCE-MIT.txt) + [Microsoft Software License Terms](shader-tools/dxc/LICENSE-MS.txt) |

- The DXC package does not say which binaries the Microsoft terms cover, so the package is treated as
  covered by all three texts. The Microsoft terms limit use to Windows; the tool runs only on a Windows build
  host here (Linux CI use of this package is unverified).
- The LLVM exception in Slang's license covers runtime pieces embedded in compiled output, so the committed
  blobs carry no extra notice duty.
