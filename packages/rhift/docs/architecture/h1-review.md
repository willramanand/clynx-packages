# H.1 review findings (master @ ef70cb6)

Four read-only slices: A core + PAL + header, B D3D12, C Vulkan, D shader tool + generators + gates.
Status per finding: open / fixed (commit) / doc (contract text instead of code) / defer (reason).

## Slice A — core, PAL, header

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| A1 | HIGH | src/rhift/pipeline.c3:320-339; abi.c3:653,674 | `*(uint*)` on host blob / desc ptr; unchecked chunk `off % 4` → misaligned read → safe-mode trap → abort (repro: abi_test g_dxbc[8]=37). gen_c.py emits `uint8_t[]` (no alignment) | `load_u32_le` byte loads everywhere host bytes read; tests: odd chunk offset, 1-aligned blob copy, misaligned desc | fixed (d803c39) |
| A2 | HIGH | queue.c3:76-158; device.c3:65-78 | unlocked device_wait_idle / queue_submit(empty) / serial_completed / queue_wait / device_caps race device_destroy → null deref (NONE) / freed native queue | per-device busy count taken under lock, destroy waits (bounded); recheck gen after unlock; test concurrent destroy | fixed (5e34154) |
| A3 | MED | swapchain.c3:194,231,249 | acquire without submit → stuck (present needs SUBMITTED, resize needs IDLE) | resize allowed from ACQUIRED (drops acquire) + header rule | fixed (3a6f161) |
| A4 | MED | bind.c3:268-279 | TEXTURE entry: view format texel class not checked vs binding texel → int format sampled as float | INVALID_ARG on mismatch + test | fixed (ed18afd) |
| A5 | LOW | command.c3:162,238 | OS thread-id reuse defeats WRONG_THREAD | PAL TLS token per thread | defer (OS TLS externs = tools/bindings, lane D; see H.1 fix A) |
| A6 | LOW | swapchain.c3:205 | INTERNAL after backend acquire leaves state IDLE (Vulkan held image/semaphore) | keep ACQUIRED on that path | fixed (3a6f161; untested) |
| A7 | LOW | command.c3:920-929; rhift.h:420-430 | submit failure → lists DEAD, undocumented; DEAD entries fill pool | header text + recycle DEAD in list_begin | fixed (40d25a2) |
| A8 | LOW | rhift.h:574-576; bind.c3 | uniform range 0 = to end → INVALID_ARG when > 65536 | header: 0 = min(to end, 65536) clamp | fixed (9ce52b1) |

## Slice D — shader tool, generators, gates, harness

| # | Sev | Where | Defect | Fix | Status |
|---|-----|-------|--------|-----|--------|
| D1 | HIGH | tools/check.ps1 | merge gate never runs check-shaders.ps1 (unit tests + `--check` GPU shaders); GPU tests fopen blobs w/o sha256 check → stale/hand-edited blobs pass | gate step calling check-shaders (tools required); GPU harness verifies blob sha256 vs gpu_shaders.h | open |
| D2 | MED | check-shaders.ps1:17-22; test_compile.py:255; test_hostcode.py | unfetched tools → SKIP + exit 0; real-compile tests self-skip; no run/skip floor | red by default (`-AllowUnfetched` opt-in); parse unittest summary, floor run ≥ 144, skip ≤ 1 | open |
| D3 | MED | check.ps1:472 | C3 unit-test floor 1 (13 real) | floor 13 | open |
| D4 | LOW | fixups.py:99-107 | check_draw_ids = builtin presence, not data flow; mixed raw + base read passes | trace OpLoad of VertexIndex/InstanceIndex → must feed OpISub with base; red test | open |
| D5 | LOW | check-linux.sh:96,121,169 | Linux floors stale (layout 160/10/40 vs 975/46/244, nostd 53 vs 55, unit 8 vs 13) | shared floors file both gates | open |
| D6 | LOW | compile.py:205 | manifest read twice (parse vs lock hash) | read once, parse + hash same bytes | open |
| D7 | LOW | compile.py:113 | depfile relative paths resolved vs Python cwd, slangc runs in temp cwd | reject non-absolute or resolve vs slangc cwd | open |
| D8 | LOW | gen_c.py:31 | `_str` escapes only `\` `"`; newline/non-ASCII names → broken C / traceback | validate reflection names vs IDENT → ShaderError | open |
| D9 | LOW | manifest.py:183 | lock path may equal manifest file → overwritten | reject | open |
| D10 | LOW | fetch.py:40,177 | per-socket timeout only, no total deadline | wall-clock cap | open |
| D11 | LOW | bindings/abi.py:70 | unparsed struct forms silently unpinned | assert count `struct Rhift\w+ {` == parsed | open |
| DK1 | — | shader tools | TOCTOU verify→exec in .local (needs local write) | optional: copy hashed bins to run temp, exec there | defer (H.3) |
| DK2 | — | tools/c3c.ps1 | `$env:C3C` override skips sha256 (documented, gate prints) | accepted | doc |

## H.1 fix A — implementation notes (branch h/h1-fix-a)

- A1: `core::bytes::load_u32_le` for every scalar read of host bytes (desc / sized-out `size`, DXBC container fields); host structs / arrays copied with `pal::mem_copy` before field access (layout push + sets, graphics streams /
  attrs, colors / viewport / scissor / vertex buffers, submit list + swapchain handle arrays). A blob not 4-aligned is
  heap-copied aligned before the backend sees it (backends / drivers read it as words). Header rule "Alignment".
- A2: device slot `thread` field = in-call count + `DEVICE_DYING` bit (mutex only). queue_wait / device_wait_idle /
  empty queue_submit enter at lookup, leave after the backend call; device_caps / queue_serial_completed hold the
  mutex (cheap reads). device_destroy with calls in flight: mark dying (device_slot + queue_slot -> STALE_HANDLE),
  flush held work, wait unlocked (1 ms naps on a local pal::Event) <= 10 s; timeout -> clear dying, ERROR line,
  TIMEOUT, device kept (call: retryable beats freeing under a live call). Count makes the generation recheck moot.
  Test: unit `device_destroy_races_unlocked_calls` (4 threads x 5 calls vs 300 destroy / create): old code segfault 3/3.
- A3: resize from ACQUIRED OK (SUBMITTED still INVALID_ARG: present first); destroy / teardown drop an acquired image
  too. New `backend_swapchain_drop`: Vulkan wait-only submit consumes the acquire semaphore + signals the next serial
  (ring serial guards reuse); D3D12 credits the frame-latency slot to the next waiting acquire; NONE no-op. Host-side
  WAITABLE wait: host skips one wait (header). Tests: abi_test (old refusals moved to SUBMITTED), gpu/present.c
  3 x acquire -> resize -> frames + acquire -> destroy, FIFO + D3D12 WAITABLE latency 1, clean under debug layer /
  validation.
- A4: TEXTURE entry refuses an R32_UINT view (the only integer T0 format; binding texel is FLOAT / HALF by rule).
- A5: not fixed. Compiler `tlocal` works on Windows but on Linux pulls `__tls_get_addr` (NEEDED ld-linux, gate
  allowlist red); OS TLS (TlsAlloc / pthread_key_*) needs generated externs in tools/bindings (lane D). Spike patch
  kept out of tree; its test (thread-id reuse after join) showed the bug red on Linux 8/8. Next: lane D adds the
  externs, then `pal::thread_token()` (TLS slot holding a process-unique counter) replaces `pal::thread_id()` in
  command.c3.
- A6: core `index >= count` and Vulkan `i >= s.count` INTERNAL paths drop the image first (state IDLE consistent).
  Untested: needs a driver handing out an out-of-range index.
- A7: failed submit stores the queue's next serial on its DEAD entries; command_list_begin (last resort after idle /
  completed / fresh) rebuilds a DEAD entry whose serial completed (native list destroyed + re-created). Header: lists
  consumed even when the submit fails. Test: unit `dead_list_entry_recycles` (failure forged on the entry: NONE never
  fails a submit).
- A8: UNIFORM range 0 = min(size - offset, 65536); explicit ranges keep the cap. Storage unchanged (no silent
  truncation).
- Floors: abi_test 1584 -> 1603 (Windows + Linux); gpu pipeline 132 -> 135 (D3D12, Vulkan, lavapipe); gpu present
  D3D12 2052 -> 2546, Vulkan hw 1090 -> 1803, lavapipe 1400 -> 1792.
