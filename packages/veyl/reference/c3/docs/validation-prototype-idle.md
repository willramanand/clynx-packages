# Hidden prototype idle diagnostic evidence

T220 remains active. V263 adds a bounded diagnostic; it does not claim the idle
CPU/memory issue fixed or any additional fixed-baseline capability earned.

`tools/check-prototype-idle.ps1` builds core-only production sources with the
actual prototype Session/rendering/motion/modal functions and a diagnostic entry.
It embeds and verifies the prototype PerMonitorV2/CommonControls manifest, uses
optimized checked C3 and preserves the default 1 MiB PE stack. The native window
is created hidden and nonactivating and checked hidden/inactive before and after
observation; no visible launch, desktop input or settings changes occur. One GPU
presentation initializes the production upload/present path before sampling.

The first unmanifested local draft records28 polls over7032ms with no rapid wakes
or redraws. The final manifested run records28 polls over7016ms, also no rapid
wakes/events/redraws. The final report includes64 process samples over6.9184392s,
actual CPU delta, explicit memory counters and non-additive inline type sizes.
The CPU and peak memory arithmetic was independently checked against those
samples. Compiled C3/native-header/config/asset inputs match their build hashes;
only the measuring script changed after compilation to fix log sharing and
ordered-dictionary peak calculation. Its separate hash is recorded, and
`-ReuseBuild` verifies unchanged binary, compiled project inputs and mode before
launch. Kernel/toolchain/OS hermeticity is not claimed.

Binary SHA-256:
`e57b870428e5725abad2cf0f171ca8ae262de45b9fd34adfb2a9a2daef07e512`.
First measuring script SHA-256:
`f83a003694c375540c3ae374073311357ad5a417fd5e82d3845bbe462ea760ed`.
Recorded data: [prototype-idle-baseline.json](prototype-idle-baseline.json).
Local complete samples/build manifest: `build/prototype-idle/idle-report.json`
and `build/prototype-idle/build-inputs.json`.

Initial diagnostic failures were script-relative import/hash paths, a C3
initialized-multiple-declaration typo, Windows output-log sharing and missing
peak aggregation over ordered dictionaries. The corrected tool executes to
completion and rejects absent memory/CPU interval data. These failures are
recorded under B555-B558; no production behavior was changed. Four architecture
tests pass. An intentional checked/unchecked reuse mismatch rejects before child
launch with the expected mode diagnostic; the API inventory check passes.

No full production runtime suite was repeated for these diagnostic-only changes.
The preceding T219 production sources already passed complete frozen native and
portable suites. This actual native/GPU diagnostic does not establish visible
idle performance, post-job signal reset behavior, repeated-use memory growth,
GPU allocation attribution or a footprint reduction. Those remain T220 work.

Subsequent [staged backend evidence](validation-prototype-memory-stages.md) uses
a newer explicitly recorded binary and script; the first-run hashes above remain
historical evidence, not hashes of the current measuring script.
