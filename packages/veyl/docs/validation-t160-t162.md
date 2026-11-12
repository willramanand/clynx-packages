# T160–T162 verification

Final combined verification passes from the642-input immutable
`text-queries-reporting-20261111a` wave: complete native and portable O1 suites,
each with compiler safety enabled and disabled. All65 intentional compiler
rejections pass, including exclusive receiver-copy rejection. All58 relevant
tooling tests pass; the seven unchanged verification-wave fixtures were not rerun.
Manifest SHA256:
`8cac1e456a30c0d3e6763d1b4c50ffe541007e49da4628c058c041c5e4e8593c`.
API inventory generation/no-write verification and all eight inventory tests pass.
The selected map has51 scoped adapted records; other lexical items remain
unreviewed, with global coverage unset. All642 live compiled input hashes match
the immutable wave.

T160 focused native and portable O0 checked plus O1 checked/unchecked runs pass.
Source-order query tests cover RTL/mixed and duplicate origins, midpoint ties,
empty/single-byte/multibyte text, ligature interiors, arbitrary byte offsets,
forced positions, weak physical-font lifetimes and failed original capture/retry.
Native instrumentation confirms queries do not call native caret/hit operations
and reuse a successful original Draw capture.

T161 focused native/portable O1 checked/unchecked runs pass. Tests cover value-copy
admission, queue/history limits, first-seen/FIFO class-sensitive deduplication,
stale physical queue capacity, bounded polls, explicit exclusive receiver/alias
lifecycle, provider/reset failure atomicity and independent fake service sinks.
Native CPU checks preserve the source Windows no-op hook and native object balance;
private injected reports are distinguished from ordinary shaping.

T162 focused native O0 checked tests pass. Public shaped/styled/text-field sizes
and both Element/committed editor fields now retain floats. The authored15.5px
font yields a38.75px `m0m` line, rounded39-by16 intrinsic label bounds, a matching
fractional editor caret/hit, independent erased-description copies and actual
native glyph paint. Invalid float admission preserves prior identities, geometry
and atlas bytes. Kit theme fields/catalog are unchanged.

B441/B442 record mechanical worker harness/parser issues. B443/B444 correct the
new UI fixture's flex alignment and text length; they do not change the authored
font advances or production layout behavior.

No shader or GPU pipeline change is included. No new independent pixel oracle,
native project window, input injection or clipboard mutation is claimed by this
batch. Broad platform, performance, IME and accessibility qualification remains
deferred. TEXT-08 now earns its existing point: the metrics, fallback and cache
facade is implemented and executed within the bounded Windows C3 profile.
Independent source review confirms current/previous raw and wrapped maps, exact
keys, promotion/usage/truncation/retirement, frame hooks, provider generations,
source lifetimes and scalar caches. Cache frame hooks remain caller-driven;
current UI Frame/Window uses Scene.Atlas without automatic WindowTextSystem hook
integration. That integration, App delivery and full paint/cursor services remain
TEXT-09 work; wider raster and qualification remain TEXT-07/TEXT-10 work.
The criterion and denominator are unchanged. Fixed planning estimates are now
54% overall /60% Windows, Kit excluded;
global API coverage remains unset.
