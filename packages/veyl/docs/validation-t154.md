# T154 associated-window constructor fallback

The frozen checked O1 focused suite passed both the associated-window adapter
tests and the complete creation-observation suite. Immutable inputs are recorded
by `build/t154-inputs/manifest.json` (264 compiler inputs, 282 project file hashes).
Unchecked and combined integration verification passed as recorded below.

Each constructor attempts fresh associated-window entry. Only entry unavailability
(stale, closed or busy) enables App-only fallback. App/thread/source validation,
callback faults and publication faults propagate. The callback runs at most once.
Fallback preserves an existing ambient route. New queues a creation event;
reserved insertion does not. Failure preserves caller-owned candidates and
external reservations; private new reservations cancel during cleanup.

B421 records a mechanical C3 catch-expression correction. No project window or
input injection was used. The final planning score is recorded below; broad qualification remains deferred.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.
