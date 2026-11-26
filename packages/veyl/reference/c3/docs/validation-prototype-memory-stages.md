# Staged hidden GPU memory observations

T220 / V264 remains active. The measurement now snapshots current-process CPU,
working set and private committed bytes through startup and explicit cleanup.
The helper uses the pinned Windows SDK and remains test-only. No cross-process
memory reads, desktop input or visible windows are used.

The final checked O1 binary records15 checkpoints: before Session, initialized
Session, native window, instance, surface, adapter, device, configured surface,
pipeline, opened renderer, first composition, first present, settled idle,
released renderer and released Session. A private optional observer and instance
factory expose constructor checkpoints only to internal diagnostics. Public
renderer signatures, automatic backend selection and runtime lifetime checks
remain unchanged.

Five fresh-process runs use the same binary, source inputs, shader and device
IDs (vendor4318/device11141, discrete adapter). Parent samples stop as soon as
IDLE_RESULT is published, so teardown CPU cannot enter the idle interval.
Single-backend/AllEmptyFlags variants use explicit native instance extras with
zero flags. AllEmptyFlags is a control for that native extras initialization;
it does not disable C3 runtime lifetime checks.

| Case | Actual backend | Peak working set MiB | Peak private committed MiB |
|---|---|---:|---:|
| Auto | Vulkan | 218.64 | 429.41 |
| DX12 | D3D12 | 248.60 | 437.51 |
| DX12Only | D3D12 | 206.40 | 377.91 |
| VulkanOnly | Vulkan | 193.58 | 403.76 |
| AllEmptyFlags | Vulkan | 214.84 | 430.39 |

The Auto run records private memory of2.12MiB before Session,21.43MiB after
Session setup,22.87MiB after the hidden window,75.98MiB after the instance,
147.36MiB after adapter selection,365.31MiB after device creation,418.86MiB after
surface configuration and422.43MiB after pipeline creation. Composition then
adds about1.18MiB. GPU setup dominates this observed increase; stage deltas are
not exclusive allocator/driver ownership accounting.

DX12 adapter selection on an unrestricted instance does not improve this run.
The DX12Only experiment lowers peak private committed memory by about12% versus
Auto, while VulkanOnly has the lower sampled total working set. These different
counters do not identify one universally best backend. All runs finish without
GPU errors, remain hidden/inactive and report28 deliberately timed polls with
no rapid wakes, input events, zero waits or redraws. That establishes the stated
hidden observation only; no pixel oracle, visible transparency/snap/monitor or
broad performance qualification was performed for alternate backends.

After explicit renderer release, the Auto snapshot is378.14MiB private; after
Session release it is359.27MiB. That is an immediate process snapshot, not proof
of a leak, proof of eventual reclamation or a complete driver allocation map.
No trimming, forced collection or artificial memory cap hides retained pages.

The production default is unchanged. Further work must qualify an intentional
backend policy and explain the large adapter/device increase before claiming
footprint reduction in the shipped prototype. The reported visible3% idle CPU
still needs reproduction, including after finite background work.

Results: [machine-readable cases](prototype-memory-stages.json). Local complete
samples/build provenance: `build/prototype-idle/idle-report-*.json` and
`build/prototype-idle/build-inputs.json`. Reproduce with
`tools/check-prototype-idle.ps1 -BackendSelection Auto`; after that build, use
`-ReuseBuild -BackendSelection DX12`, `DX12Only`, `VulkanOnly` or `AllEmptyFlags`.
The helper rejects a selected-backend mismatch and incomplete stage output.

Complete Windows checked and portable unchecked O1 suites pass against immutable
wave `prototype-memory-20261112a` (1,095 project inputs). Every frozen and current
project SHA-256 matches; both binaries retain the default1MiB PE stack. All67
tooling tests and the API inventory check pass (76 reviewed mappings, semantic
coverage unset).

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `8f3aeb5f4aea3f5282e24dee58bb29d54265333269eb0e8a57533cf5af13cc68` |
| Portable unchecked O1 | `f71e1d640e061c0cab40a1a51e3ed2a8520916f2e59b45b87722662d48b3b9ac` |

The actual five-case diagnostic uses checked O1 binary
`4902f20b5e35b076e2e3d3c9422014028b9def788b9318a4aa0d5e45544884d3`,
with587 recorded build inputs including the pinned native wgpu headers. Its
source hashes and default1MiB stack were checked independently. Each case has
15 ordered checkpoints and an actual adapter matching its requested type.
Neither the earlier8-stage drafts nor their pre-fix cleanup-inclusive CPU
samples are final evidence.

The constructor observer/factory aliases are private; B560 records the draft
visibility correction before promotion. B559 records exclusion of teardown
CPU from the idle sample. Source helper and runner defaults are not promoted
into public GPU or platform ABI. T220 remains active.


T221 adds [explicit backend pixel evidence](validation-backend-pixels.md) over
the same instance factories. That subsequent qualification is offscreen only;
the measured memory cases above and unchanged-default scope remain historical.
