# Paths and custom vector painting

`ui::path` provides checked C3 path commands, explicit immutable mesh ownership
and native fill/stroke tessellation. It uses the exact Lyon packages in the pinned
GPUI checkout behind a private Rust ABI. No raw native mesh pointer is public.
See [dependency notices](../third_party/path-dependencies.md).

```c3
path::Registry registry;
registry.init()!;
defer registry.close()!!;
path::Builder builder=path::stroke(1.75);
builder.options.start_cap=path::Cap.ROUND;
builder.options.end_cap=path::Cap.ROUND;
builder.move_to({2,10})!;
builder.line_to({8,16})!;
builder.line_to({20,3})!;
path::Path check=builder.build(&registry)!;
defer check.release()!!;
scene.path(check,{20,30},ui::rgb(0x3fd0bc))!;
```

`fill(rule)` and `stroke(width)` initialize valid defaults. Zero-initialized
Options are not default stroke options. Builders accept move/line/quadratic/cubic,
closed subpaths and polygons. `curve_to(to,control)` matches GPUI argument order.
Move must start each subpath explicitly. Commands are copied and bounded at 256.
Build preserves the builder on success/failure and publishes a new immutable Path.
It supports EvenOdd/NonZero fill rules, butt/square/round caps and
miter/miter-clip/round/bevel joins. `arc_to` and `relative_arc_to` delegate to
the pinned SVG arc builder; `dash_array` copies bounded patterns and repeats odd
length lists once. Invalid/all-zero patterns reject before tessellation.

`transform(matrix)`, `translate`, uniform `scale` and degree-based `rotate` compose
in the same order as the pinned builder. Transform applies before tessellation,
so scaling a centerline does not also scale its authored stroke width. Bounds
describe actual normalized tessellated triangles. Current limits are 8192 output
triangles, coordinates within ±1,000,000, tolerance 0.001–10,000, positive width up
to 1,000,000 and miter limit 1–1000. Invalid/overflowing transforms or options reject.

Registry storage is address-stable and main-thread-bound. It must outlive all Path
and WeakPath accesses, including checked failures. Path clone acquires an
independent lease, assignment aliases, take clears its source, release retires it
and weak upgrade validates lifetime. Final release frees C3-owned triangle data.
Build's temporary native mesh is freed on all ordinary/fallible exits. This is
explicit cleanup, not implicit C3 destruction or a memory-safety guarantee.

Scene.path translates the mesh, preflights every visible triangle and appends
clipped instances atomically in paint order. Rectangular clipping retains the
original triangle points. Renderer mode 2 uses three client-pixel points with a
canonical edge/top-left rule; adjacent triangles share pixels without double
alpha coverage in the CPU reference. `CustomContext.path(path,origin,color)` is
paint-only and adds the custom node's final world origin, using inherited clipping
and frame rollback. Failed custom painting preserves the committed scene.

`Scene.path` keeps binary triangle coverage. `Scene.path_aa` opts into a cached
mesh-union A8 mask with density and fractional-origin keys. `CustomContext.path_aa`
uses the actual Tree density. Initialize the Scene Atlas with `reset_text` first
(automatic for Tree); direct logical clip/origin use the supplied scale. CPU
masks are bounded to8entries/4MiB per Path and2048x1024texels per mask; Scene
placements retain copied paint independently. Atlas reset invalidates placements.
Source release, rollback and per-texel CPU/GPU behavior have focused evidence.

Path gradients/materials, general raw-Lyon buffer import/option compatibility
and broad live visual/performance qualification remain. The checked C3 interface
is a bounded adaptation, not a complete upstream Rust ABI or VeryaOS fidelity
claim. See [initial paths](validation-history.md#validation-t95), [arcs/dashes](validation-history.md#validation-t174-t175)
and [retained framework services](retained-framework-services.md).

Normal builds are offline. Fresh setup: `tools/bootstrap-path.ps1` fetches exact
locked packages into the ignored local cache. `tools/check-path-shader.ps1`
explicitly creates a headless GPU device to validate the actual WGSL/pipeline;
it creates no window/surface and submits no presentation.
