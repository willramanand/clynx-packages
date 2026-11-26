# Path dependencies and reference attribution

The original C3 builder/ownership/scene adaptation follows selected behavior in
GPUI `path_builder.rs` at Zed `f0d896f2c18a543335eb155f729d36b624695591`, blob
`40a6e71e0a1738adf1ed261183d2340682826992`. Its Apache-2.0 notice is retained in
[gpui/LICENSE-APACHE.txt](gpui/LICENSE-APACHE.txt). GPUI Rust source is not linked.

`native/path` links the exact Lyon geometry/path/tessellation/measurement versions
and support packages in that checkout's Cargo.lock. The optional AA route also
reuses pinned tiny-skia packages already selected by the SVG kernel. All eighteen compiled registry packages are
checksum-pinned in its lockfile and pin.json. Bootstrap is explicit; normal
Windows/portable CPU builds are offline using the project-local cache.

| Library | Version | Selected license/notice |
|---|---|---|
| lyon_tessellation | 1.0.16 | [MIT](lyon/LICENSE-MIT), Apache-2.0 alternative retained |
| lyon_path | 1.0.16 | [MIT](lyon/LICENSE-MIT) |
| lyon_algorithms | 1.0.16 | [MIT](lyon/LICENSE-MIT), Apache-2.0 alternative retained |
| lyon_geom | 1.0.17 | [MIT](lyon/LICENSE-MIT) |
| arrayvec | 0.7.6 | [MIT](arrayvec/LICENSE.txt) |
| autocfg, build only | 1.5.0 | [MIT](autocfg/LICENSE.txt) |
| euclid | 0.22.14 | [MIT](euclid/LICENSE.txt) |
| float_next_after | 1.0.0 | [MIT](float_next_after/LICENSE.txt) |
| libm | 0.2.16 | [MIT](libm/LICENSE.txt) |
| num-traits | 0.2.19 | [MIT](num-traits/LICENSE.txt) |
| tiny-skia, tiny-skia-path | 0.11.4 | [BSD-3-Clause](svg/tiny-skia/LICENSE), [path notice](svg/tiny-skia-path/LICENSE) |
| arrayref | 0.3.9 | [BSD-2-Clause](svg/arrayref/LICENSE) |
| bytemuck | 1.24.0 | [MIT](svg/bytemuck/LICENSE-MIT), alternatives retained by SVG notices |
| cfg-if | 1.0.4 | [MIT](svg/cfg-if/LICENSE-MIT) |
| log | 0.4.29 | [MIT](svg/log/LICENSE-MIT) |
| strict-num | 0.1.1 | [MIT](svg/strict-num/LICENSE) |
| float-cmp | 0.9.0 | [MIT](svg/float-cmp/LICENSE) |

Supporting notices are copied from their exact downloaded archives. Lyon's
archives omit license files; its retained MIT/Apache texts come from the
tessellation archive's recorded source commit
`3e88e8e7ca5d5fa85859f6e3a6c4012abadfbd31`, with Git blob identities in pin.json.
The private checked wrapper is original. Its dash measurement and range-split
ordering adapt the pinned GPUI `PathBuilder::tessellate_stroke`; SVG arcs delegate
to the pinned Lyon `WithSvg` implementation. The algorithm crate archive has
SHA256 `f4c0829e28c4f336396f250d850c3987e16ce6db057ffe047ce0dd54aab6b647`.
Dash measurement omits exact zero-length Line events to avoid a pinned sampler
NaN defect at ordinary SVG arc starts. Curve geometry, range splitting and
undashed degenerate cap behavior stay delegated to the pinned libraries.
Final product distribution/footprint review remains separate.

`Scene.path_aa` is an opt-in quality/performance adaptation: all retained mesh
triangles fill one nonzero-winding tiny-skia mask, so interior edges have no
separate alpha blending. A 4x-resolution mask with 4x4 box resolve gives 16x16
effective coverage. Cached output is at most 2048x1024 A8 texels; temporary mask
storage is at most 32 MiB. Each Path keeps up to 8 CPU masks/4 MiB with explicit
`aa_cache_info`/`clear_aa_cache`; Scene placements retain copied bytes independently.
Initialize Scene's A8 Atlas with `reset_text` (automatic in Tree). Direct AA origin
and clip are logical, supplied scale creates physical quads/texels; custom paint
uses Tree density. Binary `Scene.path` output is unchanged.

A local optimized three-sample observation of two-triangle cold masks measured
median 0.007 ms at 19x19, 0.093 ms at 131x99, 1.129 ms at 515x387, 4.288 ms at 1027x771 and
11.010 ms at 2048x1024. These exclude Atlas uploads and are not broad performance
qualification. Coverage uses the pinned rasterizer's finite sampling/fixed-point
precision, rather than an exact analytical-coverage or GPUI pixel-parity claim.
