# T95: pinned path tessellation and triangle scene painting

Executed 2026-11-10 on Windows x64. `ui::path` builds filled/stroked immutable
meshes through pinned Lyon, and Scene/custom paint emits clipped triangle
instances through the current renderer. The selected GPUI reference is
`path_builder.rs`, blob `40a6e71e0a1738adf1ed261183d2340682826992` (347 lines),
at Zed `f0d896f2c18a543335eb155f729d36b624695591`. Public C3 ownership and private
ABI code are original. Existing GPUI attribution and new package notices remain.

The exact nine compiled registry packages match that checkout's Cargo.lock.
Normal builds use the locked project-local cache offline; explicit bootstrap is
separate. A tooling regression checks manifest/lock/checksum identities. Native
opaque mesh ownership remains scoped to build; final Path geometry belongs to C3.
The native boundary catches unwinding from tessellation, checks finite/bounded
commands/options/transformed controls/output and normalizes triangle winding.

`tests/unit/paths.c3` executes actual Lyon tessellation, checking EvenOdd holes
(area 300) versus NonZero same-winding contours (400), analytic quadratic/cubic
areas, all cap/join modes, affine composition, degree rotation and transform-before-
stroke semantics. A 10×10 pixel-center reference raster assigns exactly one
triangle per pixel, including the shared diagonal. Scene clipping retains original
points; encoded degenerate triangles reject. Capacity and translated-coordinate
failures do not partially append. Completely clipped geometry uses no capacity.
Custom painting checks node-local translation, explicit Path owner cleanup and
committed scene preservation on callback failure. Clone/alias/take/weak retirement,
full 64-resource registry, source-preserving build errors, moved registry and
runtime thread guards also execute.

Portable checked/unchecked suites pass. Windows `tools/check.ps1 -Headless` passes
generated/data/ABI checks, eight tooling tests, existing fake native transport
checks, actual DirectWrite/WIC CPU checks, checked/unchecked suites and 43 intended
compile-time rejections. The added fixture rejects generic entity-read copying of
an owned Path. Final application/check executables are rebuilt checked.

Separately, `tools/check-path-shader.ps1` successfully creates an actual headless
wgpu-native device and validates the updated WGSL plus the real pipeline/bindings.
There is no native window, surface, frame presentation or interactive input in
that check. It does not establish GPU pixel readback agreement or visual quality.
No live path/window/GPU presentation, real IME/accessibility, broad performance or
macOS/Linux qualification ran. Binary edge coverage, missing SVG arcs/dashes and
full canvas facade remain explicit limitations. See [path API](paths.md).

The user's supplied framework/VeryaOS references were recorded during this work
in [product direction](product-direction.md); Kit is outside active port scope.
They guide future typography, SVG/icons, backdrop materials, native bindings and
performance work rather than importing a browser or widget catalog.
