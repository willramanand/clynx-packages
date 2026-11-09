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
`docs/port-map.md`. Next port selected behaviors: entity/context access,
element phases, invalidation, focus,
text shaping/editing and platform input. Reuse proven text/layout libraries where
appropriate. Port Kit controls only after those foundations exist.

Windows x64 comes first because it is executable here. Add Metal/macOS and
Vulkan/Linux adapters next; do not infer support from a portable renderer alone.
Broad tests, accessibility/IME, performance and release engineering follow useful
behavior. Keep a few ownership checks early because they define the public API.
