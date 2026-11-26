# Shared Windows GPU devices

T272 moves instance/adapter/device/queue ownership and persistent callback
userdata into a private, explicitly counted, thread-owned context. Compatible
windows share that context. Surfaces, pipelines, buffers and text/image textures
remain per window. This follows the pinned GPUI Windows renderer's shared-device
and per-window-resource split; public C3 GPU APIs retain typed values and handles.

Reuse checks the requested backend, instance factory, feature policy, device
health and new surface compatibility. Failed construction releases the candidate's
reference; last-owner cleanup unlinks the context and retires native resources.
Offscreen constructors stay isolated unless an internal diagnostic opts in.
Minimized draws skip GPU context access; nonzero draws reject missing contexts.

The 1,264-input source wave is `shared-device-window-20261113b`, manifest SHA256
`89779d88185dfd114ab49275de2a1e1cce0946c2de2f6b6a18a5b74f3d2e1dd1`.
[Machine evidence](shared-device-results.json) records binary/log hashes and input
verification. Optimized checked Windows runtime checks pass. All 794 portable
sources and 72 captured native inputs exactly match the preceding optimized
portable checkpoint; that result is carried forward, not reported as a new run.

The optimized ownership fixture passes on D3D12 and Vulkan: six readbacks and
6,144 exact channel comparisons per backend. Two states use one device while
retaining independent images/buffers. Either may close first; the survivor still
renders. Default offscreen isolation, feature/backend/thread/refcount admission,
explicit owner clones, late observer faults, owner-capacity failure, stable error
callbacks after origin retirement, poisoned-context exclusion and last-owner
cleanup are checked. Actual hidden windows exercise the surface/close/fault paths.
Unchanged sprite/glyph/SVG/grayscale oracles also pass on both backends: 13 captures,
32,808 comparisons each, zero mismatches under their existing tolerances.

Three fresh processes per mode use the same optimized checked executable, two
hidden workbench windows and D3D12-first policy. Runs are sequential and balanced
in order. Each presents initially, then samples approximately seven seconds of
settled idle with zero input, redraws, presentations or zero-timeout waits.

| Median sampled idle peak | Separate devices | Shared device | Reduction |
| --- | ---: | ---: | ---: |
| Private bytes | 692,416,512 | 431,894,528 | 37.63% |
| Working set bytes | 335,147,008 | 246,317,056 | 26.50% |

Context identities prove two devices versus one. Forced preferred-device failure
also passes: three construction attempts leave one healthy shared ordinary-policy
device. Its memory is separate from the paired reduction result. The newly built
production workbench passes 100 headless frames and hidden two-window lifecycle
checks; its recorded source hashes match the wave.

These peaks cover the sampled idle interval, not startup maxima or GPU VRAM.
CPU intervals are short and quantized; observed zero deltas do not prove zero CPU
use. Release snapshots describe enclosing cleanup operations, not exclusive
allocator ownership or leak freedom. Footprint remains excessive. Visible desktop,
monitor movement, IME, assistive technology and final performance budgets remain
unqualified. Existing windows fail predictably on a poisoned shared device;
automatic device-loss recovery remains open. Planning estimates stay 62% overall
and 69% Windows. C3 assignment does not retain, and this supplies no implicit
destructor, Arc, cross-thread ownership or memory-safety guarantee.
