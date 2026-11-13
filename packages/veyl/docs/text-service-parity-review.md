# Selected text-service operation review

T156–T159 final integrated verification: one immutable 627-input text-services-20261111a wave; complete native and portable O1 checked/unchecked suites; styled16-frame and forced133-frame GPU comparisons in both modes; all64 compiler rejections. Full tooling checks are recorded in the validation note. Source-stable focused worker evidence remains historical supporting detail.

31 review-eligible lexical methods only: TextSystem21, WindowTextSystem6, LineWrapper4. No percentage or total API denominator. Reporting transport, App integration and unreviewed frame/paint breadth are tracked separately.

The [JSON review](text-service-parity-review.json) records exact inventory IDs, declarations, source hashes, signatures, concrete C3 behavior, intentional adaptations, remaining differences and operation-specific evidence. The primary agent accepted these scoped records into the method mapping after [final integration](validation-history.md#validation-t156-t159). The fixed planning estimate is unchanged.

Adapted means the selected operation exists within the explicit bounded C3 contract. Partial identifies a named behavior or outstanding integrated evidence. Missing identifies an absent published operation. Similar names and existing rendering substrates are not equivalent services.

All source pins were checked against SHA256 and Git blob identity. The Windows DirectWrite implementation at lines124–204 has no prewarm override; its inherited platform.rs:1557 hook is empty. Resolving descriptors is therefore the actual Windows work for this operation. The C3 owner stays on its owning thread, and no performance improvement is claimed.

Main-thread checks, explicit clone/take/release and checked weak upgrades replace Rust shared ownership. Assignment does not retain; compiler-enforced moves, memory safety and OS sandboxing are not claimed. T161 implements missing-grapheme transport and receiver ownership despite its crate-private source visibility; App callback/subscription/foreground delivery remains a separate concrete gap. Broad platform, performance, IME and accessibility qualification remains deferred.

| Operation | Proposal | Remaining work |
|---|---|---|
| `TextSystem::new` | adapted | Scoped operation present |
| `TextSystem::all_font_names` | adapted | Scoped operation present |
| `TextSystem::add_fonts` | adapted | Scoped operation present |
| `TextSystem::get_font_for_id` | adapted | Scoped operation present |
| `TextSystem::resolve_font` | adapted | Scoped operation present |
| `TextSystem::prewarm_fonts` | adapted | Scoped operation present |
| `TextSystem::bounding_box` | adapted | Scoped operation present |
| `TextSystem::typographic_bounds` | adapted | Scoped operation present |
| `TextSystem::advance` | adapted | Scoped operation present |
| `TextSystem::layout_width` | adapted | Scoped operation present |
| `TextSystem::em_width` | adapted | Scoped operation present |
| `TextSystem::em_advance` | adapted | Scoped operation present |
| `TextSystem::ch_width` | adapted | Scoped operation present |
| `TextSystem::ch_advance` | adapted | Scoped operation present |
| `TextSystem::units_per_em` | adapted | Scoped operation present |
| `TextSystem::cap_height` | adapted | Scoped operation present |
| `TextSystem::x_height` | adapted | Scoped operation present |
| `TextSystem::ascent` | adapted | Scoped operation present |
| `TextSystem::descent` | adapted | Scoped operation present |
| `TextSystem::baseline_offset` | adapted | Scoped operation present |
| `TextSystem::line_wrapper` | adapted | Scoped operation present |
| `WindowTextSystem::new` | adapted | Scoped operation present |
| `WindowTextSystem::shape_line` | adapted | Scoped operation present |
| `WindowTextSystem::shape_text` | adapted | Scoped operation present |
| `WindowTextSystem::layout_line` | adapted | Scoped operation present |
| `WindowTextSystem::layout_width` | adapted | Scoped operation present |
| `WindowTextSystem::em_layout_width` | adapted | Scoped operation present |
| `LineWrapper::wrap_line` | adapted | Scoped operation present |
| `LineWrapper::should_truncate_line` | adapted | Scoped operation present |
| `LineWrapper::truncate_line` | adapted | Scoped operation present |
| `LineWrapper::truncate_wrapped_line` | adapted | Scoped operation present |

## Operation evidence

### TextSystem::new

**Source:** [crates/gpui/src/text_system.rs:252](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L252). Install platform text service, ten-font primary fallback stack, metrics/raster/resolution caches, wrapper pool, font generation and missing-glyph reporting channel.

**C3:** `src/text/system/lifetime.c3`: TextSystem.init; `src/text/system/resolution.c3`: default_primary_fallbacks; `src/text/wrapper/values.c3`: LineWrapperPool Address-stable explicitly initialized/closed main-thread owner and selected compile-time backend replace Arc<dyn PlatformTextSystem>/locks. Bounded caches, explicit faults and no implicit destruction.

**Remaining:** No selected-operation reporting-state gap: T161 supplies lazy generation-scoped state, single receiver, source-backed Windows sink and transactional successful-font-change reset. Explicit empty-addition/same-provider no-ops and bounded main-thread poll ownership are documented C3 adaptations. App callback/executor delivery remains a separate operation.

**Evidence:** [text_system.c3](../tests/unit/text_system.c3): Uninitialized/moved/thread/closed/stale service admission.; [text_system.c3](../tests/support/text_system.c3): Explicit face/source/line lifetime, capacities and source ten-font fallback order..

**Later integration:** [Reporting lifecycle and frozen verification](validation-history.md#validation-t160-t162).

### TextSystem::all_font_names

**Source:** [crates/gpui/src/text_system.rs:290](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L290). Ask backend for family names including added fonts, sort exact strings and remove duplicates.

**C3:** `src/text/system/font_names.c3`: TextSystem.all_font_names Explicit immutable FontNames owner and caller-slice copy replace Vec<String>; <=4096 sorted unique families and staged admission.

**Remaining:** No selected-operation gap in installed+configured provider union. Font installation outside this service and broad enumeration/platform qualification are excluded.

**Evidence:** [text_system.c3](../tests/platform/windows/text_system.c3): font_names tests actual installed/provider union, owner independence and native admission cleanup.; [text_system.c3](../tests/support/text_system.c3): Case/UTF8 exact sort+dedup, copied snapshots, capacity/failure/thread/source ownership..

### TextSystem::add_fonts

**Source:** [crates/gpui/src/text_system.rs:301](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L301). Add copied/static font byte data through backend; on success clear descriptor resolution, reset missing-glyph reporter and increment generation so line caches invalidate.

**C3:** `src/text/system/font_loading.c3`: TextSystem.add_fonts/add_font_files; `src/text/system/provider.c3`: TextSystem.set_font_collection Borrowed bytes are copied into explicit FontFile owners; stage immutable provider extension and pins, publish only on success, advance checked epoch and lazily invalidate line caches. Existing retained lines survive. No process font installation.

**Remaining:** No selected-operation reporting-state gap: T161 supplies lazy generation-scoped state, single receiver, source-backed Windows sink and transactional successful-font-change reset. Explicit empty-addition/same-provider no-ops and bounded main-thread poll ownership are documented C3 adaptations. App callback/executor delivery remains a separate operation.

**Evidence:** [text_system.c3](../tests/platform/windows/text_system.c3): font_loading tests native family/style preservation, repeated addition and rollback.; [text_system.c3](../tests/support/text_system.c3): font_loading tests invalid second source, native failure, cumulative64 limit and staged owner-capacity rollback..

**Later integration:** [Reporting lifecycle and frozen verification](validation-history.md#validation-t160-t162).

### TextSystem::get_font_for_id

**Source:** [crates/gpui/src/text_system.rs:335](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L335). Search descriptor-resolution cache for a direct Font matching the FontId; return None if unavailable.

**C3:** `src/text/system/lifetime.c3`: TextSystem.get_font_for_id C3 returns copied canonical resolved selector from the checked retained face entry. It remains available after resolution-cache FIFO eviction while its FontId epoch is valid; invalid/foreign/cleared IDs fault rather than return None. Selector contains checked weak source references, not implicit owner clones.

**Remaining:** This stable retained-entry lookup intentionally differs from source direct-cache-only optional lookup. No missing selected behavior under that explicit contract.

**Evidence:** [text_system.c3](../tests/platform/windows/text_system.c3): Native resolved source/fallback selector inspection.; [text_system.c3](../tests/support/text_system.c3): Provider-first/explicit-source selector identity, epoch and invalid ID checks..

### TextSystem::resolve_font

**Source:** [crates/gpui/src/text_system.rs:351](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L351). Use cached direct/fallback resolution; otherwise try full requested font, cache missing candidates and walk the ordered primary fallback stack.

**C3:** `src/text/system/resolution.c3`: TextSystem.resolve_font/direct_candidate; `src/text/system/provider.c3`: provider_font Main-thread checked source/policy pins, provider-first lookup, explicit-source override and FONT_NOT_FOUND fault replace synchronized Rust lookup and panic. Native infrastructure failure remains distinct from confirmed absence.

**Remaining:** No selected-operation gap in the bounded retained service. Source fallback on backend errors is intentionally narrowed: C3 only falls back on confirmed family absence.

**Evidence:** [text_system.c3](../tests/platform/windows/text_system.c3): resolution/font_provider tests actual alias/default/custom fallback and source priority.; [text_system.c3](../tests/support/text_system.c3): Negative/direct/fallback cache, native error distinction, full selector ordering, stale source, capacity and epoch checks..

### TextSystem::prewarm_fonts

**Source:** [crates/gpui/src/text_system.rs:365](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L365). Resolve descriptors sequentially, deduplicate resulting FontIds in first-seen order and invoke PlatformTextSystem.prewarm_fonts once, including an empty list.

**C3:** `src/text/system/prewarm.c3`: TextSystem.prewarm_fonts; `src/platform/windows/font_prewarm.c3`: text::backend::prewarm_fonts Borrow checked FaceData pointers during one synchronous hook after FontId dedup. Keep service on owner thread; no executor scheduling. Source Windows implementation124-204 has no override of empty platform.rs1557 default, so backend no-op is source-backed; no measured speedup claim.

**Remaining:** No selected-operation gap in the published Windows hook contract. Sequential resolution failure leaves earlier cache entries and skips hook. Main-thread ownership is retained despite Rust background recommendation; no performance improvement is asserted.

**Evidence:** [prewarm_fonts.c3](../tests/unit/prewarm_fonts.c3): Empty/uninitialized/moved/thread/closed guards.; [prewarm_fonts.c3](../tests/support/prewarm_fonts.c3): Executed isolated O1 safe=yes/no: ordered resolved-ID dedup, no shaping, failure/capacity, provider/source/policy and clear/close.; [prewarm_fonts.c3](../tests/platform/windows/prewarm_fonts.c3): Executed isolated O1 safe=yes/no: actual installed/bundled/provider resolution, no extra native hook object retention, authored later shaping and balanced cleanup..

### TextSystem::bounding_box

**Source:** [crates/gpui/src/text_system.rs:379](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L379). Scale retained primary-face design bounding box by font size/units per em.

**C3:** `src/text/system/metrics.c3`: TextSystem.bounding_box -> font_measurements.bounding_box Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored metric-font box, signed coordinates and fractional scale oracles.; [text_system.c3](../tests/support/text_system.c3): Authored metric-font box, signed coordinates and fractional scale oracles..

### TextSystem::typographic_bounds

**Source:** [crates/gpui/src/text_system.rs:384](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L384). Map one scalar to a primary glyph, fail if unavailable, query design contour bounds and scale.

**C3:** `src/text/system/metrics.c3`: TextSystem.typographic_bounds -> glyph_for_char -> glyph_metrics Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored m and zero contour widths18/8 at20px; missing scalar returns MISSING_GLYPH.; [text_system.c3](../tests/support/text_system.c3): Authored m and zero contour widths18/8 at20px; missing scalar returns MISSING_GLYPH..

### TextSystem::advance

**Source:** [crates/gpui/src/text_system.rs:403](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L403). Map one scalar to a primary glyph, fail if unavailable, scale design advance in both axes.

**C3:** `src/text/system/metrics.c3`: TextSystem.advance -> glyph_for_char -> glyph_metrics Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored m and zero advances20/10 at20px, distinct from contour bounds18/8.; [text_system.c3](../tests/support/text_system.c3): Authored m and zero advances20/10 at20px, distinct from contour bounds18/8..

### TextSystem::layout_width

**Source:** [crates/gpui/src/text_system.rs:416](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L416). Encode one scalar and shape it as a complete single-font layout; return the native layout width, not primary glyph advance.

**C3:** `src/text/system/metrics.c3`: TextSystem.layout_width Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes. Exact float size/scalar/options cache stores copied widths; source does not require that cache.

**Remaining:** No selected-operation gap after T155 fractional shaping. Do not substitute ideal primary advance or isolated glyph bounds.

**Evidence:** [validation-history.md#validation-t155](validation-history.md#validation-t155): All four frozen O1 runtime modes; fractional shaping/cache evidence.; [fractional_text.c3](../tests/platform/windows/fractional_text.c3): 15.5px scalar width and feature-dependent actual shaping.; [text_system.c3](../tests/platform/windows/text_system.c3): Native calt/fallback width differs from primary advance; failure/cache/source cases..

### TextSystem::em_width

**Source:** [crates/gpui/src/text_system.rs:434](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L434). Return m contour width through typographic_bounds.

**C3:** `src/text/system/metrics.c3`: TextSystem.em_width Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored m width18 at20px and13.95 at15.5px; differs from m advance.; [text_system.c3](../tests/support/text_system.c3): Authored m width18 at20px and13.95 at15.5px; differs from m advance..

### TextSystem::em_advance

**Source:** [crates/gpui/src/text_system.rs:441](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L441). Return m advance through advance.

**C3:** `src/text/system/metrics.c3`: TextSystem.em_advance Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored m advance20 at20px and15.5 at15.5px; differs from m contour width.; [text_system.c3](../tests/support/text_system.c3): Authored m advance20 at20px and15.5 at15.5px; differs from m contour width..

### TextSystem::ch_width

**Source:** [crates/gpui/src/text_system.rs:448](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L448). Return zero contour width through typographic_bounds.

**C3:** `src/text/system/metrics.c3`: TextSystem.ch_width Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored zero width8 at20px and6.2 at15.5px; differs from zero advance.; [text_system.c3](../tests/support/text_system.c3): Authored zero width8 at20px and6.2 at15.5px; differs from zero advance..

### TextSystem::ch_advance

**Source:** [crates/gpui/src/text_system.rs:455](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L455). Return zero advance through advance.

**C3:** `src/text/system/metrics.c3`: TextSystem.ch_advance Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored zero advance10 at20px and7.75 at15.5px; differs from zero contour width.; [text_system.c3](../tests/support/text_system.c3): Authored zero advance10 at20px and7.75 at15.5px; differs from zero contour width..

### TextSystem::units_per_em

**Source:** [crates/gpui/src/text_system.rs:462](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L462). Read cached primary-face units-per-em metric.

**C3:** `src/text/system/metrics.c3`: TextSystem.units_per_em Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored design units1000; immutable face metrics are retained and reused.; [text_system.c3](../tests/support/text_system.c3): Authored design units1000; immutable face metrics are retained and reused..

### TextSystem::cap_height

**Source:** [crates/gpui/src/text_system.rs:467](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L467). Scale cached primary-face capital-height metric.

**C3:** `src/text/system/metrics.c3`: TextSystem.cap_height Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored cap-height700 design units; independent fractional scaling.; [text_system.c3](../tests/support/text_system.c3): Authored cap-height700 design units; independent fractional scaling..

### TextSystem::x_height

**Source:** [crates/gpui/src/text_system.rs:472](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L472). Scale cached primary-face x-height metric.

**C3:** `src/text/system/metrics.c3`: TextSystem.x_height Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored x-height500 design units; independent fractional scaling.; [text_system.c3](../tests/support/text_system.c3): Authored x-height500 design units; independent fractional scaling..

### TextSystem::ascent

**Source:** [crates/gpui/src/text_system.rs:477](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L477). Scale cached primary-face ascent.

**C3:** `src/text/system/metrics.c3`: TextSystem.ascent Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored positive ascent800 design units and fractional cases.; [text_system.c3](../tests/support/text_system.c3): Authored positive ascent800 design units and fractional cases..

### TextSystem::descent

**Source:** [crates/gpui/src/text_system.rs:483](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L483). Scale cached primary-face descent under source signed-metric convention.

**C3:** `src/text/system/metrics.c3`: TextSystem.descent Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Native font metrics map the positive Windows descent into source negative design descent; at_size preserves that signed value.; [text_system.c3](../tests/support/text_system.c3): Native font metrics map the positive Windows descent into source negative design descent; at_size preserves that signed value..

### TextSystem::baseline_offset

**Source:** [crates/gpui/src/text_system.rs:488](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L488). Return (line_height-ascent-descent)/2+ascent from scaled metrics.

**C3:** `src/text/system/metrics.c3`: TextSystem.baseline_offset -> FontMeasurements.baseline_offset Checked epoch FontId, explicit fault and finite 0<size<=128 float pixels replace unchecked/shared Rust queries. Primary-face metrics stay separate from shaped fallback width; private DirectWrite ABI never escapes.

**Remaining:** No selected-operation gap found under the stated bounded Windows profile. Other platforms and broad font qualification remain deferred.

**Evidence:** [validation-history.md#validation-t122](validation-history.md#validation-t122): Recorded source/ownership/native evidence; this audit does not rerun it.; [metric-api-review.md](metric-api-review.md): Recorded source/ownership/native evidence; this audit does not rerun it.; [text_system.c3](../tests/platform/windows/text_system.c3): Authored custom line-height formula and invalid/nonfinite input guards.; [text_system.c3](../tests/support/text_system.c3): Authored custom line-height formula and invalid/nonfinite input guards..

### TextSystem::line_wrapper

**Source:** [crates/gpui/src/text_system.rs:515](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L515). Resolve font, pop reusable per-font-and-size character width cache from wrapper pool, construct wrapper and return handle that returns cache on Drop.

**C3:** `src/text/wrapper/lifetime.c3`: TextSystem.line_wrapper/LineWrapperHandle.release/take; `src/text/wrapper/values.c3`: LineWrapperPool/WrapperWidths Exclusive mutable handle uses explicit release/take, checked parent/epoch/thread and bounded16-active/8-idle cache pool instead of Arc/Drop. Assignment aliases a handle and does not retain; no clone or weak API. ASCII128/nonASCII64 width caches are per-font/exact-size.

**Remaining:** No selected-operation gap under the bounded exclusive-handle contract. clear expires active measurement authority; stale release discards its cache, and close refuses active handles.

**Evidence:** [line_wrapper.c3](../tests/unit/line_wrapper.c3): Value/admission/explicit handle contract.; [line_wrapper.c3](../tests/support/line_wrapper.c3): Worker-reported all four focused O1 lane modes; width reuse, active/idle capacity, fractional key, clear/stale/thread/alias and release.; [line_wrapper.c3](../tests/platform/windows/line_wrapper.c3): Actual width-cache return after explicit release and source retirement after clear..

### WindowTextSystem::new

**Source:** [crates/gpui/src/text_system.rs:643](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L643). Construct a per-window text facade with shared TextSystem and generation-aware line-layout cache.

**C3:** `src/text/window/services.c3`: WindowTextSystem.init Address-stable WindowTextSystem wraps checked parent TextSystem and LineCache without requiring a native window. Explicit TextLine/StyledTextLine clone/take/release owners and copied decorations replace shared Rust line owners.

**Remaining:** Selected source operation exists under the stated bounded contract. T156 C plus the snapshot-pointer source overlay passes all four focused O1 Window modes with unchanged assertions. Final root frozen integration qualification remains separate; full Window/ShapedLine APIs and unrelated IME/accessibility are outside this operation.

**Evidence:** [window_text.c3](../tests/platform/windows/window_text.c3): Parent address/thread/close checks and headless constructor; explicit LineCache lifecycle.; [window_text.c3](../tests/support/window_text.c3): Synthetic source boundaries/cache/admission rollback and retained ownership.; [check-window-overlay.ps1](../.local/t159-draft/check-window-overlay.ps1): Executed immutable C with only borrowed-snapshot source overlay: native O1 checked23.53s/unchecked16.27s; synthetic checked1.52s/unchecked1.24s. Compile times diagnose optimizer behavior, not product performance..

### WindowTextSystem::shape_line

**Source:** [crates/gpui/src/text_system.rs:672](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L672). Build font-free decoration runs (including background), merge equal adjacent decorations, call layout_line and retain original text/layout with styles.

**C3:** `src/text/window/services.c3`: WindowTextSystem.shape_line Address-stable WindowTextSystem wraps checked parent TextSystem and LineCache without requiring a native window. Explicit TextLine/StyledTextLine clone/take/release owners and copied decorations replace shared Rust line owners.

**Remaining:** Selected source operation exists under the stated bounded contract. T156 C plus the snapshot-pointer source overlay passes all four focused O1 Window modes with unchanged assertions. Final root frozen integration qualification remains separate; full Window/ShapedLine APIs and unrelated IME/accessibility are outside this operation.

**Evidence:** [window_text.c3](../tests/platform/windows/window_text.c3): Independent retained layout/decorations, source background boundary distinction, atomic owner/cache admission and original native layout raster path.; [window_text.c3](../tests/support/window_text.c3): Synthetic source boundaries/cache/admission rollback and retained ownership.; [check-window-overlay.ps1](../.local/t159-draft/check-window-overlay.ps1): Executed immutable C with only borrowed-snapshot source overlay: native O1 checked23.53s/unchecked16.27s; synthetic checked1.52s/unchecked1.24s. Compile times diagnose optimizer behavior, not product performance..

### WindowTextSystem::shape_text

**Source:** [crates/gpui/src/text_system.rs:716](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L716). Consume nonzero TextRun lengths across LF separators, split logical lines including empties, resolve styles, include backgrounds in decoration-change font-run segmentation, wrap with one global clamp budget and return independently retained wrapped styled lines.

**C3:** `src/text/window/paragraph.c3`: WindowTextSystem.shape_text; `src/text/window/paragraph_values.c3`: ParagraphLineOptions/StyledWrappedLines; `src/text/line/styled_wrapped_owner.c3`: StyledWrappedLine explicit owners; `src/text/line/styled_wrapped_atlas.c3`: Atlas.prepare_styled_wrapped_line Address-stable WindowTextSystem wraps checked parent TextSystem and LineCache without requiring a native window. Explicit TextLine/StyledTextLine clone/take/release owners and copied decorations replace shared Rust line owners. LF byte consumption/global wrap clamp and background-sensitive segmentation must be preserved separately from shape_line.

**Remaining:** No selected-service gap under explicit bounded ownership, global soft-boundary clamp and original-layout paint adaptations. Retained styled wrapped paint packets remain uncached; no independent multiline pixel or broad platform/performance/IME/accessibility qualification is claimed.

**Evidence:** [Frozen combined verification](validation-history.md#validation-t156-t159), plus six immutable focused native/portable O0/O1 variants; source LF styles, background segmentation, explicit zero/global clamp, native paint and failure-atomic cache journal.

### WindowTextSystem::layout_line

**Source:** [crates/gpui/src/text_system.rs:852](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L852). Resolve TextRun fonts; merge adjacent identical resolved fonts only when color/underline/strike match, ignoring background-only changes; cache by required shaping boundaries and optional force width.

**C3:** `src/text/window/services.c3`: WindowTextSystem.layout_line Address-stable WindowTextSystem wraps checked parent TextSystem and LineCache without requiring a native window. Explicit TextLine/StyledTextLine clone/take/release owners and copied decorations replace shared Rust line owners.

**Remaining:** Selected source operation exists under the stated bounded contract. T156 C plus the snapshot-pointer source overlay passes all four focused O1 Window modes with unchanged assertions. Final root frozen integration qualification remains separate; full Window/ShapedLine APIs and unrelated IME/accessibility are outside this operation.

**Evidence:** [window_text.c3](../tests/platform/windows/window_text.c3): Background-only ligature reuse, color/decoration boundary shaping, exact fractional/font/force cache keys.; [window_text.c3](../tests/support/window_text.c3): Synthetic source boundaries/cache/admission rollback and retained ownership.; [check-window-overlay.ps1](../.local/t159-draft/check-window-overlay.ps1): Executed immutable C with only borrowed-snapshot source overlay: native O1 checked23.53s/unchecked16.27s; synthetic checked1.52s/unchecked1.24s. Compile times diagnose optimizer behavior, not product performance..

### WindowTextSystem::layout_width

**Source:** [crates/gpui/src/text_system.rs:908](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L908). Encode scalar and cache native unwrapped line with one resolved FontId run and no force width; return layout width.

**C3:** `src/text/window/services.c3`: WindowTextSystem.layout_width Address-stable WindowTextSystem wraps checked parent TextSystem and LineCache without requiring a native window. Explicit TextLine/StyledTextLine clone/take/release owners and copied decorations replace shared Rust line owners.

**Remaining:** Selected source operation exists under the stated bounded contract. T156 C plus the snapshot-pointer source overlay passes all four focused O1 Window modes with unchanged assertions. Final root frozen integration qualification remains separate; full Window/ShapedLine APIs and unrelated IME/accessibility are outside this operation.

**Evidence:** [window_text.c3](../tests/platform/windows/window_text.c3): Native scalar/feature width through line cache, exact fractional size and frame reuse.; [window_text.c3](../tests/support/window_text.c3): Synthetic source boundaries/cache/admission rollback and retained ownership.; [check-window-overlay.ps1](../.local/t159-draft/check-window-overlay.ps1): Executed immutable C with only borrowed-snapshot source overlay: native O1 checked23.53s/unchecked16.27s; synthetic checked1.52s/unchecked1.24s. Compile times diagnose optimizer behavior, not product performance..

### WindowTextSystem::em_layout_width

**Source:** [crates/gpui/src/text_system.rs:925](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system.rs#L925). Delegate cached scalar layout width for m.

**C3:** `src/text/window/services.c3`: WindowTextSystem.em_layout_width Address-stable WindowTextSystem wraps checked parent TextSystem and LineCache without requiring a native window. Explicit TextLine/StyledTextLine clone/take/release owners and copied decorations replace shared Rust line owners.

**Remaining:** Selected source operation exists under the stated bounded contract. T156 C plus the snapshot-pointer source overlay passes all four focused O1 Window modes with unchanged assertions. Final root frozen integration qualification remains separate; full Window/ShapedLine APIs and unrelated IME/accessibility are outside this operation.

**Evidence:** [window_text.c3](../tests/platform/windows/window_text.c3): Authored m scalar width and cached layout reuse rather than primary contour width.; [window_text.c3](../tests/support/window_text.c3): Synthetic source boundaries/cache/admission rollback and retained ownership.; [check-window-overlay.ps1](../.local/t159-draft/check-window-overlay.ps1): Executed immutable C with only borrowed-snapshot source overlay: native O1 checked23.53s/unchecked16.27s; synthetic checked1.52s/unchecked1.24s. Compile times diagnose optimizer behavior, not product performance..

### LineWrapper::wrap_line

**Source:** [crates/gpui/src/text_system/line_wrapper.rs:77](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/line_wrapper.rs#L77). Concatenate text and inline-element placeholders; walk Unicode breaks/grapheme boundaries using cached isolated scalar widths plus explicit element widths; yield UTF8 boundaries with continuation indentation.

**C3:** `src/text/wrapper/wrap.c3`: LineWrapperHandle.wrap_line; `src/text/wrapper/plans.c3`: Source scalar truncation/word-wrap planner; `src/platform/windows/wrapper_width.c3`: Private source-style Draw/HitTest isolated-scalar widths Copied bounded outputs and explicit checked handle release replace borrowed iterators/Cow/Drop. Scalar truncation semantics are distinct from grapheme-safe wrap and from final shaped-fit Atlas safeguards.

**Remaining:** No selected-operation gap under copied bounded output/exclusive cache adaptations. Worker reports all four final focused live O1 modes passed; broader platform/performance/IME/accessibility qualification remains deferred.

**Evidence:** [line_wrapper.c3](../tests/unit/line_wrapper.c3): Direction/affix/index/copied output admission.; [line_wrapper.c3](../tests/support/line_wrapper.c3): Worker-reported O1 safe=yes/no source strict-affix/floor,2:1 middle, style edits, grapheme/inline-element/indent, pool and error/lifetime cases.; [line_wrapper.c3](../tests/platform/windows/line_wrapper.c3): Worker-reported O1 safe=yes/no independently authored m/0/A widths plus SDK controls oracle (NUL/tab/CR/LF/VT/FF/NEL/U2028/U2029), nonASCII eviction and native source cleanup..

### LineWrapper::should_truncate_line

**Source:** [crates/gpui/src/text_system/line_wrapper.rs:241](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/line_wrapper.rs#L241). For START/END accumulate cached isolated scalar widths, reserve strict-affix budget before each scalar and truncate when width.floor()>budget; MIDDLE returns None in this public query.

**C3:** `src/text/wrapper/truncate.c3`: LineWrapperHandle.should_truncate_line; `src/text/wrapper/plans.c3`: Source scalar truncation/word-wrap planner; `src/platform/windows/wrapper_width.c3`: Private source-style Draw/HitTest isolated-scalar widths Copied bounded outputs and explicit checked handle release replace borrowed iterators/Cow/Drop. Scalar truncation semantics are distinct from grapheme-safe wrap and from final shaped-fit Atlas safeguards.

**Remaining:** No selected-operation gap under copied bounded output/exclusive cache adaptations. Worker reports all four final focused live O1 modes passed; broader platform/performance/IME/accessibility qualification remains deferred.

**Evidence:** [line_wrapper.c3](../tests/unit/line_wrapper.c3): Direction/affix/index/copied output admission.; [line_wrapper.c3](../tests/support/line_wrapper.c3): Worker-reported O1 safe=yes/no source strict-affix/floor,2:1 middle, style edits, grapheme/inline-element/indent, pool and error/lifetime cases.; [line_wrapper.c3](../tests/platform/windows/line_wrapper.c3): Worker-reported O1 safe=yes/no independently authored m/0/A widths plus SDK controls oracle (NUL/tab/CR/LF/VT/FF/NEL/U2028/U2029), nonASCII eviction and native source cleanup..

### LineWrapper::truncate_line

**Source:** [crates/gpui/src/text_system/line_wrapper.rs:348](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/line_wrapper.rs#L348). Use cached isolated widths; START removes through next scalar boundary, END trims trailing whitespace/punctuation, MIDDLE budgets remaining content2:1 front/back; splice affix and update TextRun lengths/styles.

**C3:** `src/text/wrapper/truncate.c3`: LineWrapperHandle.truncate_line; `src/text/wrapper/plans.c3`: Source scalar truncation/word-wrap planner; `src/platform/windows/wrapper_width.c3`: Private source-style Draw/HitTest isolated-scalar widths Copied bounded outputs and explicit checked handle release replace borrowed iterators/Cow/Drop. Scalar truncation semantics are distinct from grapheme-safe wrap and from final shaped-fit Atlas safeguards.

**Remaining:** No selected-operation gap under copied bounded output/exclusive cache adaptations. Worker reports all four final focused live O1 modes passed; broader platform/performance/IME/accessibility qualification remains deferred.

**Evidence:** [line_wrapper.c3](../tests/unit/line_wrapper.c3): Direction/affix/index/copied output admission.; [line_wrapper.c3](../tests/support/line_wrapper.c3): Worker-reported O1 safe=yes/no source strict-affix/floor,2:1 middle, style edits, grapheme/inline-element/indent, pool and error/lifetime cases.; [line_wrapper.c3](../tests/platform/windows/line_wrapper.c3): Worker-reported O1 safe=yes/no independently authored m/0/A widths plus SDK controls oracle (NUL/tab/CR/LF/VT/FF/NEL/U2028/U2029), nonASCII eviction and native source cleanup..

### LineWrapper::truncate_wrapped_line

**Source:** [crates/gpui/src/text_system/line_wrapper.rs:410](https://github.com/zed-industries/zed/blob/f0d896f2c18a543335eb155f729d36b624695591/crates/gpui/src/text_system/line_wrapper.rs#L410). For <=1 lines or START delegate flat width*max-lines; MIDDLE delegates one width; otherwise track word-wrap boundaries, source indent and final-line affix cut, then splice text/styles.

**C3:** `src/text/wrapper/truncate.c3`: LineWrapperHandle.truncate_wrapped_line; `src/text/wrapper/plans.c3`: Source scalar truncation/word-wrap planner; `src/platform/windows/wrapper_width.c3`: Private source-style Draw/HitTest isolated-scalar widths Copied bounded outputs and explicit checked handle release replace borrowed iterators/Cow/Drop. Scalar truncation semantics are distinct from grapheme-safe wrap and from final shaped-fit Atlas safeguards.

**Remaining:** No selected-operation gap under copied bounded output/exclusive cache adaptations. Worker reports all four final focused live O1 modes passed; broader platform/performance/IME/accessibility qualification remains deferred.

**Evidence:** [line_wrapper.c3](../tests/unit/line_wrapper.c3): Direction/affix/index/copied output admission.; [line_wrapper.c3](../tests/support/line_wrapper.c3): Worker-reported O1 safe=yes/no source strict-affix/floor,2:1 middle, style edits, grapheme/inline-element/indent, pool and error/lifetime cases.; [line_wrapper.c3](../tests/platform/windows/line_wrapper.c3): Worker-reported O1 safe=yes/no independently authored m/0/A widths plus SDK controls oracle (NUL/tab/CR/LF/VT/FF/NEL/U2028/U2029), nonASCII eviction and native source cleanup..

Final accepted records and remaining behavior are authoritative in the JSON review. Combined verification is recorded in [T156–T159 evidence](validation-history.md#validation-t156-t159); earlier worker execution notes remain historical.

T160–T162 accepts the two reporting-state records as scoped adapted after [final verification](validation-history.md#validation-t160-t162); App delivery and complete styled paint are still separate.
