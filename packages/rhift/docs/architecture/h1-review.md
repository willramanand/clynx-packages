# H.1 review findings (master @ ef70cb6)

Four read-only slices: A core + PAL + header, B D3D12, C Vulkan, D shader tool + generators + gates.
Status per finding: open / fixed (commit) / doc (contract text instead of code) / defer (reason).

## Slice A — core, PAL, header

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| A1 | HIGH | src/rhift/pipeline.c3:320-339; abi.c3:653,674 | `*(uint*)` on host blob / desc ptr; unchecked chunk `off % 4` → misaligned read → safe-mode trap → abort (repro: abi_test g_dxbc[8]=37). gen_c.py emits `uint8_t[]` (no alignment) | `load_u32_le` byte loads everywhere host bytes read; tests: odd chunk offset, 1-aligned blob copy, misaligned desc | open |
| A2 | HIGH | queue.c3:76-158; device.c3:65-78 | unlocked device_wait_idle / queue_submit(empty) / serial_completed / queue_wait / device_caps race device_destroy → null deref (NONE) / freed native queue | per-device busy count taken under lock, destroy waits (bounded); recheck gen after unlock; test concurrent destroy | open |
| A3 | MED | swapchain.c3:194,231,249 | acquire without submit → stuck (present needs SUBMITTED, resize needs IDLE) | resize allowed from ACQUIRED (drops acquire) + header rule | open |
| A4 | MED | bind.c3:268-279 | TEXTURE entry: view format texel class not checked vs binding texel → int format sampled as float | INVALID_ARG on mismatch + test | open |
| A5 | LOW | command.c3:162,238 | OS thread-id reuse defeats WRONG_THREAD | PAL TLS token per thread | open |
| A6 | LOW | swapchain.c3:205 | INTERNAL after backend acquire leaves state IDLE (Vulkan held image/semaphore) | keep ACQUIRED on that path | open |
| A7 | LOW | command.c3:920-929; rhift.h:420-430 | submit failure → lists DEAD, undocumented; DEAD entries fill pool | header text + recycle DEAD in list_begin | open |
| A8 | LOW | rhift.h:574-576; bind.c3 | uniform range 0 = to end → INVALID_ARG when > 65536 | header: 0 = min(to end, 65536) clamp | open |

## Slice D — shader tool, generators, gates, harness

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| D1 | HIGH | tools/check.ps1 | merge gate never runs check-shaders.ps1 (unit tests + `--check` GPU shaders); GPU tests fopen blobs w/o sha256 check → stale/hand-edited blobs pass | gate step calling check-shaders (tools required); GPU harness verifies blob sha256 vs gpu_shaders.h | fixed (746b4bd, 3a16d64) |
| D2 | MED | check-shaders.ps1:17-22; test_compile.py:255; test_hostcode.py | unfetched tools → SKIP + exit 0; real-compile tests self-skip; no run/skip floor | red by default (`-AllowUnfetched` opt-in); parse unittest summary, floor run ≥ 144, skip ≤ 1 | fixed (03fd0e8) |
| D3 | MED | check.ps1:472 | C3 unit-test floor 1 (13 real) | floor 13 | fixed (b352b42) |
| D4 | LOW | fixups.py:99-107 | check_draw_ids = builtin presence, not data flow; mixed raw + base read passes | trace OpLoad of VertexIndex/InstanceIndex → must feed OpISub with base; red test | fixed (221f61b) |
| D5 | LOW | check-linux.sh:96,121,169 | Linux floors stale (layout 160/10/40 vs 975/46/244, nostd 53 vs 55, unit 8 vs 13) | shared floors file both gates | fixed (b352b42) |
| D6 | LOW | compile.py:205 | manifest read twice (parse vs lock hash) | read once, parse + hash same bytes | fixed (c099eb7) |
| D7 | LOW | compile.py:113 | depfile relative paths resolved vs Python cwd, slangc runs in temp cwd | reject non-absolute or resolve vs slangc cwd | fixed (ab33f6a) |
| D8 | LOW | gen_c.py:31 | `_str` escapes only `\` `"`; newline/non-ASCII names → broken C / traceback | validate reflection names vs IDENT → ShaderError | fixed (f5af11f) |
| D9 | LOW | manifest.py:183 | lock path may equal manifest file → overwritten | reject | fixed (c099eb7) |
| D10 | LOW | fetch.py:40,177 | per-socket timeout only, no total deadline | wall-clock cap | fixed (a3d7402) |
| D11 | LOW | bindings/abi.py:70 | unparsed struct forms silently unpinned | assert count `struct Rhift\w+ {` == parsed | fixed (690d01e) |
| DK1 | — | shader tools | TOCTOU verify→exec in .local (needs local write) | optional: copy hashed bins to run temp, exec there | defer (H.3) |
| DK2 | — | tools/c3c.ps1 | `$env:C3C` override skips sha256 (documented, gate prints) | accepted | doc |

### H.1 fix D notes (branch `h/h1-fix-d`)
- D1: `tests/c/gpu/gpu_blob.h` = shared `load_blob` + SHA-256; every GPU test verifies each blob vs `gpu_shaders.h`
  sha256 (mismatch = load fail). `tests/c/blob_check.c` (104 checks: FIPS vectors, every row both containers, tamper
  cases) on cl + gcc. check.ps1 step runs `check-shaders.ps1` (tools required).
- D2: unfetched / partial tools red; `-AllowUnfetched` = loud SKIP, run floor `shader_tests_run_unfetched` (124), no
  skip ceiling — never the gate. Floor 153 run (measured, brief said ~144), ≤ 1 skip (opt-in net fetch).
- D3 + D5: `tools/floors.json` shared by check.ps1 (`Floor`) + check-linux.sh (`floor` / `at_least`: capture number,
  compare; no regex-encoded floors). Missing key / platform, ≤ 0, non-int = red. Split only nostd (55 / 53) +
  Linux-only posix_event_test; layout_vulkan raised to measured 4013/122/318/260 (cl = gcc). D3D12 / DComp floors
  stay inline (Windows only). GPU per-test floors stay inline in each gate's test table (adapter-specific: WARP /
  hw / lavapipe; Linux list current vs measured, not stale) — candidate for floors.json in a later pass.
- D4: data flow per function: each VertexIndex / InstanceIndex load only as operand 1 of `OpISub` with a load of the
  matching base builtin; id var only as an `OpLoad` pointer.
- Calls taken: D7 rejects relative depfile inputs (no resolve guess); D9 compares case-folded abspath; D10 deadline
  1800 s wall clock + `read1` blocks; D11 counts `struct` + `union` bodies vs parsed (mismatch red); D8 rejects
  non-IDENT semantics + non-printable-ASCII literals.
- DK1 deferred (H.3); DK2 doc only. Red-proofs per commit body.
