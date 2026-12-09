# Accessibility dependency notices

The private native bridge uses the exact Windows-target package graph pinned in
[native/accessibility/pin.json](../../native/accessibility/pin.json). Normal
builds are locked/offline. These notices are copied from checksum-verified crate
archives. The three AccessKit archives omit root license files; those files are
copied from their exact `.cargo_vcs_info.json` source revisions. Source URLs,
archive checksums and copied notice hashes are in [provenance.json](provenance.json).

`accesskit_windows` 0.34.0 is vendored from the same checksum-verified archive into
[native/accessibility/vendor/accesskit_windows-0.34.0](../../native/accessibility/vendor/accesskit_windows-0.34.0/PROVENANCE.md)
and wired with `[patch.crates-io]`; local security patches are listed in its
`PROVENANCE.md`. Its notices remain those below.

AccessKit Authors retain upstream attribution. The C3 ownership/packet adapter
is original and keeps the raw Windows/AccessKit ABI private. Disabled cross-target
lockfile packages are not asserted to be compiled into this Windows bridge.

| Package | Version | Declared license | Retained notices |
|---|---|---|---|
| accesskit | 0.24.1 | MIT OR Apache-2.0 | [LICENSE-MIT](accesskit-0.24.1/LICENSE-MIT), [LICENSE-APACHE](accesskit-0.24.1/LICENSE-APACHE) |
| accesskit_consumer | 0.38.0 | MIT OR Apache-2.0 | [LICENSE-MIT](accesskit_consumer-0.38.0/LICENSE-MIT), [LICENSE-APACHE](accesskit_consumer-0.38.0/LICENSE-APACHE) |
| accesskit_windows | 0.34.0 | MIT OR Apache-2.0 | [LICENSE-MIT](accesskit_windows-0.34.0/LICENSE-MIT), [LICENSE-APACHE](accesskit_windows-0.34.0/LICENSE-APACHE) |
| enumn | 0.1.14 | MIT OR Apache-2.0 | [LICENSE-APACHE](enumn-0.1.14/LICENSE-APACHE), [LICENSE-MIT](enumn-0.1.14/LICENSE-MIT) |
| foldhash | 0.2.0 | Zlib | [LICENSE](foldhash-0.2.0/LICENSE) |
| hashbrown | 0.16.1 | MIT OR Apache-2.0 | [LICENSE-APACHE](hashbrown-0.16.1/LICENSE-APACHE), [LICENSE-MIT](hashbrown-0.16.1/LICENSE-MIT) |
| proc-macro2 | 1.0.107 | MIT OR Apache-2.0 | [LICENSE-APACHE](proc-macro2-1.0.107/LICENSE-APACHE), [LICENSE-MIT](proc-macro2-1.0.107/LICENSE-MIT) |
| quote | 1.0.47 | MIT OR Apache-2.0 | [LICENSE-APACHE](quote-1.0.47/LICENSE-APACHE), [LICENSE-MIT](quote-1.0.47/LICENSE-MIT) |
| static_assertions | 1.1.0 | MIT OR Apache-2.0 | [LICENSE-APACHE](static_assertions-1.1.0/LICENSE-APACHE), [LICENSE-MIT](static_assertions-1.1.0/LICENSE-MIT) |
| syn | 2.0.117 | MIT OR Apache-2.0 | [LICENSE-APACHE](syn-2.0.117/LICENSE-APACHE), [LICENSE-MIT](syn-2.0.117/LICENSE-MIT) |
| unicode-ident | 1.0.24 | (MIT OR Apache-2.0) AND Unicode-3.0 | [LICENSE-APACHE](unicode-ident-1.0.24/LICENSE-APACHE), [LICENSE-MIT](unicode-ident-1.0.24/LICENSE-MIT), [LICENSE-UNICODE](unicode-ident-1.0.24/LICENSE-UNICODE) |
| uuid | 1.18.1 | Apache-2.0 OR MIT | [LICENSE-APACHE](uuid-1.18.1/LICENSE-APACHE), [LICENSE-MIT](uuid-1.18.1/LICENSE-MIT) |
| windows | 0.62.2 | MIT OR Apache-2.0 | [license-apache-2.0](windows-0.62.2/license-apache-2.0), [license-mit](windows-0.62.2/license-mit) |
| windows-collections | 0.3.2 | MIT OR Apache-2.0 | [license-apache-2.0](windows-collections-0.3.2/license-apache-2.0), [license-mit](windows-collections-0.3.2/license-mit) |
| windows-core | 0.62.2 | MIT OR Apache-2.0 | [license-apache-2.0](windows-core-0.62.2/license-apache-2.0), [license-mit](windows-core-0.62.2/license-mit) |
| windows-future | 0.3.2 | MIT OR Apache-2.0 | [license-apache-2.0](windows-future-0.3.2/license-apache-2.0), [license-mit](windows-future-0.3.2/license-mit) |
| windows-implement | 0.60.2 | MIT OR Apache-2.0 | [license-apache-2.0](windows-implement-0.60.2/license-apache-2.0), [license-mit](windows-implement-0.60.2/license-mit) |
| windows-interface | 0.59.3 | MIT OR Apache-2.0 | [license-apache-2.0](windows-interface-0.59.3/license-apache-2.0), [license-mit](windows-interface-0.59.3/license-mit) |
| windows-link | 0.2.1 | MIT OR Apache-2.0 | [license-apache-2.0](windows-link-0.2.1/license-apache-2.0), [license-mit](windows-link-0.2.1/license-mit) |
| windows-numerics | 0.3.1 | MIT OR Apache-2.0 | [license-apache-2.0](windows-numerics-0.3.1/license-apache-2.0), [license-mit](windows-numerics-0.3.1/license-mit) |
| windows-result | 0.4.1 | MIT OR Apache-2.0 | [license-apache-2.0](windows-result-0.4.1/license-apache-2.0), [license-mit](windows-result-0.4.1/license-mit) |
| windows-strings | 0.5.1 | MIT OR Apache-2.0 | [license-apache-2.0](windows-strings-0.5.1/license-apache-2.0), [license-mit](windows-strings-0.5.1/license-mit) |
| windows-threading | 0.2.1 | MIT OR Apache-2.0 | [license-apache-2.0](windows-threading-0.2.1/license-apache-2.0), [license-mit](windows-threading-0.2.1/license-mit) |
