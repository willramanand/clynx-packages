# T136 pinned method inventory evidence

The source index pins all 96 Rust files under `crates/gpui/src` at commit
`f0d896f2c18a543335eb155f729d36b624695591`, with Git blob and SHA256 identities.
The deterministic lexical ledger contains 5,177 items, 4,166 ordinary-route
candidates, nine reviewed partial mappings, 1,579 skipped records and 2,156
unresolved records. These overlapping extraction categories are not a completion
denominator. Semantic/transitive API coverage remains unset.

Eight inventory fixtures passed comment/string/lifetime/generic parsing,
trait/owner visibility, grouped exports, inherited conditions, deterministic
output, pinned hashes and mapping validation. Eighteen source-cache fixtures
passed without network, including containment, symlink/junction, exact pinned
URLs, redirect refusal, both hashes, bounded transport/cache bytes, missing-only
fetching, explicit repair and atomic cleanup. The real offline cache check
verified 96 entries with zero fetches/repairs. Generation followed by no-write
`--check` passed. See [source provisioning](api-source-cache.md).

The combined tooling discovery ran 64 tests successfully after the six-lane
integration. No downloaded source is executed by the cache tool. Fresh clones
must explicitly provision the ignored cache before the inventory check.

Root wildcard/external/macro/type resolution and conditional compilation still
need semantic review. The seed map deliberately assigns no complete items.
The 57 older grouped contracts and fixed 52% overall / 58% Windows estimate are
unchanged; Kit is excluded.
