# Ordered resolved keymap consumption

V256 / B533 fixes the numeric consumer accepting only its first match when
passed an ordered `Keymap` produced by `NamedKeymap.resolve`. The regression
fails before the fix: propagating Action 2 falls through to raw input instead of
trying Action 1. It passes after collecting candidates with the captured origin,
original key evidence and repeat policy. A second case propagates every action
and checks exactly one original-input replay with no fabricated consumption.

The test is `v256_resolved_numeric_candidates` in `tests/unit/key_consumer.c3`.
Legacy unordered maps retain their single-match behavior. Candidate actions use
the existing checked route and completion machinery; no public handled setter,
raw platform ABI or implicit owner transfer is added.

Focused checks use `.local/check-key-interception-solo.ps1`; current native and
portable optimized evidence is recorded with source/native dependency hashes
and binary hashes in `.local/key-interception-solo/*/inputs.json`. Both entries
pass and retain the default 1 MiB stack reservation.

| Entry | C3 inputs | SHA-256 |
|---|---|---|
| native-checked O1 | 563 | `90835c30180c69b335ccc399228987476278b1a846c612bcbb63ebd9b0469a0c` |
| portable-unchecked O1 | 712 | `5461e7a06de0eac22b5f800ff57849866e7a5d3e92b829ccde44b143bbe54328` |

The complete entries previously passed for the captured-route milestone; this
follow-up runs the affected consumer/report/interception/focus/listener/pending
and timeout suites. These are headless tests, with no broad IME, desktop,
accessibility or performance qualification claim.

Concrete remaining key-listener parity review: pinned Window dispatch has a
separate bubbling modifiers-changed listener pass, while current
`input::listeners::Kind` exposes key down/up only. Interceptor-stop capture
behavior also needs an explicit source-policy review before T211 closes.
Native key-ticket/live review remains T43. Overall planning stays 60%; Windows
stays 67%; audited API coverage remains unset.
