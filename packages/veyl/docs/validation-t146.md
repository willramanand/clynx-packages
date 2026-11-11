# T146 explicit current-window route evidence

V180 adds direct App-private entity/window associations, scoped active routes,
successful-publication seeding and post-commit render updates. The core stores
private checked identities without UI types; the UI bridge resolves an existing
window update scope. Lookup never searches retained dependency lists and closing
the newest target does not select an older one.

Final focused `-O1` checked and optimized runs passed from identical immutable
`build/t146-inputs/manifest.json`: 245 compiler inputs, 257 hashes, original HEAD
and compiler/four CPU-kernel link identities. Both execute V180 and prior V172/
V177. New tests cover render ordering and abort preservation, direct lookup even
when dependency records differ, pre-render creation and reservations, synchronous
publication surviving a later failed render, new/adopt/insert/constructor capacity
with source preservation, active stack/nesting/fault/normal-return restoration,
entity retirement during render and prepared-batch cleanup, current root
replacement, busy registry/desktop/target, closed/moved/thread/foreign identities,
slot reuse and teardown.

Runtime exposed a bug that semantic checks missed: successful publication cleared
a reservation before its defer read `reservation.store.app`. B407 captures the fix
to retain the authoritative App pointer before transfer; successful insertion and
cleanup regressions exercise it. B404/B406 record mechanical syntax/harness fixes.
Read-only review is supplementary evidence, not proof of absence of defects.

The 553-input frozen `glyph-raster-routing-20261111a` wave passed complete Windows
and portable suites in both checked and optimized modes.
All 64 tooling tests and the complete 58-fixture frozen compiler-rejection section
passed. C3 seeds synchronously on successful READY creation/insertion, an explicit
adaptation from the source's queued new-entity effect. No native windows, input,
clipboard or broad platform qualification is implied.

Background/common mutable-borrow and VisualContext breadth remain. CORE-08 stays
partial; fixed progress remains 52% overall / 58% Windows, Kit excluded and audited
API coverage unset.
