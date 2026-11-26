# Text break dependency notices

The private ICU line-break service uses the exact ICU 2.3.0 compiled-data configuration from pinned GPUI commit `f0d896f2c18a543335eb155f729d36b624695591`. Every locked registry version and archive checksum matches that upstream lock. Normal builds are locked and offline; `tools/bootstrap-text.ps1` explicitly populates the project-local cache.

All locked package notices are retained byte for byte below, including optional packages not selected by this build. `native/text/pin.json` records archive and notice SHA-256 values and the actually compiled subset. No dictionary/LSTM segmentation or complex-script tailoring is enabled beyond upstream configuration.

| Package | License expression | Selected | Notices |
|---|---|---|---|
| displaydoc 0.2.5 | MIT OR Apache-2.0 | yes | [LICENSE-APACHE](text/displaydoc-0.2.5/LICENSE-APACHE), [LICENSE-MIT](text/displaydoc-0.2.5/LICENSE-MIT) |
| icu_collections 2.3.0 | Unicode-3.0 | yes | [LICENSE](text/icu_collections-2.3.0/LICENSE) |
| icu_locale_core 2.3.0 | Unicode-3.0 | yes | [LICENSE](text/icu_locale_core-2.3.0/LICENSE) |
| icu_locale_fallback 2.3.0 | Unicode-3.0 | yes | [LICENSE](text/icu_locale_fallback-2.3.0/LICENSE) |
| icu_locale_fallback_data 2.3.0 | Unicode-3.0 | yes | [LICENSE](text/icu_locale_fallback_data-2.3.0/LICENSE) |
| icu_provider 2.3.0 | Unicode-3.0 | yes | [LICENSE](text/icu_provider-2.3.0/LICENSE) |
| icu_segmenter 2.3.0 | Unicode-3.0 | yes | [LICENSE](text/icu_segmenter-2.3.0/LICENSE) |
| icu_segmenter_data 2.3.0 | Unicode-3.0 | yes | [LICENSE](text/icu_segmenter_data-2.3.0/LICENSE) |
| litemap 0.8.0 | Unicode-3.0 | yes | [LICENSE](text/litemap-0.8.0/LICENSE) |
| potential_utf 0.1.3 | Unicode-3.0 | yes | [LICENSE](text/potential_utf-0.1.3/LICENSE) |
| proc-macro2 1.0.107 | MIT OR Apache-2.0 | yes | [LICENSE-APACHE](text/proc-macro2-1.0.107/LICENSE-APACHE), [LICENSE-MIT](text/proc-macro2-1.0.107/LICENSE-MIT) |
| quote 1.0.47 | MIT OR Apache-2.0 | yes | [LICENSE-APACHE](text/quote-1.0.47/LICENSE-APACHE), [LICENSE-MIT](text/quote-1.0.47/LICENSE-MIT) |
| serde 1.0.229 | MIT OR Apache-2.0 | no | [LICENSE-APACHE](text/serde-1.0.229/LICENSE-APACHE), [LICENSE-MIT](text/serde-1.0.229/LICENSE-MIT) |
| serde_core 1.0.229 | MIT OR Apache-2.0 | no | [LICENSE-APACHE](text/serde_core-1.0.229/LICENSE-APACHE), [LICENSE-MIT](text/serde_core-1.0.229/LICENSE-MIT) |
| serde_derive 1.0.229 | MIT OR Apache-2.0 | no | [LICENSE-APACHE](text/serde_derive-1.0.229/LICENSE-APACHE), [LICENSE-MIT](text/serde_derive-1.0.229/LICENSE-MIT) |
| smallvec 1.16.1 | MIT OR Apache-2.0 | yes | [LICENSE-APACHE](text/smallvec-1.16.1/LICENSE-APACHE), [LICENSE-MIT](text/smallvec-1.16.1/LICENSE-MIT) |
| stable_deref_trait 1.2.1 | MIT OR Apache-2.0 | yes | [LICENSE-APACHE](text/stable_deref_trait-1.2.1/LICENSE-APACHE), [LICENSE-MIT](text/stable_deref_trait-1.2.1/LICENSE-MIT) |
| syn 2.0.117 | MIT OR Apache-2.0 | yes | [LICENSE-APACHE](text/syn-2.0.117/LICENSE-APACHE), [LICENSE-MIT](text/syn-2.0.117/LICENSE-MIT) |
| syn 3.0.3 | MIT OR Apache-2.0 | yes | [LICENSE-APACHE](text/syn-3.0.3/LICENSE-APACHE), [LICENSE-MIT](text/syn-3.0.3/LICENSE-MIT) |
| synstructure 0.13.2 | MIT | yes | [LICENSE](text/synstructure-0.13.2/LICENSE) |
| tinystr 0.8.4 | Unicode-3.0 | yes | [LICENSE](text/tinystr-0.8.4/LICENSE) |
| unicode-ident 1.0.24 | (MIT OR Apache-2.0) AND Unicode-3.0 | yes | [LICENSE-APACHE](text/unicode-ident-1.0.24/LICENSE-APACHE), [LICENSE-MIT](text/unicode-ident-1.0.24/LICENSE-MIT), [LICENSE-UNICODE](text/unicode-ident-1.0.24/LICENSE-UNICODE) |
| utf8_iter 1.0.4 | Apache-2.0 OR MIT | yes | [COPYRIGHT](text/utf8_iter-1.0.4/COPYRIGHT), [LICENSE-APACHE](text/utf8_iter-1.0.4/LICENSE-APACHE), [LICENSE-MIT](text/utf8_iter-1.0.4/LICENSE-MIT) |
| writeable 0.6.4 | Unicode-3.0 | yes | [LICENSE](text/writeable-0.6.4/LICENSE) |
| yoke 0.8.3 | Unicode-3.0 | yes | [LICENSE](text/yoke-0.8.3/LICENSE) |
| yoke-derive 0.8.2 | Unicode-3.0 | yes | [LICENSE](text/yoke-derive-0.8.2/LICENSE) |
| zerofrom 0.1.6 | Unicode-3.0 | yes | [LICENSE](text/zerofrom-0.1.6/LICENSE) |
| zerofrom-derive 0.1.6 | Unicode-3.0 | yes | [LICENSE](text/zerofrom-derive-0.1.6/LICENSE) |
| zerotrie 0.2.5 | Unicode-3.0 | yes | [LICENSE](text/zerotrie-0.2.5/LICENSE) |
| zerovec 0.11.8 | Unicode-3.0 | yes | [LICENSE](text/zerovec-0.11.8/LICENSE) |
| zerovec-derive 0.11.5 | Unicode-3.0 | yes | [LICENSE](text/zerovec-derive-0.11.5/LICENSE) |
