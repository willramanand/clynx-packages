# T153 queued creation observers

Expanded focused portable checked O1 tests passed for creation observations and
the migrated common/VisualContext consumers. Public unprivileged use and the
existing disposable-copy rejection passed. Final combined native/portable checked
and unchecked integration passed as recorded below.

Cases cover strong retention without listeners, registration before flush,
per-packet activation, cancellation and self-cancellation, callback-fault
continuation, effect/queue/lease/generation pressure, child-before-parent ordering,
body defers, creation in A followed by rendering in B, pending and in-flight route
retirement, registry storage retirement, VisualContext constructors and explicit
discard. Raw Store creation and reserved insertion emit no creation effect.

Creation admission shares effect capacity with held mutable-borrow notifications.
Successful high-level publication owns an independent queued lease. Explicit
flush/discard and teardown order are part of the public C3 adaptation. Broad
platform, native input, IME, accessibility and performance qualification remain
deferred. The final planning score after integration is recorded below.

Final integration uses `construct-force-created-20261111b` (594 project inputs).
Native and portable O1 checked/unchecked runtime entries all passed. Both
109-frame offscreen force-width GPU runs passed with zero mismatches; all 63
compiler rejections and 65 tooling tests passed. CORE-08 earns its existing point:
53% overall / 59% Windows, with the denominator unchanged and Kit excluded.
Broad qualification remains deferred.
