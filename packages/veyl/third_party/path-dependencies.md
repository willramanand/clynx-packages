# Path dependencies and reference attribution

The original C3 builder/ownership/scene adaptation follows selected behavior in
GPUI `path_builder.rs` at Zed `f0d896f2c18a543335eb155f729d36b624695591`, blob
`40a6e71e0a1738adf1ed261183d2340682826992`. Its Apache-2.0 notice is retained in
[gpui/LICENSE-APACHE.txt](gpui/LICENSE-APACHE.txt). GPUI Rust source is not linked.

`native/path` links the exact Lyon geometry/path/tessellation/measurement versions
and support packages in that checkout's Cargo.lock. All ten compiled registry packages are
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
