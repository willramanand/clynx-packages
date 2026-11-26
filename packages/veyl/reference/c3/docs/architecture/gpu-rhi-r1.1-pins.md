# E-RHI R1.1 toolchain pins (research 2026-11-13)

Input for gpu-rhi.md step R1.1. Verified by research lane; archive hashes match GitHub digests. Applied in R1.1 (2026-11-13); deviations (fetch script instead of the bootstrap diff, `.local/toolchain/<name>-<ver>/` dirs) → gpu-rhi.md step R1.1 implementation notes.

R1.1 brief is ready. Both pins exist, both archive hashes match GitHub's published digests, and the smoke tests pass and reproduce. Two doc corrections and one real supply-chain hazard below.

## Pins (verified)
| pin | url | sha256 | size | license |
|---|---|---|---|---|
| slang v2026.22 (pub 2026-11-10, not prerelease) | https://github.com/shader-slang/slang/releases/download/v2026.22/slang-2026.22-windows-x86_64.zip | `dd0c4a86bd44cdb7e9cf712af0c8ebf2fff1bba19fa5e3c128ff87384e8ff17b` | 64105029 | Apache-2.0 WITH LLVM-exception + third-party notices |
| DXC v1.9.2609 (pub 2026-09-29) | https://github.com/microsoft/DirectXShaderCompiler/releases/download/v1.9.2609/dxc_2026_09_29.zip | `ad31b1fc8443175d204f77a611fdb3ef2ec42759bdc2f1167368de24a4a7e7f1` | 32287592 | NCSA + MIT + **Microsoft license terms** (see Licenses) |

- v2026.22 = only 3 days old. Brief's ≥2-weeks fallback applies only if the tag is missing → kept. If lead wants the 2-week rule anyway → v2026.20 (2026-10-17). v2026.21 (11-04) = 9 days old, fails rule too.

## Files needed (tested: 5-file set → output identical to full release set)
| file | sha256 | role |
|---|---|---|
| slangc.exe | `8ae8e2683a90427e07207864921492f620ff171d1a7a990fb120a5f66cfe5ef6` | driver (imports slang-compiler.dll only) |
| slang-compiler.dll | `e789248bf32683474b3777bc0bcded47a1ef03467dabf58f7e826ddf642b091b` | compiler |
| slang-glslang.dll | `f22191fa329af74dd2fc20d9937726b5fd20b8111b3572da1149e0a54a0e5e05` | **required for SPIR-V** (spirv-opt); without it → "failed to load downstream compiler 'spirv-opt'" |
| slang-glsl-module.dll | `d162b6c216e2c06c3634b643e10acc28692a9416e6b5803937b479818b2ebf7f` | without it → slangc **writes a 1.28 MB `slang-glsl-module.bin` into its own dir** each run |
| dxcompiler.dll (bin/x64) | `0689e2fee0a1c9df8662a59680469f24e2a3ad7ce6bbbcc9284f7a83172bfc59` | DXIL downstream |

- Not needed: slang.dll, slang-llvm.dll (84 MB), slang-rt, gfx, slangd, slangi, the standard-module dir, dxil.dll, dxv.exe, dxc.exe.
- All 5 import only OS DLLs (KERNEL32/ADVAPI32/ole32/OLEAUT32/SHELL32) → no VC runtime needed.
- **No dxil.dll confirmed.** DXIL built with no dxil.dll anywhere on the search path. The DXBC hash is non-zero, and the release's own `dxv.exe` gives "Validation succeeded" on both shaders. Release notes back this:
  - 1.8.2502: "validator binaries will no longer be required for signed (hashed) shaders"
  - 1.8.2505: "always use the internal validator instead of searching for an external DXIL.dll"

## Licenses
- Slang `LICENSE` = Apache-2.0 WITH LLVM-exception. The LLVM exception covers runtime pieces embedded in compiled output → no notice duty on committed blobs.
- `third-party-notices/` bundled in the slang zip:
  - cmark: BSD-2 + MIT
  - glslang: BSD-3/BSD-2/MIT/Apache; also carries GPL-3+Bison-exception text for the old grammar ("Bison was removed long ago")
  - lz4: BSD-2
  - mimalloc: MIT
  - miniz: MIT
  - spirv-tools: Apache-2.0
  - unordered_dense: MIT
- `LICENSES/` dir also has BSL-1.0, CC-BY-4.0, NCSA, MIT, Unlicense texts (docs/sources).
- DXC zip has 3 texts: `LICENSE-LLVM.txt` (NCSA), `LICENCE-MIT.txt`, `LICENSE-MS.txt` (Microsoft Software License Terms).
  - MS terms: use "solely for use on Windows"; no redistributing outside its distributables list; no reverse engineering.
  - README says the compiler is NCSA. MS terms plausibly cover closed dxil.dll/dxv. File doesn't say which binaries it covers → **treat the package as both**.
  - **Doc §3 "NCSA" alone is incomplete → fix the wording.**
- Ship status: nothing ships. Tools are build-time only; generated DXIL/SPIR-V = compiler output, not a redistributed tool.
  - Keep the license texts beside the tools in `.local` for the record. No NOTICE or attribution change in the repo.
  - Constraint: a Windows build host is fine; Linux CI using the MS package is unverified.

## Smoke test (scratch, run with PATH cut to System32 only)
- Shader: VS + PS, instanced, cbuffer, dual-source output with `[[vk::index(0/1)]]`, per-target `PTAH_VERTEX_ID`.
- Flags: `-warnings-as-errors all -fvk-use-entrypoint-name -matrix-layout-row-major -reflection-json <p> -depfile <p>` → all accepted, rc=0. DXIL `-profile sm_6_0`.
- 2 runs → vs/fs `.spv`, `.dxil`, all 4 reflection JSONs byte-identical:

  | output | sha256 (first 12) | size |
  |---|---|---|
  | vs.spv | 8e355ff84cea | 1436 |
  | fs.spv | 539e755eda20 | 588 |
  | vs.dxil | 38580deae1de | 4132 |
  | fs.dxil | 5c2a773565ec | 3096 |

- Same bytes with the full release dir as tools and with the source in a different directory → no paths embedded in blobs or JSON (grep confirmed 0 hits).
- Depfile = absolute paths and differs per output dir → don't commit or hash it.
- No E52001 when dxcompiler loads (beside slangc or `-dxc-path <dir>`) → `-warnings-as-errors all` safe. **Doc's "52001 is noise" = only seen when dxc failed to load** (then fatal anyway).
- `-dxc-path` takes a **dir or a path without extension**. Slang adds `.dll` itself → passing `...\dxcompiler.dll` fails to load.
- SPIR-V defaults to 1.5. `-profile spirv_1_5` → identical bytes; `-capability spirv_1_3` ignored (still 1.5) → pin with `-profile`.
- Pinned v2026.22 still **drops Index 0** (spirv-dis: blend var has `Index 1`, color var has `Location 0` only) → patch (b) still needed. spirv-val passes the unpatched module → only naga catches it → keep the "drop patch → wgpu test red" check.
- `SV_VulkanVertexID` → `BuiltIn VertexIndex`, `Capability Shader` only (no DrawParameters) → fix (a) holds.
- spirv-val: **not in the slang release**, and SPIRV-Tools GitHub releases have no binaries (latest-only CI builds, can't pin). Options:
  - **A (default):** pinned `slang-glslang.dll` exports `glslang_validateSPIRV(const uint32_t*, int words)` → call via ctypes.
    - Embeds SPIRV-Tools submodule `b8c3b64` @ v2026.22.
    - Env fixed at Vulkan 1.4 + scalar block layout → laxer than a 1.3 floor. Mitigate: assert header version word == 0x00010500.
    - Tested: valid → True; corrupted bound → False + stderr message.
  - B: Vulkan SDK 1.4.341.1 spirv-val (SPIRV-Tools v2026.1) → already installed on this box, but no hash pin; dev cross-check only.
  - C: build SPIRV-Tools v2026.4 from source → clean pin + exact env. Backlog if A's laxness bites.

## Hazard found (supply chain)
- User PATH has `C:\VulkanSDK\1.4.341.1\Bin`, which holds its own `dxcompiler.dll` + `slang-glslang.dll`.
- With dxcompiler missing beside slangc, slangc silently loads the SDK's copy → rc=0, **different DXIL bytes**. Same fallback for slang-glslang.
- Doc's "isolated run → failed to load 'dxc'" only holds with a clean PATH.
- Fix in `build-shaders.py`:
  - child env = `{SystemRoot, PATH=<shader dir>;%SystemRoot%\System32}`;
  - always pass `-dxc-path <shader dir>`;
  - check the 5 files' sha256 against the lock before each run;
  - argv list, no shell; rc≠0 = fail (slangc errors return 127).

## Proposed `dependencies.json` (add keys; existing loop reads keys by name → unaffected)
```json
  "slang": {
    "version": "v2026.22",
    "url": "https://github.com/shader-slang/slang/releases/download/v2026.22/slang-2026.22-windows-x86_64.zip",
    "sha256": "dd0c4a86bd44cdb7e9cf712af0c8ebf2fff1bba19fa5e3c128ff87384e8ff17b",
    "bin": ["bin/slangc.exe", "bin/slang-compiler.dll", "bin/slang-glslang.dll", "bin/slang-glsl-module.dll"],
    "notices": ["LICENSE", "LICENSES/", "third-party-notices/"]
  },
  "dxc": {
    "version": "v1.9.2609",
    "url": "https://github.com/microsoft/DirectXShaderCompiler/releases/download/v1.9.2609/dxc_2026_09_29.zip",
    "sha256": "ad31b1fc8443175d204f77a611fdb3ef2ec42759bdc2f1167368de24a4a7e7f1",
    "bin": ["bin/x64/dxcompiler.dll"],
    "notices": ["LICENSE-LLVM.txt", "LICENCE-MIT.txt", "LICENSE-MS.txt"]
  }
```

## Proposed `tools/bootstrap.ps1` diff
- Install = `.local/toolchain/shader/`, flat: 5 bins, + `licenses/<name>/...`, + `pins.txt` stamp.
- Allowlist-only extraction.
- **DXC zip entries use backslashes** (`bin\x64\...`) → normalize before matching.
```diff
-Write-Host 'Pinned local C3 and wgpu-native are ready. No global installation changed.'
+Add-Type -AssemblyName System.IO.Compression.FileSystem
+$shader = Join-Path $local 'toolchain/shader'
+$stamp = Join-Path $shader 'pins.txt'
+$pins = (@('slang', 'dxc') | ForEach-Object { "$_ $($deps.$_.version) $($deps.$_.sha256)" }) -join "`n"
+if (!(Test-Path -LiteralPath $stamp) -or (Get-Content -LiteralPath $stamp -Raw).Trim() -ne $pins) {
+    $staging = "$shader.new"
+    if (Test-Path -LiteralPath $staging) { Remove-Item -LiteralPath $staging -Recurse -Force }
+    New-Item -ItemType Directory -Path $staging | Out-Null
+    foreach ($name in @('slang', 'dxc')) {
+        $dep = $deps.$name
+        $archive = Join-Path $local "$name.zip"
+        if (!(Test-Path -LiteralPath $archive)) {
+            Write-Host "Fetching $name $($dep.version) (shader build tool, never shipped)"
+            Invoke-WebRequest -Uri $dep.url -OutFile $archive
+        }
+        if ((Get-FileHash -LiteralPath $archive -Algorithm SHA256).Hash.ToLowerInvariant() -ne $dep.sha256) {
+            throw "$name archive does not match dependencies.json"
+        }
+        $found = 0
+        $zip = [System.IO.Compression.ZipFile]::OpenRead($archive)
+        try {
+            foreach ($entry in $zip.Entries) {
+                $path = $entry.FullName -replace '\\', '/'
+                if ($path.EndsWith('/')) { continue }
+                if ($path -match '(^|/)\.\.(/|$)' -or $path.StartsWith('/') -or $path -match ':') { throw "$name: unsafe entry $path" }
+                $target = $null
+                if ($dep.bin -contains $path) { $target = Join-Path $staging ($path.Split('/')[-1]); $found++ }
+                elseif ($dep.notices | Where-Object { $path -eq $_ -or ($_.EndsWith('/') -and $path.StartsWith($_)) }) {
+                    $target = Join-Path $staging "licenses/$name/$path"
+                }
+                if ($target) {
+                    New-Item -ItemType Directory -Path (Split-Path $target -Parent) -Force | Out-Null
+                    [System.IO.Compression.ZipFileExtensions]::ExtractToFile($entry, $target, $false)
+                }
+            }
+        } finally { $zip.Dispose() }
+        if ($found -ne $dep.bin.Count) { throw "$name archive is missing pinned binaries" }
+    }
+    Set-Content -LiteralPath (Join-Path $staging 'pins.txt') -Value $pins -NoNewline
+    if (Test-Path -LiteralPath $shader) { Remove-Item -LiteralPath $shader -Recurse -Force }
+    Move-Item -LiteralPath $staging -Destination $shader
+}
+Write-Host 'Pinned local C3, wgpu-native and shader tools (slangc + dxc, build-time only) are ready. No global installation changed.'
```
- Remove-Item only touches the bootstrap-owned regenerable tool dir, never user data.
- Lock schema 1 also stores the 5 per-file sha256s above → `build-shaders.py` refuses a tampered `.local`.

## Index-0 patch: pure stdlib Python works (proven in scratch)
- Parse: little-endian words. Header = 5 words (magic 0x07230203, version, generator, bound, schema). Each instruction word0 = `(wordcount<<16)|opcode`. Reject a misaligned module, wc==0, overrun, or bad magic.
- Collect:
  - `OpDecorate`(71) with Location(30) → id→loc;
  - Index(32) → id→idx;
  - `OpVariable`(59) with storage class Output(3).
  - **Must filter on Output**: the input `%i_color` also has Location 0.
- Rule: for each Output var with `Index 1` at loc L → its partner = Output var at loc L with no Index.
  - Insert `[0x00040047, id, 32, 0]` right after the partner's Location decoration.
  - Annotation section (logical layout §2.4, after debug/OpName, before types) has no internal order rule.
  - No new IDs → bound unchanged.
  - 0 or >1 partners → error.
  - Partner already has Index 0 → no-op + notice "upstream fixed, drop patch". (My proof script errors there; fix in the real tool.)
- Result: fs.spv 588→604 B. spirv-dis shows `OpDecorate %entryPointParam_fs_main_color Index 0`. spirv-val vulkan1.2 ok and in-process validator True.
- Order: compile → patch → validate → hash into lock. `--check` reruns the whole chain.

## Open risks
1. Doc §3 needs 3 fixes:
   - "NCSA" → NCSA+MIT+MS terms;
   - "52001 noise" → only seen when dxc fails to load;
   - "isolated run" claim → holds only with a clean PATH.
2. Slang tag age 3 days (above).
3. Reflection JSON gives vertex inputs as **location + type only, no byte offsets/stride** (`varyingInput`). The 132 B Quad offsets + `$assert` need a packing rule of our own in `build-shaders.py`, or the struct mirrored in a StructuredBuffer to get Slang's layout → settle in R1.1.
4. Validator choice A depends on an undocumented export + fixed vk1.4 env. Version-word assert + naga test cover it; C = backlog.
5. SPIR-V 1.5 needs Vulkan ≥1.2; doc probes 1.3 → ok. Pin `-profile spirv_1_5` in the lock flags.
6. Not covered here: wgpu-native pin is v29.0.1.1 but doc cites wgpu 30 spv-in.

Sources:
- [slang v2026.22 release](https://github.com/shader-slang/slang/releases/tag/v2026.22)
- [DXC v1.9.2609 release](https://github.com/microsoft/DirectXShaderCompiler/releases/tag/v1.9.2609)
- [DXC v1.8.2502 notes](https://github.com/microsoft/DirectXShaderCompiler/releases/tag/v1.8.2502)
- [DXC v1.8.2505 notes](https://github.com/microsoft/DirectXShaderCompiler/releases/tag/v1.8.2505)
- [DXC README license](https://github.com/microsoft/DirectXShaderCompiler/blob/main/README.md)
- [slang-glslang.cpp @ v2026.22](https://github.com/shader-slang/slang/blob/v2026.22/source/slang-glslang/slang-glslang.cpp)
- [SPIRV-Tools releases (no binaries)](https://github.com/KhronosGroup/SPIRV-Tools/releases)
- slangc reference: `share/doc/slang/command-line-slangc-reference.md` in the pinned zip