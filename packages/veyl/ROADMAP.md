# GPUI C3

First make a small native app work. The initial vertical slice contains a retained
counter entity, transient layout/paint descriptions, pointer interaction, visible
bitmap labels and a real wgpu-native render pass. This is the starting point for
a GPUI port, not a compatible replacement.

Design ownership before expanding surface area. Typed handles carry checked lease
identity rather than an owning raw pointer. Explicit cloning creates a new lease;
copying a handle aliases its lease. Weak references observe object identity without
keeping it alive. Scoped macros and defer provide deterministic normal-exit cleanup.

T4 replaces the GPU bootstrap bridge with generated raw C3 bindings and a C3
renderer. Forty functions, 99 transitive types and 30 default constructors cover
the current renderer. C/C3 layout/enum and default comparisons protect the ABI;
the pinned backend's known aborting stubs are excluded. Only window/input code
remains in the native C adapter. This completes the renderer-sized migration,
not the full WebGPU API or platform matrix.

GPUI and Kit source reference identities are already recorded in
`docs/port-map.md`. T7 implements the first T5 behavior slice: typed entity stores,
checked read/update contexts, deferred notifications, weak observers and demand
invalidation. The counter updates through a context; a second entity displays
notifications delivered through a weak subscription. This adapts selected GPUI
behavior with explicit C3 cleanup, not a Rust API translation.

T8 adds the explicit built-in element lifecycle: build, layout, prepaint/hit
testing, paint and commit. Exact keyed paths retain identity and local pointer
state across rebuilds/reordering. Failed frames leave previous output intact.
The counter demonstrates swapping buttons while their counts follow their keys.
Layout remains fixed-height columns with bitmap labels.

Next continue T5 with clipping and overflow/scroll behavior on this tree, then
broader layout sizing, ordered platform input, focus and text shaping/editing.
Keep the quad renderer and entity boundary small. Reuse proven text/layout
libraries where appropriate. Port Kit controls only after those foundations exist.
T6 stays deferred until that useful foundation exists; task numbers do not put Kit
ahead of unfinished T5 work.

Windows x64 comes first because it is executable here. Add Metal/macOS and
Vulkan/Linux adapters next; do not infer support from a portable renderer alone.
Broad tests, accessibility/IME, performance and release engineering follow useful
behavior. Keep a few ownership checks early because they define the public API.
