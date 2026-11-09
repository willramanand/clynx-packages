# T4: direct C3 renderer — 2026-11-09

GPU descriptor construction, initialization, shaders/pipeline, resource upload,
surface acquisition, frame encoding/submission/presentation and cleanup now run
in C3. `native/bootstrap.c` was removed. `native/window.c` provides only Win32
window/input/handles/timing; generated C code provides independent verification
facts and has no GPU operations.

The public renderer owner and quad-slice API remain unchanged. Windows x64,
C3 0.8.5_1 and wgpu-native v29.0.1.1 remain the executed configuration.

`./tools/check.ps1` passes:

- Deterministic regeneration check against SHA256-pinned headers and the backend
  capability snapshot: 40 functions, 99 types, 30 INIT constructors.
- Negative regression: the generator rejects the declared/exported but
  unimplemented `wgpuInstanceWaitAny` stub.
- Native window/verification code compiled with `/W4 /WX`.
- 768 independent C/C3 size, alignment, field offset and enum comparisons.
- 194 independent C/C3 descriptor-default field comparisons.
- Existing ownership/scene checks and disposable-resource-copy rejection.
- Compile-time rejection of a device handle passed to buffer release.
- Real C3 renderer initialization and three presented GPU frames; zero GPU
  errors, exit 0.
- Ownership and ABI/default checks also pass with compiler safety disabled.
  The final binary is rebuilt with safety enabled.

Native computer-use review observed readable labels, increment 0→1, reset 1→0,
maximized rendering, restoration to original size and normal close through the
title-bar close button. No gpui-c3 process remained afterward.

The initial migration trial aborted when calling WaitAny. Header presence did
not establish backend implementation. Source inspection confirmed the aborting
stub and synchronous adapter/device callbacks returning NULL_FUTURE. The current
path verifies callback delivery before returning from initialization. Source
URLs/hashes and the excluded exports are in `tools/wgpu-capabilities.json`.

This is a renderer-sized raw binding migration. It does not establish complete
WebGPU bindings, GPUI/Kit compatibility, cross-platform support, Unicode/IME,
accessibility, benchmarks or a Rust-equivalent safety guarantee. The raw layer
does not encode C constness, slice lengths or ownership annotations. The public
wrapper supplies scoped lifetime conventions, typed faults and checked leases.

Driver calls, including native device polling/destruction, can still block. The
existing ten-second smoke-loop deadline is not a driver watchdog. Recoverable
surface loss/outdated acquisition gets at most three immediate retries; timeout
or occlusion skips the frame until another event. Broader recovery/scheduling
belongs with subsequent platform/invalidation work.
