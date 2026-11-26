# Prototype idle CPU and memory

User observation, 2026-11-12: the Windows prototype appears to hold roughly 3%
CPU and 100 MB memory while idle. These figures are not a controlled benchmark;
the running binary, sampling interval, CPU normalization and memory counter are
not yet identified. No matching gpui/waypoint process was visible in the
read-only process snapshot taken during this investigation. Do not report a
measured improvement or invent a baseline from that absence.

Settled native UI must return to blocking waits with no periodic redraw or
layout work unless an actual input, finite animation, task completion or timer
requires it. Steady 3% idle CPU is an open performance defect to investigate.
The reported memory use also needs an explicit breakdown and reduction review;
a concrete budget follows measured engine/renderer/font/cache costs rather than
an unexplained working-set total.

The first source review confirms that the main prototype loop requests App's
calculated wait, and existing motion checks assert indefinite wait after finite
animation completion. Native modal timers arm only inside size/move or menu
loops. These are narrow contract checks, not proof of actual process idleness.
The native thread waits on QS_ALLINPUT with MWMO_INPUTAVAILABLE but removes
messages through a window-specific filter; unhandled foreign/thread messages
are one hypothesis to instrument, not a confirmed cause. Background wake/reset,
queued App effects, repaint requests and native text-input synchronization also
need counters before choosing a fix.

Next work under T220:

- Capture binary identity and a repeatable settled-idle interval, with no user
  interaction; measure total process CPU deltas and explicitly named memory
  counters. Keep startup and active interaction separate.
- Count wake reasons, wait durations, batches, layout/render/present calls and
  pending work. Identify any repeated wake or invalidation; fix the source
  rather than hiding it with an arbitrary sleep or frame cap.
- Break down copied image/text buffers, retained Tree/listener/cache storage,
  allocator reservations and renderer/runtime costs. Distinguish private bytes,
  resident working set and GPU allocations; measure retained growth across
  repeated screen/theme/DPI changes and release.
- Add focused no-work/no-redraw regression checks and repeat the same process
  sample. Do not claim broad performance qualification from a headless fake or
  from a hidden window that has different compositor behavior.

Desktop ownership remains with the user. Headless checks and read-only process
sampling are available; visible launches/movement are deferred until control is
available under the user's existing instructions.

## First executed hidden observation

The optimized checked hidden-window diagnostic now executes the real prototype
composition and one actual GPU presentation with the prototype PMv2 manifest.
Over 7,016 ms it records 28 deliberate 250 ms polls and zero rapid polls, input
batches, events, zero waits or redraws. A 6.918 s process sample records 0.015625 s
CPU: about 0.226% of one core, or 0.0071% normalized across 32 logical processors.
CPU counters have finite resolution; this is not a claim of literal zero work.

Peak sampled total working set is 228,462,592 bytes (217.9 MiB); peak private
committed bytes is 451,338,240 (430.4 MiB). These are different memory categories,
and total working set differs from private working set commonly displayed by
Task Manager. This hidden test has not reproduced the reported visible-idle CPU
use, and it has not explained or reduced the memory footprint.

Inline type sizes show one Scene at 5,514,640 bytes; Tree owns two scene banks,
about10.5 MiB together, plus a 2,721,464-byte Tree state. Scene already contains
its 3,399,184-byte text Atlas and 1,051,184-byte image Atlas. Session already
contains App. These nested sizes must not be summed as independent allocations.
They do not account for allocator reservations, transient composition/cache
allocations, font/runtime libraries or GPU/driver memory.

Run `tools/check-prototype-idle.ps1` to build and observe, or `-ReuseBuild` to
remeasure a hash-verified unchanged compiled artifact. A runner-only change can
reuse that artifact; the report separately records its original build script
and current measurement script hashes. See [recorded data](prototype-idle-baseline.json)
and [validation scope](validation-prototype-idle.md). T220 remains active:
visible idle reproduction, after-work wake checks, staged allocation attribution
and measured memory reductions still remain.

## Staged backend comparison

The [staged results](validation-prototype-memory-stages.md) locate the dominant
increase inside instance/adapter/device/surface setup. Session initialization
adds about19.3MiB of private committed memory; composition is much smaller than
GPU setup. Selecting DX12 on an unrestricted instance does not lower the measured
footprint. A DX12-only instance experiment reduces peak private bytes by roughly
12% in this hidden sample, with different working-set tradeoffs. The default
remains automatic, and no shipped reduction or visible qualification is claimed.

The [backend pixel matrix](validation-backend-pixels.md) now exercises both
restricted-instance candidates against the same offscreen oracles as automatic
selection. This reduces rendering uncertainty; it does not reproduce visible
idle CPU, qualify native composition/fallback or ship a memory reduction.

## Confirmed auxiliary-message busy-spin condition

T222 fixes a reproduced thread-queue condition: a message that the old HWND-only
pump never removed caused almost a full core of polling. In a controlled hidden
native probe, the old source records46,458 polls/313ms with the message still
queued; the fixed frozen source records7 polls/359ms and removes it. The latter
CPU counter does not advance within its resolution. See [fix evidence](validation-auxiliary-idle.md).
This ships a source fix for that condition. It has not yet established the cause
of the visible-user observation, and it does not reduce the measured GPU memory
footprint. T220 remains active.
