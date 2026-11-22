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
- `dependencies.json` `slang` (v2026.22, pins as Ptah), `dxc` (v1.9.2609), `spirv_tools` (v2026.4 spirv-val +
  spirv-dis from Khronos SPIRV-Tools CI build #203 of the tag commit, pinned sha256 + size; why + fallback in
  Implementation notes S1).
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
- H.1 D hardening: depfile inputs must be absolute (relative = red, never cwd-resolved); lock path ≠ manifest path
  (case-folded); manifest read once per build / check (hashed bytes = parsed bytes); `vertex_id_semantic` check is
  data flow (each id load only feeds `OpISub id, base`, else red); fetch download bounded by a 1800 s wall clock.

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
| `tools/shaders/rhift_shaders/{hostgen,gen_c,gen_c3}.py` (C + C++ share `gen_c`), `tests/shaders/run_cl.ps1` | S4 |
| `tests/shaders/` (fixtures, negative manifests, python unittest), `tools/check-shaders.ps1` | all |

## Verification (RQ-13 §Verification)
- Two runs byte-identical; flipped output byte → `--check` red; off-layout binding → red; planted DLL in tool dir →
  red; tampered archive → fetch red; generated C / C++ / C3 asserts compile in each language.
- Python unit tests (`python -I -m unittest discover -s tests/shaders`) via `tools/check-shaders.ps1`, a
  `tools/check.ps1` step since H.1 D1: tools required (unfetched / partial = red; `-AllowUnfetched` = loud SKIP, off
  the gate), summary parsed vs `tools/floors.json` (`shader_tests_run`, ≤ `shader_tests_skipped_max` skips).
- GPU tests load blobs through `tests/c/gpu/gpu_blob.h`: sha256 vs the generated `gpu_shaders.h` table, mismatch =
  red; `tests/c/blob_check.c` gate step (cl + gcc) checks every row + tamper cases (H.1 D1).
- Security review (supply chain + untrusted archive parsing) at S1 and S2.

## Open calls (defaults taken)
- S-OC1 spirv-val source: pinned SPIRV-Tools artifact [default] vs Ptah option A (glslang validate in slang DLL).
  → decided S1: Khronos CI artifact of the v2026.4 tag (see Implementation notes S1).
- S-OC2 Python tool [default] vs C3 tool (C3 would share code with Rhift, but subprocess/JSON/zip need std; build-
  time only → Python fine).
- S-OC3 WGSL output: optional target kept for Ptah oracle [default]; Slang WGSL bugs (Ptah §3) documented.

## Implementation notes
### S1 (done)
- Pins `dependencies.json` `slang` v2026.22 + `dxc` v1.9.2609 (as Ptah) + `spirv_tools` v2026.4 (`spirv-val.exe`,
  `spirv-dis.exe`): archive sha256 + size + per-file sha256 + notices + `notices_sha256`; extra keys
  (`license`, `provenance`) ignored.
- S-OC1: SPIRV-Tools GitHub releases have no assets; README names the Vulkan SDK (installer only) as official.
  Khronos Kokoro CI keeps per-build zips (`storage.googleapis.com/spirv-tools/.../continuous/<n>/<ts>/install.zip`);
  build #203 = tag commit `ef96ed76`, SLSA in-toto subject sha256 == pin. spirv-val static (MSVC runtime only),
  `--version` = v2026.4. Risk: README calls CI zips "untested automated builds"; renamed jobs lost their history
  (vs2019 job gone) → URL may vanish → fetch red, never drift; cached archive / `--archive` keep working.
  Fallback if it vanishes: Ptah option A or source build.
- API: `toolchain.verify_tools(root) -> Toolchain` (`.slangc`, `.dxc_dir`, `.spirv_val`, `.lock_entry()` = versions +
  sha256, no paths); S2 calls it before every compile. Tool dir = flat bins + `licenses/<name>/` + `pins.json`
  stamp (hash of every file; bins + notice-set digest must equal dependencies.json). CLI `fetch [--only N]
  [--archive N=PATH]`, `verify-tools`.
- Gate `pwsh tools/check-shaders.ps1`: 71 unit tests (1 opt-in skip: `RHIFT_SHADERS_NET=1` real fetch) +
  verify-tools when fetched. Real tools: pinned spirv-val accepts / rejects hand-built modules, agrees with SDK copy.
- Licenses: `third_party/shader-tools.md`; SPIRV-Tools LICENSE committed (CI zip has none).

### S2 (prototype, done)
- Modules `manifest.py` (schema 1, 64 KiB cap, unknown keys red, argv strings allowlisted: no `-` lead, no space;
  paths relative inside manifest dir, no `..` / device names; output names case-fold unique), `fixups.py`
  (Ptah `patch_index0` port + `vertex_id_semantic` define → `SV_VulkanVertexID` / `SV_VertexID`), `compile.py`
  (build / check / write), `lock.py`. CLI `compile <manifest> [--check]`; `--root` = tool root, independent of
  manifest dir.
- Per run: `verify_tools` first; slangc + spirv-val argv only, env `{SystemRoot, PATH=tool dir;System32}`, fresh empty
  temp cwd, stdin closed, 120 s timeout, output capped 64 KiB; rc != 0 or any output = red. Flags `-warnings-as-errors
  all -fvk-use-entrypoint-name -matrix-layout-<manifest>`; DXIL `-dxc-path <dxc dir>`; source passed absolute.
- Diagnostics: slangc `error[E..]: msg` + `--> path:line:col` (and GNU `path(line):`) → `rel:line:col: error[E..]: msg`
  first, then raw text with manifest / temp dir prefixes stripped.
- Checks: SPIR-V version word == profile, spirv-val `--target-env vulkan1.3` after fix-ups; DXIL = `DXBC` + nonzero
  hash (pinned dxc signs; unsigned → red). Depfile inputs (incl. imported modules) must lie in manifest dir →
  hashed into lock.
- Lock: sorted keys, LF, ASCII; manifest name + sha256, `Toolchain.lock_entry()`, flags, tier, per-target profile /
  env / merged defines, fix-ups + `applied` notes, entries, inputs, outputs. `--check` builds in temp, red on
  differing / missing / extra file in output dir + differing lock. `write` drops stale `.dxil/.spv`, lock last.
- Tests `tests/shaders/test_compile.py` (28): fixture `fixtures/basic` (VS/PS via imported module + CS, both
  fix-ups on) → 6 blobs + lock; spirv-val green; two builds from different dirs byte-identical, no abs path in
  lock; `--check` green / red on flipped byte, lock edit, missing, extra, source edit; `fixtures/bad` →
  `bad.slang:4:12: error[E30015]`; unfetched root red; symlinked source red; 39 bad-manifest subtests (lock must end `.lock.json`: never overwrites manifest / source).
- Deviations: WGSL target rejected ("not yet", S-OC3 deferred); reflection JSON not requested (S3); `tier` /
  `host_code` validated + recorded only. No real dual-source shader fixture (Index-0 patch tested on hand-built
  SPIR-V). Prototype: no mutant / red-proof round, no security review yet (hardening milestone).

### S3 (prototype, done)
- Modules `layout.py` (manifest `layouts`, schema + slot rules in its docstring = contract for M1 1.7
  `RhiftPipelineLayoutDesc`), `reflect.py` (reflection → model + fit). Manifest: `layouts` required, each entry
  `layout` required (names a declared one). slangc gets `-reflection-json` into the temp work dir (never
  `output_dir`), read capped 4 MiB, JSON errors (incl. recursion) → red.
- Slot identity (set, binding): Vulkan set/binding; D3D `register(<class><binding>, space<set>)`, class by kind
  (uniform_buffer b, texture + ro storage t, rw storage + storage_texture u, sampler s). Probe: `vk::binding` alone
  → DXIL auto per-class regs in space 0; `register` alone → E39029 + SPIR-V collisions → shaders must carry both.
- Kinds: uniform_buffer {dynamic_offset}, texture / storage_texture {shape 1d|2d|2d_array|3d|cube|cube_array,
  texel}, storage_buffer {access read|read_write, stride; 0 = byte-address}, sampler {static: {filter, address} |
  null}. Push constants {name, size ≤ 128, d3d_space, d3d_register}; D3D slot must not coincide with a declared
  (set, binding). dynamic_offset + static = declared-only (reflection blind), copied to lock.
- Fit: every module global (Slang lists all, used or not) on a declared slot, same name, exact kind + shape / texel
  / access / stride, one per slot, DXIL register class matches kind. Push: SPIR-V `pushConstantBuffer` (+ Slang's
  shadow slot == declared D3D slot), DXIL cbuffer at declared D3D slot; reflected size ≤ declared. Red: loose
  global uniforms (`$Globals`), entry-level uniforms (Ptah `_check_entry_node` port + entry scope kind), unknown
  type flags (allowlist), arrays / parameter blocks / multisample ("not yet"). Probed real shapes 1d/2d/2d_array/3d/cube/cube_array +
  `multisample` key; `SamplerComparisonState` reflects = `SamplerState` → undetectable, fits `sampler`.
- Model per entry × target (no cross-target equality: push 16 B SPIR-V scalar vs 12 B DXIL; vertex-id semantic
  differs): bindings (+ reflected cbuffer size), push {name, size}, inputs / outputs {name, semantic,
  semantic_index, location | null for SV}, thread_group_size. Lock: `layouts` + `entries.<name>.{layout,
  reflection}`.
- Fixture `basic` now uses layouts `raster` (frame cbuffer dyn-offset, albedo 2d float4, static sampler, push) +
  `compute` (rw uint stride 4, ro struct stride 32). Probe find: std430 `uint3` after `uint` → 48 B SPIR-V vs
  32 B DXIL stride → fit red until struct agrees on both targets.
- Tests `tests/shaders/test_layout.py` (24): schema 25 bad-layout subtests; canned fit (both targets) incl. slot
  taken twice, rw-as-texture, D3D class, push rules, malformed; real compiles red: off-layout binding, wrong kind,
  wrong shape, entry-level uniform, loose global (each asserts entry + binding + reason; shown failing with fit
  disabled); happy single entry. `test_compile.py` +1 lock/model test. Gate 124 tests (1 opt-in skip).
- Deviations: bindless tier, resource arrays, multisample not yet (red); comparison sampler not distinguishable
  (user review: static comparison sampler needs a declared-only flag later). Varyings scalar / vector only (matrix /
  array varying red). Negative cases = temp variants of `basic`, not committed fixture dirs. `layouts` + entry
  `layout` now required, manifest + lock schema stay 1 (unreleased prototype). `storage_texture` kind added beyond
  brief (RQ-6 general). No mutant round / reviewer (prototype).

### S4 (prototype, done)
- Modules `hostgen.py` (reflection -> host model, cross-target check), `gen_c.py` (one `.h` for C11 + C++20:
  `<PREFIX>_STATIC_ASSERT` -> `_Static_assert` / `static_assert`, `<stddef.h>` + `<stdint.h>` only), `gen_c3.py`
  (`module <prefix>;`, `$assert T::size` + `$reflect(T.f).offset`, `char*` strings -> builds `--use-stdlib=no`).
- Manifest: `host_code` [c|cpp|c3] now generates; `host_prefix` (required with it: C prefix, C3 module, file stem);
  `host_target_specific` [struct names]. Output `<output_dir>/<prefix>.h` (c or cpp) + `<prefix>.c3`; in `files`
  before the lock -> hashed in `outputs`, `--check` covers them; `write` drops a stale `.h` / `.c3` only when it
  carries the `GENERATED by rhift-shaders` marker (hand-written files stay; `--check` flags them). Lock `host`
  key (structs, vertex, constants, blobs) only when host_code set (locks without it unchanged).
- Structs: cbuffer / push element structs + structured-buffer element structs (+ nested) from raw reflection of
  every entry x target; one name = one layout. Fields (name, type, offset, size) must agree across targets, else
  `struct X field f: offset 4 [dxil ...] != 8 [spirv ...]`; listed target-specific -> `XDxil` / `XSpirv`. Host
  layout: offset order, explicit `_pad<n>` gaps + tail, 4-byte scalars (float / int32 / uint32) -> natural C / C3
  layout == reflected. Red: overlap, array stride != element size (cbuffer `float a[2]`), padded matrix (3x3 in
  cbuffer), half / bool / double, nested arrays, empty struct, `_pad<n>` field name, C3-illegal names (only when c3
  asked), C/C++ keywords, generated constant / type name collisions (`BLOB_COUNT`, `blob`, `<entry>_vertex`).
  Matrices: row_major -> rows outer (C `[rows][cols]`), column_major -> columns outer; padded ones red.
- Open call (brief says mismatch = error): block structs differing only in tail size take the larger (probe: Slang
  DXIL cbuffer `Scene` 136 vs SPIR-V std140 144; push `Draw` 12 vs 16; fields identical). Exact size still required
  for nested / array / storage-element structs (stride). Host push struct may be larger than DXIL root constants:
  RHI uploads the declared layout size.
- Vertex: vertex entries' located inputs (S3 model, same name / location / type / semantic on both targets) -> one
  interleaved packed stream in location order (reflection has no offsets: host's choice) + `_LOCATION` / `_OFFSET`
  / `_SEMANTIC` / `_SEMANTIC_INDEX` / `_VERTEX_STRIDE` constants. SV-only inputs -> no struct.
- Slots from declared layouts: `<LAYOUT>_<BINDING>_{SET,BINDING,D3D_SPACE,D3D_REGISTER,D3D_CLASS}`, push
  `_PUSH_{SIZE,D3D_SPACE,D3D_REGISTER}`. Blob table: `{name, entry, stage, dxil, dxil_sha256, spirv,
  spirv_sha256}` (file names beside the header; "" for an absent target) + `BLOB_<ENTRY>` indices.
- Tests `tests/shaders/test_hostcode.py` (17): canned model rules (tail max, offset mismatch + target-specific,
  nested exact size, 6 unexpressible layouts, unknown target-specific, C3 / keyword names, 6 bad manifest host
  keys, matrix memory order per layout, name collisions); real `fixtures/host` (vertex attrs, nested struct, float4 array, row-major float4x4, push, struct storage
  buffer): lock + outputs, two dirs byte-identical, `--check` red on header byte flip, dropped language cleaned (foreign `.h` kept),
  real `float a; float2 b` cbuffer red then green as target-specific; generated C (`cl /std:c11 /W4 /WX`), C++
  (`/std:c++20 /W4 /WX`), C3 (pinned `tools/c3c.ps1`, `--use-stdlib=no`) compile with a use file; flipped offset
  -> each compiler red with the assert message. cl via `tests/shaders/run_cl.ps1` (dot-sources `tools/lib/msvc.ps1`).
  Gate 141 tests (1 opt-in skip).
- Deviations: C + C++ one emitter / one header (file map said `gen_cpp`). Compiler tests skip (not fail) when pwsh /
  MSVC / pinned c3c missing. No mutant round / reviewer (prototype).

### S1 security review (untrusted archive + supply chain)
| Mitigation | Test (`tests/shaders/test_fetch.py`) |
|---|---|
| own empty download dir per tool; cache reused only as sole verified entry | `test_cached_bad_archive_refetched_into_empty_dir`, `test_valid_cache_with_stray_file_is_wiped` |
| https only: plain-http handler replaced, each redirect hop refused unless https before it is followed | `test_redirect_hop_to_http_refused_before_follow`, `test_https_to_https_redirect_followed`, `test_opener_has_no_plain_http`, `test_download_requires_https_including_redirects`, `Pins` (`http url`) |
| stream capped at pinned size; short stream red | `test_download_stream_longer_than_pin_rejected`, `..._shorter_...`, `..._exact_...` |
| size + sha256 before parsing, on the same open handle the zip parser reads; archive must be a plain file (no link) | `test_wrong_size_rejected_before_extract`, `test_tampered_archive_rejected`, `test_zip_parser_reads_the_verified_handle_not_the_path`, `test_symlinked_archive_override_rejected`, `Cli` |
| every entry name validated, extracted or not (abs / drive / UNC / ADS / `..` / `.` / empty / NUL / control / device / trailing dot+space / length) | `test_each_unsafe_name_rejected` (24 subtests), `test_unsafe_name_in_unextracted_entry_rejects_archive` |
| symlink entry red | `test_symlink_entry_rejected` |
| duplicates red: exact, case-folded, slash-normalized, file vs dir / parent | `test_exact_duplicate_rejected`, `test_case_duplicate_rejected`, `test_slash_normalized_duplicate_rejected`, `test_file_vs_dir_clash_rejected` |
| allowlist extract (pinned bins flat + notices only) | `test_happy_path_allowlist_only` |
| per-file sha256; missing bin red | `test_tampered_binary_rejected`, `test_missing_binary_rejected` |
| caps: bin, notice, notice total, entry count, streamed (lying header) | `test_oversized_binary_rejected`, `test_oversized_notice_rejected`, `test_notice_total_capped`, `test_entry_count_capped`, `test_stream_longer_than_declared_size_capped` |
| corrupt / smuggled zip data → red, not crash | `test_corrupt_archive_data_is_fetch_error`, `test_local_header_name_mismatch_rejected` |
| staging renamed last; old dir parked as `.old` and restored if either rename fails; failure leaves no staging | `test_fetch_with_local_archive_installs_atomically`, `test_failed_install_keeps_previous_dest`, `test_swap_fails_on_open_file_keeps_dest`, `test_swap_fails_on_staging_rename_restores_dest` |
| verify-tools red on extra / missing / changed file, extra dir, symlink, junction, NTFS alternate data stream (file, subdir, tool dir), foreign stamp; edited stamp cannot launder a bin, root file or notice (`notices_sha256` pinned) | `VerifyTools` (15 tests), `test_notice_set_differs_from_pin_rejected`, `Cli` (planted `dxil.dll`) |
| no create / rmtree / rename through a link / junction at any component below root (`.local`, `.local/toolchain`, `downloads`, `downloads/<tool>`, tool dir, `.new`, `.old`, `licenses/`; `toolchain.require_plain`, re-checked at each step so a parent swapped to a junction mid-fetch (after extract, before the stamp, before / between the swap renames, on rollback) is refused; `licenses/` before mkdir), nor outside root (lexical + resolve backstop); `pins.json` exclusive create; verify-tools red on a link at any component of tool dir / `.new` / `.old` / downloads | `test_junction_tool_dir_is_red`, `test_junction_at_staging_old_or_downloads_never_followed`, `test_junction_at_any_parent_never_followed_by_fetch`, `test_valid_tool_behind_parent_junction_is_red`, `test_require_plain_refuses_paths_outside_root`, `test_junction_at_licenses_refused_before_mkdir`, `test_parent_swapped_mid_extract_then_failure_never_deletes_through_it`, `test_parent_swapped_mid_swap_never_renames_or_deletes_through_it`, `test_parent_swapped_after_extract_never_written_through`, `test_stamp_never_overwrites_a_planted_file`, `test_installed_tool_with_junction_at_staging_or_old_is_red` |
| pins validated (version charset, https, hex sha, notices digest, size bounds, paths, flat-name collisions, reserved names) | `test_bad_pins_rejected` (20 subtests), `test_deps_read_capped` |
- Red proofs (mutation, then restored): drop casefold / extra-file / archive-sha / symlink / `:` / stream cap /
  notice-digest / swap rollback / staging cleanup / redirect-hop / `_remove_tree` link / archive link / ADS check / parent-component walk (leaf-only) / resolve backstop / verify downloads walk / `verify_tool_dir` leaf link / licenses pre-mkdir guard / `extract(archive path)` / bare rollback rmtree / swap pre-check / unguarded `.old` restore / verify `.new` or `.old` dropped / stamp overwrite / stamp re-check →
  named tests red. Gate: planted `dxil.dll` → `check-shaders.ps1` exit 1. CLI: planted `version.dll` in slang dir → verify-tools exit 1; flipped byte in dxc archive →
  fetch exit 1, no dir installed.
- Residual: tools run with the host's MSVC runtime from System32 (spirv-val, slangc); provenance attestation not
  signature-checked (sha256 pin is the trust anchor); pins in git are the root of trust; verify-tools → exec is
  a check-then-use window (a local writer of `.local/` could swap a file between S2's verify and its run; same
  trust as the repo checkout itself); fetch's own check → act windows: each `require_plain` → mkdir / rmtree /
  rename is microseconds, and the extract runs between staging's check and the stamp / swap re-checks (a local
  writer of `.local/` that swaps a parent to a junction inside one of those windows can still redirect that one
  step; needs write access to `.local/`, same trust as above).

### H.2c verify (S1 third walk + supply chain / gate)
S1 walk: each row's test exists (`doc_tests()`: every backticked name above is a real test) and goes red under one
mutation in a temp copy (`python -I tools/shaders/s1_mutations.py` → `PASS S1 walk: 15 rows`). No gaps.

| S1 row | Test | Mutation → red |
|---|---|---|
| cache sole entry | `test_valid_cache_with_stray_file_is_wiped` | `== [archive.name]` → `archive.name in` |
| redirect https | `test_redirect_hop_to_http_refused_before_follow` | hop check → `if False` |
| stream cap | `test_download_stream_longer_than_pin_rejected` | `written > size` → `False` |
| archive sha | `test_tampered_archive_rejected` | digest compare off |
| entry names | `test_each_unsafe_name_rejected` | drop `':' in path` |
| symlink entry | `test_symlink_entry_rejected` | `is_symlink` → `False` |
| case duplicates | `test_case_duplicate_rejected` | drop `.casefold()` |
| allowlist | `test_happy_path_allowlist_only` | notice filter → `True` |
| per-file sha | `test_tampered_binary_rejected` | bin digest compare off |
| streamed cap | `test_stream_longer_than_declared_size_capped` | `copy_bounded` cap off |
| corrupt data | `test_corrupt_archive_data_is_fetch_error` | drop `zlib.error` |
| swap rollback | `test_swap_fails_on_staging_rename_restores_dest` | `old.rename(dest)` → `pass` |
| verify extra file | `test_planted_extra_file_is_red` | `extra = []` |
| parent links | `test_junction_at_any_parent_never_followed_by_fetch` | leaf-only link check |
| pins https | `test_bad_pins_rejected` | drop url https check |

H.2c mitigations (each test red on the old code; proof in the commit body):

| Mitigation | Test |
|---|---|
| fetch: one wall-clock deadline from before `open` (connect / TLS / headers bounded) | `test_download_deadline_covers_a_stalled_open`, `test_download_open_error_propagates` |
| `compile.write` writes only a `BuildFiles` from `build`, refuses a manifest edited since | `test_write_refuses_manifest_edited_since_build` |
| demo loads blobs via `gpu_blob.h` (sha256); tampered blob refused | gate D3D12 GPU step: `triangle_window blobs` 4/4, tampered copy → exit 1, `0 of 4 verified` |
| gate: no hard link (link count > 1) under build/; no future-dated artifact; nostd outputs cleared before build | `tests/gate/contain_test.ps1` (28 checks, floor `gate_contain_checks`) |
| Linux present_run: one run, SKIP vs result from that run, no retry | `tests/gate/present_run_test.sh` (36 checks, floor `present_run_checks`) |
| Vulkan SDK pin: flipped digest / byte red at any `VULKAN_SDK` root; every header the cl check includes pinned (`vk_video/*.h` added) | `tests/bindings/test_vulkan.py` `Pins` |
| SDK include closure: every header cl (`/showIncludes`) / gcc (`-MD`) opened under the SDK root is a sha256 pin; planted `Include/stdint.h` red | `tests/bindings/test_include_closure.py`; gate `layout_vulkan` steps |
| vulkan.py KHR → 1.4 promotion: conflicting enum, dangling / chained command alias red | `test_vulkan.py` `EnumPromotion`, `CommandPromotion` |
| D3D12 default 4-component mapping generated + cl-checked (no hand constant) | `test_d3d12.py`, `layout_d3d12.c` |
| panic re-entry traps silently; one message per panic; mem_free never calls a null free_fn | `nostd_panic r` (both gates), nostd selftest |
