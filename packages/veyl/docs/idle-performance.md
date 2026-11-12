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
