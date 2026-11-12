# T151 construction and background adapters

Focused checked and unchecked O1 runs passed for existing-reservation construction
and actual background callback/future execution. Cases include ownership transfer,
fault and early-return preservation, provenance, capacity, worker execution,
priority, wake, cancellation and disposal. Both disposable-input copy routes
reject at compile time in both modes. The immutable worker input manifest is
`build/t151-inputs/manifest.json` (252 compiler inputs, 269 project file hashes).

The background adapter validates its origin once before transfer and uses the
existing background engine. It does not capture the origin. The insertion builder
does not cancel a caller reservation. Explicit candidate edits survive failure.
B416/B417/B419 record fixture corrections; no broader qualification is inferred.

Combined T151-T154 integration passed as recorded below.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.
