# Layout dependencies

The layout conversion/rounding reference is GPUI at the pinned Zed commit,
Apache-2.0. Its [retained notice](gpui/LICENSE-APACHE.txt) preserves the upstream
copyright and terms. GPUI itself is not linked as a Rust crate. The original
supporting kernel plus these adaptation references are recorded as MIT AND
Apache-2.0 in its package metadata.

The Windows production layout engine and isolated bridge checks use the following
libraries. T86 promotes the shared kernel into `native/layout`; its `pin.json`
and `Cargo.lock` record identities and checksums. Bootstrap downloads are confined
to the project's ignored `.local` cache.

| Library | Version | License selected | Notice |
|---|---|---|---|
| Taffy | 0.15.0 | MIT | [Taffy license](taffy/LICENSE.txt) |
| slotmap | 1.0.7 | Zlib | [slotmap license](slotmap/LICENSE.txt) |
| smallvec | 1.16.1 | MIT (dual MIT/Apache-2.0) | [smallvec license](smallvec/LICENSE.txt) |
| version_check (build only) | 0.9.5 | MIT (dual MIT/Apache-2.0) | [version_check license](version_check/LICENSE.txt) |

Taffy's crate archive omits its LICENSE file. The notice here was retrieved from
the crate's recorded source commit
[`eb6450694f33e2b7413e40677f230ff63f0fc194`](https://github.com/DioxusLabs/taffy/blob/eb6450694f33e2b7413e40677f230ff63f0fc194/LICENSE),
Git blob `f6b3d8f95569d0dfca076b6b24901b2a4a89aca8`. The other notices are copied
from the exact downloaded archives. Serde and its macro dependencies are resolved
in the lockfile but disabled and absent from the compiled bridge dependency tree.
No source from those disabled crates is redistributed here.

The upstream GPUI reference is Zed
[`f0d896f2c18a543335eb155f729d36b624695591`](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/taffy.rs).
The original bridge uses its layout/measurement architecture as a behavioral
reference, with explicit C3 call ownership and private C packets.
