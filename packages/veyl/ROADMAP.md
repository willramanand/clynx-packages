# GPUI C3

First make a small native app work. The initial vertical slice contains a retained
counter entity, transient layout/paint descriptions, pointer interaction, visible
bitmap labels and a real wgpu-native render pass. This is the starting point for
a GPUI port, not a compatible replacement.

Design ownership before expanding surface area. Typed handles carry checked lease
identity rather than an owning raw pointer. Explicit cloning creates a new lease;
copying a handle aliases its lease. Weak references observe object identity without
keeping it alive. Scoped macros and defer provide deterministic normal-exit cleanup.

The prototype keeps native descriptor construction in a private C bridge compiled
against exact wgpu headers. Once the public C3 API is exercised, generate raw C3
bindings and move descriptor construction/rendering into C3 without changing users.
The bridge is a deliberate bootstrap dependency, not the intended complete port.

Next, pin a GPUI source revision, map upstream subsystems to C3 modules, and port
selected behaviors: entity/context access, element phases, invalidation, focus,
text shaping/editing and platform input. Reuse proven text/layout libraries where
appropriate. Port Kit controls only after those foundations exist.

Windows x64 comes first because it is executable here. Add Metal/macOS and
Vulkan/Linux adapters next; do not infer support from a portable renderer alone.
Broad tests, accessibility/IME, performance and release engineering follow useful
behavior. Keep a few ownership checks early because they define the public API.
