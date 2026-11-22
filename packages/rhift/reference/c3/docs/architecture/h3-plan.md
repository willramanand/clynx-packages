# H.3 fuzz harness + security review (design doc)

Status: PLAN (planner 2026-11-16, master 522b193). Open calls OC1-OC12 taken as defaults (ABI calls delegated, user
2026-11-16); OC5 changed by lead (pinned toolchain preferred). Sources: ROADMAP H.3 + "Deferred to H.3"; STATE Next;
m0-foundation.md 0.5 (:103-105, :118, :130); rhift-requirements.md §Security (:235-255); m1-d3d12-t0.md security point
(:345-350); never-abort.md (:62-103); h1-review.md DK1 (:34); rq13-shader-tool.md residual (:229-235); h2-plan.md
(:209-210); ROADMAP history 3bb016c (H.2c residual "header swap between compile and closure hash").

## Problem
- 0.5 fuzz never built (ROADMAP → H.3). Spec: every `rhift_` entry, random descs / handles / sizes, NONE + WARP, 1e6
  clean at merge, corpus in repo, seeded crash reproduces (reqs:251-252, m0:130). ABI shape final after 2.4a-h + H0 +
  H.1/H.2 → fuzz once now (h0 D1).
- DK1: shader tools verified (compile.py:226 `verify_tools`) then executed in place from `.local` (compile.py:59-67) →
  a local writer can swap the binary in the window.
- Header swap: cl / gcc read the SDK headers, include_closure.py hashes them after the fact (check.ps1:218-223,
  check-linux.sh:207-215) → a header swapped in and back passes. Linux uses distro vulkan.h, closure skipped (:186-191, :211).
- Driver / runtime values: guards exist (never-abort.md:66-80), no red test (:99). COM S_OK + null out trusted (:94).
  Info-queue drain loops on the runtime count unbounded (d3d12/device.c3:257-258); test matches English text
  (gpu_common.h:185-186).
- Found by planner: system DLLs load with LOAD_LIBRARY_SEARCH_DEFAULT_DIRS (pal/win32/os.c3:130,158) → host exe dir
  searched first for d3d12.dll / dxgi.dll / dcomp.dll / vulkan-1.dll (d3d12/instance.c3:63,71; d3d12/swapchain.c3:185;
  vulkan/instance.c3:87). d3d12.dll residency check (d3d12/instance.c3:55) and load (:71) not atomic.
- Pipeline cache: no code (only generated `cachedPSO` d3d12.c3:3771, VkPipelineCache types) → nothing to bound.

## Approach: fuzz harness (lane A)
- **Shape (OC1):** C11 host over rhift.h, `tests/fuzz/fuzz_abi.c`, linked static + DLL, cl (Windows) / gcc (Linux).
  Tests the real boundary (calling convention, layout, DLL export). One harness = PRNG driver, corpus replay,
  libFuzzer entry. Internal state seen without new ABI entry: host-allocator accounting, capacity probe, status matrix.
- **Input:** byte program, format `RHFZ` v1 (magic, version, model hash, ops). Op = entry id (mod table count) + arg
  selectors. PRNG mode: splitmix64(master seed, program index) → bytes → same decoder. Iteration = one program ≤ 64 ops
  on a fresh device; instance recycled every 256 programs; instance create/destroy with bad descs = weighted op (OC2).
- **Model generated:** `tools/bindings/fuzz_model.py` reuses abi.py `Header` (abi.py:39-96) → `tests/fuzz/gen/fuzz_model.h`.
  - Entries: RhiftApiV1 members + param kinds. Struct fields: offset / size / type.
  - Domains from member comments: `/* RHIFT_SUBMIT_FLAG_* */` → mask; `<= RHIFT_MAX_*` → bound; `a .. b` → range.
  - Pointer↔count pairs by naming (`lists`↔`list_count`, `bytes`↔`byte_size`). Strings: `entry`, `semantic`.
  - Gaps only in `tools/bindings/fuzz_annotations.json`; generator red on unannotated pointer / flags / enum field or
    stale annotation. `--check` in the generators step (check.ps1:157).
  - Static assert: model entry count == sizeof(RhiftApiV1) / sizeof(void*) → new slot without fuzz op fails to compile.
- **Mutators:**

| Target | Values |
|---|---|
| size | 0, 3, < v1 minimum, exact, larger + zero tail, larger + nonzero tail, > RHIFT_MAX_DESC_SIZE |
| flags | unknown bits; bit-31 test flags with and without TEST_HOOKS |
| enums | 0, max, max+1, ~0 |
| counts | 0, bound, bound+1, 2^32-1 |
| offsets / sizes | 2^64-1, 2^40±1, unaligned, sum overflow |
| handles | live, destroyed, never issued, 0, wrong tag, other device, other instance, random u64 |
| strings | empty, no NUL within cap, cap-1, non-identifier |
| blobs | DXBC / SPIR-V containers from tests/c/gpu blobs with header lies, chunk-table lies, truncation (pipeline.c3:318-343) |

- **Host contract kept** (rhift.h:16; never-abort "unreadable pointers"): pointers only NULL / valid / misaligned-valid;
  arrays exactly `count` elements; desc buffer exactly `size` bytes.
- **Hang / blow-up clamps:** queue_wait timeout ≤ 1 ms while a TEST_HOLD serial is pending; plain submit before any
  destroy while a hold is pending (else 10 s drain, instance.c3:77); harness allocator refuses > 16 MiB per call (NONE
  memsets `byte_size`, none.c3:172-176) and caps live bytes; max_objects random 64..4096; 2 s watchdog per program →
  FAIL with seed.
- **WRONG_THREAD deterministic:** "other thread" ops run on one helper thread, joined per op.

| Oracle | Mechanism |
|---|---|
| no crash / trap, safe + `--safe=no -O3` | VEH / sigaction prints `FUZZ CRASH seed= prog= op=`; runner child process |
| no read / write past host bytes | guard-page arena: every input (desc, array, blob, string, push / write bytes) and out-param ends at PAGE_NOACCESS / PROT_NONE; sized out structs end at host `size` |
| no use of freed host memory | allocator mode: object at page end, page decommitted on free, not reused within a program |
| status ∈ allowed set | universal set (rhift.h:74-94) + per-entry extras (`tests/fuzz/status_sets.h`, one row per model entry, missing row red); NONE never LOST / INTERNAL / OUT_OF_DATE / NOT_READY; OUT_OF_MEMORY only when harness allocator or table refused (counter) |
| outs zeroed | outs pre-filled 0xA5; non-OK → handle / serial / pointer outs 0 (rhift.h:6-7) |
| no leaks | allocs == frees after instance_destroy; live allocs back to pre-program level after teardown; capacity probe every 256 programs: max_objects - live creates OK |
| logs bounded, no host content | len < RHIFT_MAX_LOG_BYTES + NUL at len (rhift.h:171-181); ≤ 4 lines per call; planted marker in entry / semantic never logged (OC12); NONE: no ERROR line |
| no UB divergence | same seed on safe vs `--safe=no -O3` lib → equal status-trace hash per 1e4 block |
| entry coverage | status matrix: every entry ≥ 1 OK + ≥ 1 refusal; floor = entry count |

- **Sanitizers:** harness ASan sees only the harness (C3 lib uninstrumented) → guard pages = toolchain-free primary
  oracle. Harness self-check: gcc 13 `-fsanitize=address,undefined` (WSL) and cl `/fsanitize=address`. H.3f probes:
  c3c `--sanitize=address|thread` under `--use-stdlib=no`; c3c-linux `--emit-llvm` (LLVM 23.1.2) → clang-23 with
  `-fsanitize=fuzzer-no-link,address` on the IR → libFuzzer + sancov PC table → function / edge coverage. Windows
  clang-cl 22.1.3 can't read LLVM 23 IR → coverage lane Linux only. Fallback if IR route fails: status matrix as
  coverage proxy, reason recorded.
- **Repro:** `tools/fuzz.py` (python -I): spawns harness, parses crash line; `--replay seed:prog` → `.bin` + readable
  `.txt` trace; minimizer = ddmin over ops in child processes, same oracle signature →
  `tests/fuzz/regress/<sig>.{bin,txt}`. Gate replays all corpus + regress files every run.
- **Corpus (OC4):** `tests/fuzz/corpus/abi/*.bin` from `tools/fuzz_seeds.py`: valid-program templates per entry family
  (device → buffer / texture / view → layout → pipeline → pool → list → record → submit → swapchain). Cap 2 MiB, ≤ 512
  files. Model hash in header → on ABI shape change `fuzz.py --reencode` from `.txt`; stale version red.
- **Concurrency mode:** 4 threads share handle pools: random create / destroy / record / submit / wait /
  device_destroy. Oracles: no crash, statuses incl. race outcomes (rhift.h:22-31), allocs == frees, watchdog. Linux
  TSan probe: c3c `--sanitize=thread` + gcc harness.
- **GPU short runs:** D3D12 WARP (DEBUG + GBV when layer installed) and Vulkan lavapipe (Linux suite). Ops: create /
  destroy / query / write + template-valid recording; no random barriers (hazards = host contract, 2.3 tracker). Sizes
  ≤ 64 MiB per object, ≤ 512 MiB live. Blob bodies never mutated past the container (content trusted, reqs:241).
  Oracles: above + never LOST + live-object check 0 leaked + validation ERROR / CORRUPTION red unless ID in
  `tests/fuzz/gpu_allow.txt` (each row reasoned). No hardware fuzz (OC6).
- **Budget (OC3):** H.3b measures programs / s per mode. Default gate: largest 10^k ≤ 60 s per mode (safe + unsafe,
  Windows static); DLL 1e4; Linux ≤ 60 s; corpus + regress replay; MT 1e4; WARP / lavapipe 2e3 each. Target ≤ +3 min.
  `-Fuzz` (check.ps1) / `--fuzz` (check-linux.sh): 1e6 per mode both OSes, MT 1e5, GPU 2e4, coverage lane. H.3 close +
  any later step touching src/rhift, src/backend/none or rhift.h run `-Fuzz` before merge. Seeds: fixed list + one
  time-derived seed printed per run.

## Approach: security review (trust boundaries)
| Boundary | Bound today | H.3 action | Test / step |
|---|---|---|---|
| ABI input, all entries | core validation (H.1 / H.2) | fuzz; reviewer high reads every entry path in src/rhift/*.c3 vs rhift.h rules | oracles + regress (a-g) |
| shader blob at ABI | pipeline.c3:318-343 container, :348 string_copy, :394-404 semantic | blob mutators + guard pages; body-trust doc line | fuzz family `blob` (b, d) |
| pipeline cache | no code | route 1.13 (below) | 1.13 fixtures |
| shader fetch / compile (RQ-13) | S1 table rq13:207-227 | DK1; Python parser fuzz: manifest, pins, zip names / structure (sha bypassed in-test), reflection JSON | h, n |
| DK1 verify → exec | compile.py:226 then :59-67 | exec from per-run snapshot: verified bytes copied into fresh private temp dir (DLLs beside), hashed as written, run there (OC10) | swap-after-verify hook red on old (h) |
| header swap compile → closure | hash after compile | compile against snapshot of only the pinned SDK headers (verified on copy), closure over snapshot; Linux distro branch dropped (OC11) | mid-compile swap hook red on old (h) |
| driver / runtime values (Vulkan, D3D12, DXGI, DComp, OS) | never-abort.md:62-80 | full inventory (every driver count / size / index / string / pointer) → guard + C3 unit test on fake dispatch (`ni.vki` / vkd structs, fake COM vtables) + Vulkan lying layer | each guard removed → red (j, k, l) |
| COM S_OK + null out | trusted | guard → INTERNAL + ERROR (OC9) | fake COM test (k) |
| D3D12 info queue | header / text bounds device.c3:266-277 | cap messages per drain (4096 + WARNING); log line carries `[id N]`; tests match IDs (OBJECT_DELETED_WHILE_STILL_IN_USE = 921, gen d3d12.c3:2611) | fake InfoQueue unit test (k) |
| system DLL search | DEFAULT_DIRS | `lib_open_system`: LOAD_LIBRARY_SEARCH_SYSTEM32 for d3d12 / dxgi / dcomp / vulkan-1 (OC8); Agility SDK unaffected (D3D12Core via host D3D12SDKPath) | dummy dxgi.dll beside test exe never loaded; red on old (k) |
| d3d12.dll residency race | check :55, load :71 | counted GetModuleHandleExW ref (no UNCHANGED_REFCOUNT) = atomic check + ref | unit seam frees between steps (k) |
| logs | 512 B / line | fuzz log oracle | b |
| fuzz toolchain | clang-23 apt, unpinned | `-Fuzz` only; pinned toolchain preferred (OC5) | f |

- **Pipeline cache → 1.13** (ROADMAP 1.13 sub-bullet): parser = pure function over bytes, registered as a `tests/fuzz`
  byte target + corpus; fixtures truncated, oversize (> 8 MiB), bad magic, each 104 B header field flipped
  (m1:340-342), payload SHA mismatch; own SHA-256 with NIST vectors; own security review at merge (m1:350). H.3
  harness built so 1.13 plugs in.

## Deferred to H.3 → disposition
| Item | → | How |
|---|---|---|
| DK1 TOCTOU verify→exec | h | snapshot exec |
| header-swap TOCTOU | h | snapshot headers |
| driver-value guards | j, k, l | inventory + fake dispatch + lying layer |
| standalone check-linux.sh no hard-link check | i | port contain.ps1:12-14 rule (link count > 1 under build/linux) |
| include closure skipped with distro headers | h | distro branch removed, closure always runs |
| UNC spelling not run | i | include_closure tests with `\\?\C:\…` and `\\localhost\C$\…` roots |
| GBV rows all-SKIP pass | i | check.ps1:718: all rows SKIP → red unless `-AllowNoDebugLayer` (h1 D2 pattern) |
| DEBUG while other instance's device alive + layer on | m | A DEBUG device alive, B DEBUG device create → A submit + wait OK; always-re-enable mutant red |
| host FreeLibrary between residency check and load | k | counted ref |
| registry.c3:36-37 comment overstates | m | reword to what code proves |
| device.c `test_debug_after_last_instance` no skip without adapter | m | SKIP when no adapter |
| quiet-drain LOST log untested | e | NONE fail point returns LOST (none.c3:65-70) → exactly one ERROR (queue.c3:250-255) |
| no-event sleep branch untested | e | core-side unit seam forces nap init fail (queue.c3:240-241 → :278-280) |
| info-queue match by message ID | k | table above |
| golden.c instancing literals → static asserts | i | golden.c:43-44, :198 |
| limits.c `refs_case` unused params | i | limits.c:467 |
| manual sign-off states | ROADMAP Sign-off | no desktop / locked / RDP, GTX 1060 / RX 580, adapter without enhanced barriers |
| never-abort Open: device / golden suites not swept, sparse growth | M2 2.6 | allocator-sweep scope (never-abort.md:100-103) |

## Substeps
- **Lane A** (core + fuzz): owns rhift.h, src/rhift, src/backend/none, tests/fuzz, abi_test.c.
- **Lane B** (backends, PAL, tools, GPU tests): never touches rhift.h; header text it needs is queued to A's next step.
- **Shared hot files:** check.ps1 / check-linux.sh: A wires its gate once (b) as `tools/lib/fuzz.ps1` +
  `tools/lib/fuzz.sh`, one call line each; later A edits only those. floors.json: `fuzz_*` keys = A, others = B;
  second merger rebases.
- **Waves:** W1: A a→b→c ∥ B h, i, j. W2: A d→e→f→g ∥ B k, l, m, n. Then close.
- **Every step:** new guard red on old (real old code, or planted mutant in a temp worktree when harness is new);
  proof in commit body; gate green; floors only rise.

| Step | Lane | Work | Check (red on old) |
|---|---|---|---|
| a | A | fuzz_model.py + annotations + `--check` + tests/bindings test | header copy with unannotated flags field → red; extra RhiftApiV1 slot → static assert red |
| b | A | decoder, PRNG, guard arenas, handle pools, mutators, oracles, status_sets.h, crash handler, throughput numbers, gate wiring (fuzz.ps1 / .sh, Linux), floors | mutants: drop buffer_write bound / out-zero in one entry / desc read 1 B past size / entry string logged → each red within gate budget |
| c | A | fuzz.py runner, replay, minimizer, seeds + corpus, regress replay, safe-vs-unsafe trace diff, `-Fuzz` switch, budget from b | planted crasher minimized ≤ 8 ops, red on mutant lib, green on master; stale corpus version red |
| d | A | campaign 1e6 × {safe, unsafe -O3} × {Win, Linux} + DLL 1e5; fix each finding (src/rhift, rhift.h text) + regress file; apply B's queued header lines | each fix: its regress input red on old lib |
| e | A | concurrency mode + TSan probe + 2 drain tests | mutant without A2 busy count (device_wait_idle vs device_destroy) → red in MT budget; drain mutants red |
| f | A | sanitizer / coverage probes → Linux libFuzzer target over c3c IR, coverage report, floor `fuzz_cov_functions`; uncovered list → seeds; fallback recorded | planted core scratch over-read → ASan red; floor red with a seed family removed |
| g | A | GPU short runs WARP + lavapipe, gpu_allow.txt | mutant drops a core check only the runtime catches → WARP debug ERROR red |
| h | B | snapshot helpers → DK1 + SDK headers, both OSes | swap-after-verify + mid-compile header swap red on old; closure runs on Linux (floor 18 holds) |
| i | B | hard-link check standalone Linux, UNC tests, GBV all-SKIP rule, golden static asserts, refs_case | each plant red: hard link, UNC root, all rows SKIP, wrong literal |
| j | B | Vulkan driver-value inventory (never-abort.md new table) + fake-dispatch tests (vk_backend_test.c3) + missing guards | each guard removed → unit red |
| k | B | D3D12 / DXGI / DComp / PAL inventory + fake COM tests + null-out guard + info-queue cap / ID + System32 load + counted residency ref | guards removed → red; planted dxgi.dll red on old |
| l | B | Vulkan lying layer `tests/c/vk_lie_layer/` (explicit layer via VK_LAYER_PATH + VK_INSTANCE_LAYERS per process; no install, no registry): over-counts, unterminated names, heap index past list, swapchain image / format counts; lavapipe (Linux gate) + `-Hardware` | guard removed → crash / wrong status red |
| m | B | H.2 close residual tests + registry comment | always-re-enable mutant red; no-adapter SKIP shown |
| n | B | Python parser fuzz for the shader tool (seeded, bounded) in check-shaders | planted defect (one name rule dropped) found within budget |

- **Close (phase end):** B runs `check.ps1 -Hardware -Fuzz`, `check-linux.sh --fuzz`, `check-shaders.ps1`. Security
  review: reviewer high, read-only, over the boundary table + diff since 522b193. Verifier if review fixes touch
  security code. Implementation notes; ROADMAP / never-abort / requirements edits.

## File map
| Path | Step |
|---|---|
| `tools/bindings/fuzz_model.py`, `tools/bindings/fuzz_annotations.json`, `tests/fuzz/gen/fuzz_model.h` (gen), `tests/bindings/test_fuzz_model.py`, check.ps1 generators step | a |
| `tests/fuzz/{fuzz_abi.c, decode.h, arena.h, oracle.h, status_sets.h}`, `tools/lib/fuzz.ps1`, `tools/lib/fuzz.sh`, one line each in check.ps1 / check-linux.sh, floors `fuzz_*` | b |
| `tools/fuzz.py`, `tools/fuzz_seeds.py`, `tests/fuzz/corpus/abi/*`, `tests/fuzz/regress/*` | c |
| `src/rhift/*.c3`, `include/rhift.h` (text), `src/rhift/abi_layout.c3` + `tests/c/layout_abi.c` (regen if pins move) | d |
| `tests/fuzz/fuzz_abi.c` (MT), `src/backend/none/none.c3` (fail status), `src/rhift/queue.c3` (seam), `tests/unit/rhift_test.c3` | e |
| `tests/fuzz/libfuzzer_main.c`, `tools/lib/fuzz_cov.sh` | f |
| `tests/fuzz/gpu_allow.txt` | g |
| `tools/shaders/rhift_shaders/{snapshot,compile}.py`, `tools/bindings/sdk_snapshot.py`, check.ps1 :216-233, check-linux.sh :184-216, `tests/shaders/test_compile.py`, `tests/bindings/test_include_closure.py` | h |
| `tools/check-linux.sh`, `tools/check.ps1` :692-730, `tests/bindings/test_include_closure.py`, `tests/c/gpu/{golden,limits}.c` | i |
| `src/backend/vulkan/*.c3`, `tests/unit/vk_backend_test.c3`, `docs/architecture/never-abort.md` | j |
| `src/backend/d3d12/{device,instance,registry,swapchain}.c3`, `src/pal/{pal.c3, win32/os.c3, posix/os.c3}`, `tests/unit/d3d12_backend_test.c3`, `tests/c/gpu/{gpu_common.h, device.c}` | k |
| `tests/c/vk_lie_layer/{lie_layer.c, lie_layer.json.in}`, check-linux.sh Vulkan steps, check.ps1 -Hardware Vulkan step | l |
| `tests/c/gpu/device.c`, `src/backend/d3d12/registry.c3` | m |
| `tests/shaders/test_parser_fuzz.py`, `tools/check-shaders.ps1` floor | n |

## Format / bump
- RHIFT_API_VERSION_1 unchanged. No layout change planned (abi.py `--check`, pins identical). Rule tightenings from d
  land in place (pre-freeze, rhift.h:46-47). Any pin move → regenerate + note in d.
- New format `RHFZ` v1 (corpus / regress), model hash in header; shape change → re-encode from `.txt`, stale = red.
- Shader lock / manifest schema unchanged. Pipeline cache format = 1.13.

## Verification
- Every step: `pwsh -NoProfile -File tools/check.ps1` green. Lane A steps also `-Fuzz`. h and n also check-shaders.
- New floors: `fuzz_programs_safe`, `fuzz_programs_unsafe`, `fuzz_programs_dll`, `fuzz_entries_ok` (= entry count),
  `fuzz_corpus_files`, `fuzz_regress_files`, `fuzz_mt_programs`, `fuzz_gpu_programs` {windows, linux},
  `fuzz_cov_functions` (`--fuzz` only), `vk_lie_cases` {linux}. Raised: `c3_unit_tests`, `bindings_tests`,
  `shader_tests_run`.
- Close: `check.ps1 -Hardware -Fuzz`, `check-linux.sh --fuzz`, check-shaders; 1e6 clean per mode per OS; a seeded
  crash input reproduces (m0:130).
- User sign-off: run `-Hardware -Fuzz` once; read `gpu_allow.txt` rows; confirm OC6 / OC8.

## Open calls (defaults taken; user may overrule)
- OC1 C host harness over rhift.h [default] vs C3 internal fuzzer.
- OC2 Iteration = one program ≤ 64 ops on a fresh device; instance recycled every 256 [default].
- OC3 Default gate = measured 10^k ≤ 60 s per mode; 1e6 under `-Fuzz`, required at H.3 close + before merging any later
  step touching src/rhift, NONE or rhift.h [default] vs 1e6 in every default gate.
- OC4 Corpus under `tests/fuzz/` (contain.ps1:34 allows src/ + tests/ only) [default] vs m0 file map `fuzz/`.
- OC5 Coverage lane Linux only, opt-in. Lead: pinned LLVM release tarball (hash in dependencies.json, major == c3c LLVM
  major) preferred, matching project pinning rule; fallback apt clang-23 with major-version check, reason recorded.
- OC6 GPU fuzz on WARP + lavapipe only, size caps [default]. Hardware fuzz off: TDR / desktop-stability risk on the
  user's machine → user call.
- OC7 Driver values via C3 fake dispatch + Vulkan lying layer [default]; no DXGI / D3D12 shim.
- OC8 System DLLs from System32 only [default] vs DEFAULT_DIRS (lets an app ship its own vulkan-1.dll). rhift.h line via A.
- OC9 COM S_OK + null out → INTERNAL + ERROR [default].
- OC10 DK1 = copy-and-exec snapshot [default] vs deny-write handles held in place (Windows only).
- OC11 Linux layout_vulkan against the pinned SDK snapshot only [default] vs distro vulkan.h.
- OC12 Host strings (entry / semantic) never echoed into logs (reqs:243 "no user content") [default].
- Money: none. User data: writes only under build/, tests/fuzz/, own temp snapshot dirs. Lying layer per process by
  env only. GPU fuzz software adapters only.

## Implementation notes
(per step, added at merge)

### H.3h (lane B: snapshots, DK1 + SDK header swap)
- DK1 → `tools/shaders/rhift_shaders/snapshot.py` `tools(chain)`: after `verify_tools`, each pinned binary read once,
  hashed vs pin, same bytes written (O_EXCL) to fresh private dir (one subdir per tool, DLLs beside exe), copy
  re-hashed; `_build` runs slangc / spirv-val / dxc dir from there; dir removed on exit + error. Lock unchanged →
  committed shaders byte-identical. File map said `rhift_shaders/snapshot.py` ✓.
- Header swap → `tools/bindings/sdk_snapshot.py` = gate entry both OSes: snapshot exactly the 18 pinned `Include/`
  headers (hash on read + on copy) → compiler argv `@SDK@` → snapshot root → closure over snapshot (always) → cleanup.
  check.ps1 `Get-ClArgs` split from `Build-Cl`; check-linux.sh distro branch gone (OC11), snapshot `--parent /tmp` (build/linux/ on drvfs = mode 777 → refused);
  Linux takes the pinned root only (a LunarG Linux `VULKAN_SDK` uses lowercase `include/`; review nit 4 option dropped).
- `include_closure.closure`: `vulkan/` / `vk_video/` header opened outside the root → red (a header missing from the
  snapshot cannot fall back to a distro copy unseen).
- Review fixes → `rhift_shaders/privdir.py`, shared by both snapshots + the shader work dir:
  - `make()`: mkdtemp, then access read back. Windows: DACL via GetNamedSecurityInfoW; any allow ACE granting a
    write / delete / DAC / owner right to a SID other than SYSTEM, Administrators, OWNER RIGHTS, CREATOR OWNER, owner,
    process user → refused + removed; NULL DACL / non allow-deny ACE → refused. (Owner-only mkdtemp only on Pythons
    with the CVE-2024-4030 fix; Get-Python takes any 3.x.) POSIX: dir, own uid, no group / other bits.
  - `run()`: child stdout + stderr → anonymous temp file, not pipes; timeout waits on child only (a grandchild holding
    a pipe kept `communicate()` open: link.exe → VCTIP). Output read back capped; compiler output > 16 MiB → red
    (truncated `/showIncludes` could hide an include). `compile.run_tool` uses it too.
  - Header pin names: `normalize_entry` rules (devices `NUL` / `com1`, trailing `.` / space, ctrl, `:`), no trailing
    `/`; digest must be 64 lowercase hex.
- Verifier fixes (rename + replace of a private dir; forgeable output file):
  - Windows: own DACL does not stop a rename: FILE_DELETE_CHILD on the parent does (%TEMP% grants M,DC to foreign
    SIDs). `make()` now opens the dir WITHOUT FILE_SHARE_DELETE (GENERIC_READ, BACKUP_SEMANTICS, OPEN_REPARSE_POINT)
    and holds that handle until `remove()` → rename / delete by anyone fail (access check first, then share check: sharing violation). Owner / DACL /
    attributes judged through that handle: owner must be our user (or Administrators: elevated default owner),
    reparse point / non-dir / non-empty → refused (a dir swapped in before the pin is owned by the swapper → refused).
  - POSIX: owner uid must be ours; parent must be sticky or owner-only writable, owned by us or root.
  - `verify_held()`: every held dir's identity (volume + file ID / st_dev + st_ino) re-checked by path before each
    child start + after each exit (= before every exec and read-back).
  - `run()`: output file in its own held private dir, Windows share mode 0 (no second handle at all), POSIX O_EXCL
    0600; that dir is the child's cwd (shader tools no longer get a %TEMP%-inherited cwd where a DLL could be planted).
    Timeout kills the whole tree (Windows job object, child created suspended then assigned; POSIX own session +
    killpg) so no grandchild keeps the run dir open → removed. Normal exit, grandchild still holding the output
    (link.exe → VCTIP): file renamed through our handle beside the run dir + delete-on-last-close → run dir goes now,
    file with the grandchild (POSIX-semantics delete does not help: inherited handles share our file object).
  - `remove()`: contents deleted while still pinned, then pin released, then plain `rmdir` (a swap after release
    costs an empty dir at most); refused dirs only `rmdir` (never a recursive delete of someone else's tree).
  - Pinning a dir also blocks renaming its parent (NTFS: open handle below → rename of an ancestor refused, probed:
    WinError 5), so the temp root cannot be swapped either.
  - `sdk_snapshot.checked_compile`: `privdir.verify(snap)` after the compile (closure reads the dir the compile read);
    a ToolchainError from `privdir.run` → SnapshotError (no traceback).
- Security (trust boundary = local writer of `.local/toolchain` / SDK dir / temp root):

| Input | Bound | Test |
|---|---|---|
| tool binary bytes (install dir) | read once ≤ 256 MiB, ≤ 64 per tool, sha256 vs pin on read + on copy | SnapshotExec (2 real swaps; `-dxc-path` under snapshot, outside root), ToolSnapshot changed / oversize |
| tool / binary names (stamp) | one safe component (`normalize_entry`, no `/` `\`, devices) | ToolSnapshot unsafe names |
| snapshot / work / run dir | `privdir.make`: Win handle without FILE_SHARE_DELETE held for the dir's life (no rename / replace); owner = us, DACL, not reparse, empty, read through it; POSIX uid + mode + sticky-or-private parent; identity re-verified around every child; loose → refused + removed; O_EXCL files; removed on exit + error | test_privdir PrivateDir (8: held rename refused under parent Everyone F / POSIX replace detected, foreign owner through make, planted non-empty left alone, parent not sticky), SnapshotExec + CheckedCompile rename + replace, ToolSnapshot + CheckedCompile loosened-dir refusal |
| SDK header bytes | 18 pins, ≤ 16 MiB each, ≤ 256 pins, sha256 on read + on copy | CheckedCompile mid-compile swap / changed / missing |
| header pin names + digests (dependencies.json) | `Include/` only, `normalize_entry` rules, ≤ 512 chars, no trailing `/`; digest `[0-9a-f]{64}` | CheckedCompile bad pin names / digests |
| compiler / tool output, depfile | file not pipe, in a held private dir, Win share mode 0 (no forged second writer); ≤ 16 MiB (over → red), stale depfile deleted first, 150 s compile timeout not stretchable by a grandchild, tree killed on timeout (cleanup runs) | BoundedRun (6: second handle refused, grandchild outliving a normal exit leaves nothing), CheckedCompile hung compiler + grandchild, CLI make depfile |
| includes outside root | `vulkan/`, `vk_video/` → red | Closure outside-root test |

- Red on old: SnapshotExec on 481799d → both cases ran swapped binary (`slangc rc=1`); CheckedCompile on the in-place
  flow (compile reads SDK dir, closure after) → mid-compile swap compiled swapped bytes, closure passed. Review fixes
  vs 7bbce0e: hung compiler + grandchild 25.1 s (> 12 s bound, pipes); loosened (Everyone: M) dir used by both
  snapshots; `NUL.h` / `com1` / `x.h.` / `x.h ` / uppercase / non-hex digests accepted. Verifier fixes vs 78ba813:
  SnapshotExec rename + replace → renamed, whoami.exe ran (`slangc rc=1`); held-dir rename under parent Everyone F
  succeeded; planted non-empty dir accepted; old TemporaryFile output admitted a second FILE_APPEND_DATA handle;
  CheckedCompile rename + replace → compile read the planted header (only the after-hash closure flagged it). Vs
  639e2a1: run dir left behind by an outliving grandchild; refused planted dir deleted recursively.
- Floors: shader_tests_run 156 → 178, shader_tests_run_unfetched 124 → 145, bindings_tests 30 → 40;
  layout_vulkan_sdk_headers 18 holds Linux (closure now always runs).
- Residuals: same-user writer (owns temp dir + repo) not a boundary; gate killed mid-step (deadline `Kill`) leaks
  the temp snapshot only if the gate kills python itself; after a normal child exit descendants live on (mspdbsrv may
  serve later compiles); one holding a file it opened itself in a snapshot / work dir (none known) or sitting in a
  shader tool's run-dir cwd can leave that dir behind (ignore_errors); POSIX output file is open to the same uid; child output on disk unbounded until the timeout (only read-back capped);
  a Windows Python without the CVE-2024-4030 fix now goes red by design (refusal; Get-Python takes any 3.x); DK1 has no Linux exec path (pinned tools are Windows .exe; code portable,
  no Linux gate); `vulkan.py` generator reads vk.xml via `read_pinned` (hash of bytes parsed, no window) untouched.

### H.3i (lane B: gate items)
- Hard links, standalone Linux → `tools/lib/linux_contain.sh` `build_links` (first symlink / regular file with link
  count > 1 under a dir, dir itself incl., never followed; find error = refusal). check-linux.sh: before `rm -rf
  build/linux` (RED 0/0) + last step after the run. drvfs reports NTFS link counts (probed). Test
  `tests/gate/linux_contain_test.sh` (10 checks, fixtures in a private `/tmp` dir) = own step; floor
  `linux_contain_checks` 10. Step minimum 12 → 15 (check-linux.sh + check.ps1; 15 without present, 16 with).
- UNC spellings: two real gaps, not only untested.
  - `include_closure.closure`: lexical compare → a header reported as `\\?\C:\…`, `\\?\UNC\localhost\C$\…`,
    `\\localhost\C$\…` (or the root given so) counted as outside → planted header passed. Fix: lexical miss → walk
    the path's ancestors, match the root's file identity (st_dev + st_ino, cached); lexical hit = no I/O (`\\server\share`
    roots never looked up); root without identity → device / UNC path red. Tests `Spellings` (4, Windows only; every
    root × path spelling pair; admin-share pairs loud SKIP when `\\localhost\X$` unreachable).
  - `contain.ps1`: GetFullPath leaves `..` under `\\?\` / `\\?\UNC\` → output `build\..\..\outside` passed the
    build/ prefix test (refused later only by the `/IMPLIB` '/' vs '\' mismatch); real project.json refused under a
    `\\?\` root. Fix `ConvertTo-PlainPath`: fold device forms to drive / `\\server\share`, then GetFullPath; else
    (`\\?\GLOBALROOT`, `\\.\pipe`) refused. contain_test +8 (36 here); floor `gate_contain_checks` 28 → 32 (= checks
    that run without the admin share).
- GBV all-SKIP: check.ps1 GPU validation step counts rows run; 0 → red unless `-AllowNoDebugLayer` (loud SKIP line).
  No env seam (plant = `$d3dLayer = $false` in a scratch edit).
- golden.c: header-text literals (4 instances / first_instance 3; first_vertex 5 / first_instance 7 / 3) =
  `_Static_assert`s on the defines; per-instance tables sized by initializer + row count == INST_COUNT (short table
  zero-filled silently); split-stream stride / offsets (8, 0, 8) named + asserted vs InstElem + generated inst_vs
  offset deltas; base_vertex triangle inside IDS_VB_COUNT (old: IDS_FIRST_VERTEX 10 compiled, wrote ids[12] of 12).
- limits.c `refs_case`: unused `layout` / `Res` params dropped (no plant: cleanup).
- Red on old: (1) master check-linux.sh + hard link build/linux/plant.lib → GREEN 14/14, plant silently removed;
  new → refused, RED 0/0. (2) Spellings on master include_closure: 37 subtest failures (12 planted pairs passed);
  contain_test on master contain.ps1: 6 failed. (3) GBV plant (`$d3dLayer = $false`): old step PASS, GATE GREEN
  25/25; new → FAIL "all 2 GPU validation rows SKIPped", GATE RED 24/25; + `-AllowNoDebugLayer` → loud SKIP,
  GREEN 25/25. (4) gcc -Werror: master
  golden.c with INST_COUNT 5 / color offset 12 / IDS_FIRST_VERTEX 10 compiles; new → static assertion failed.
- Floors: `gate_contain_checks` 28 → 32, new `linux_contain_checks` {linux: 10}. tests/bindings +4 (40 → 44 here;
  `bindings_tests` floor left to the merge: lane A measures it).
- Review fixes (reviewer FAIL on 519a74a):
  - `\\?\` fold escape: `\\?\` paths are literal (no Win32 normalisation) → folding via GetFullPath renamed the
    target: output `\\?\<root>.\build\x` = sibling dir `<root>.` outside the repo, accepted as `<root>\build\x`
    (master refused). Fix: `\\?\` / `\\?\UNC\` accepted only when GetFullPath leaves it unchanged (ordinal, ignore
    case), else "not canonical"; `\\.\` (Win32-normalised) still folds; relative values resolve against the plain
    root (escape-via-`..` keeps its message); ordinal StartsWith. contain_test +3 (trailing dot, trailing space
    `build\x `, `\\?\UNC\` vs admin-share root; last one admin share only): all 3 accepted on 519a74a. Floor
    `gate_contain_checks` 32 → 34 (39 checks here).
  - include_closure fail-open: walk stat'ed the normcased path → in a case-sensitive dir nothing found → `\\?\`
    plant "outside". Fix: walk `os.path.abspath(p)` case kept, normcase only the rel; failed ancestor stat on a
    `\\` / `//` path → "not comparable" (red). Tests +2 (real case-sensitive dir via `fsutil file
    setCaseSensitiveInfo`, loud SKIP if unavailable; mocked stat failure): both FAIL on 519a74a. tests/bindings
    44 → 46.
  - GBV partial SKIP: rows counted across backends → `-Hardware` run with every D3D12 row SKIPped + Vulkan run went
    green. Fix: ≥ 1 D3D12 row must run; under `-Hardware` the Vulkan row too; else red unless `-AllowNoDebugLayer`,
    which now shows in the step name and the final line `GATE GREEN (GBV skipped: -AllowNoDebugLayer)`. Plant
    (`$d3dLayer = $false`, `-Hardware`): 519a74a → GBV PASS, GATE GREEN 26/26; new → FAIL "no d3d12 GPU validation
    row ran"; + `-AllowNoDebugLayer` → PASS, `GATE GREEN (GBV skipped: -AllowNoDebugLayer): 26/26`.
  - Linux scan: FIFO / socket / device node (anything not plain dir / file) refused as "special file (<type>)".
    Tests +2 (mkfifo, AF_UNIX socket): both pass on 519a74a. Floor `linux_contain_checks` 10 → 12.
  - Verifier FAIL (8a2abf5): `\\.\` still folded strip-then-GetFullPath, but Win32 normalises `\\.\` with the root
    at `\\.\` (`..` eats the drive / share): `\\.\C:\..\<rest>\build\x` (= `\\.\<rest>\…`), `//./C:/../…` and
    `\\.\UNC\localhost\C$\..\…` (admin-share root) accepted; master refused. Fix: every device form (`\\?\`, `\\.\`,
    any slash spelling, `UNC\` or not) canonical-only (stripped path == its GetFullPath, ordinal ignore case); only
    exact `\\?\` stays literal (no slash conversion). contain_test +3, all accepted on 8a2abf5 (42 checks here).
    Floor `gate_contain_checks` 34 → 36.
  - Known limit: check-linux.sh pre-scan before `rm -rf build/linux` = check-then-use (a link planted between scan
    and rm survives the scan). Low impact: `rm -rf` never follows links, so it removes the link, not its target.

### H.3j (lane B: Vulkan driver values)
- Inventory → never-abort.md "Driver values (H.3j, Vulkan)": 58 guarded rows (E01–E28 + E30 bounds / strings /
  enums, G01–G29 null-on-success + lie checks) + 15 justified rows (E29 already bounded; comparison / bitmask-only
  values, null proc pointers, masks, ids listed one by one). Classes: count, index, string / NUL, size /
  alignment, null handle on VK_SUCCESS, enum.
- `made(r, have)` (vk.c3): VK_SUCCESS + null out-handle → NULL_HANDLE_ON_SUCCESS → one ERROR "(driver contract)" →
  INTERNAL. Every counted create goes through it (G03, G05, G07–G22, G26, G27 surface, G29 instance: was UNSUPPORTED via
  core_commands_ok, now INTERNAL like the rest; `open_native` split into `open_loaded` so tests enter past the loader). `memory_alloc` takes `min_size`: driver
  requirement 0 or below the resource bytes → ERROR + INTERNAL (G06). queue_completed and queue_wait's first counter read clamp to the last
  submitted serial (G25 / G28): only completed > submitted is stopped; an early in-range value is the driver contract
  (device_drain frees on queue_wait OK). Swapchain 2nd image count + null images checked in the backend (G23 / G24), not only in core. Image count 0
  from either call = one ERROR "returned 0 images (driver contract)" + INTERNAL; > MAX = capability UNSUPPORTED (INFO);
  acquire index past the count = one ERROR + INTERNAL.
- Tests: new `tests/unit/vk_driver_values_test.c3` (42 tests), not vk_backend_test.c3 as the substep row said
  (deviation: fake vki / vkd tables + test allocator with planted tail records are self-contained; no existing
  vk_backend_test.c3). Oracles avoid traps where possible: sentinel records planted past allocations / struct ends,
  allocation-size records, unterminated names with a planted suffix, status + ERROR + create / destroy counts
  (null_handle: exactly one ERROR).
  E15 + E30 reuse vk_floor_test (t0_floor_queue_family, t0_floor_each_piece).
- Red on removal (mutation script: each guard removed alone, unit suite in safe + `--safe=no -O3`; FAIL = named test
  red, CRASH = trap / fault exit):

| guard | safe | no-safe | test |
|---|---|---|---|
| E01, E04, E06, E13 | FAIL | CRASH | h3j_physical_device_list, h3j_vram_sum, h3j_layer_count, h3j_queue_family_count |
| E20 | FAIL | green: stack over-read of modes[16] unobserved | h3j_present_mode_count |
| E02, E03, E05, E07–E12, E14, E16–E19, E21–E26 (+ pow2 cap E25b) | FAIL | FAIL | one per row (never-abort.md) |
| E15, E30 | FAIL | FAIL | t0_floor_queue_family, t0_floor_each_piece |
| G01–G26 | FAIL | FAIL | one per row (never-abort.md) |
| E27 (status_of default → OK) | FAIL (14 tests) | FAIL | h3j_unknown_enums, c9_status_map, every null-handle test |
| E28 (rank_of / type_of defaults) | FAIL | FAIL | h3j_unknown_enums |

  57 mutants (one per guard + E25b pow2 cap + E28b), all red in safe mode, 56 in no-safe (E20 safe-only: the
  stack array has no sentinel oracle). Run on 4f34e6b (post-G26 fake).
- Review round (10411a3): reviewer mutants that stayed green now red, plus the new guards; each FAIL in both modes:

| mutant | test |
|---|---|
| G23 `n > cap` dropped (was masked by G24: fake left slots null) | h3j_swapchain_images_lie |
| E21 `want > MAX + 1` (test used MAX + 2) | h3j_swapchain_image_bounds |
| E23 `i > s.count` (test used index 7) | h3j_acquire_index |
| E22 zero check dropped | h3j_swapchain_image_bounds |
| E23 ERROR line removed | h3j_acquire_index |
| G27 surface made() removed | h3j_null_surface |
| G28 queue_wait clamp removed | h3j_wait_past_submitted |
| G29 instance made() removed | h3j_null_instance |

- Floors: c3_unit_tests 35/33 → 77/75 (+42). Shared file with lane A (`tools/floors.json`, one line).
- Verifier round (FAIL on 9a08698), each fix with its red proof (old code = test red on the pre-fix source; mutant
  = guard loosened, the test red):

| fix | red proof | test |
|---|---|---|
| G24 resize: images[0, cap) zeroed before the 2nd vkGetSwapchainImagesKHR (a driver writing fewer than it reports left the destroyed swapchain's image, non-null, in the slot) | old code: OK with the dead handle | h3j_swapchain_resize_stale_image |
| G23 test at the boundary (2nd count cap + 1, was 5) + G23 log line pinned (needle), so zeroed slots + G24 cannot mask it | mutants `n > cap + 1`, G23 dropped | h3j_swapchain_images_lie |
| E17 → ERROR "(driver contract)" + INTERNAL (was UNSUPPORTED); boundaries heapIndex == count, == 16 under count 1000 | old status; mutants `>` for either bound, 16 bound dropped | h3j_memory_heap_index |
| G01 null physical device: one ERROR "(driver contract)" per snapshot (was WARNING per slot); device dropped, snapshot OK | old code | h3j_physical_device_list |
| instance / device extension lists + surface formats zeroed before the fill (unwritten slots read stale heap) | each zeroing dropped alone | h3j_lists_unwritten_slots (test allocator pre-fills the body with the wanted record) |
| never-abort.md: E26 text (caps promise past the ABI range, core never sizes by it); justified rows null proc pointers, masks, ids; comparison row lists every limit; cites re-synced | doc | - |

- No rhift.h lines queued for lane A. Open: D3D12 / DXGI driver values (step k).
