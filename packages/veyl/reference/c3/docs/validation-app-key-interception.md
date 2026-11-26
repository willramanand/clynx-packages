# Standalone App key callbacks and interception

V254 adds an App-only post-resolution observer and registered synchronous App
interceptors, both with explicit capture ownership and no dummy entity/store or
registration Window. T211 stays active for remaining routing-policy/API closure.
Fixed planning progress remains 60% overall / 67% Windows, Kit excluded.

Focused native checked and portable unchecked O0 suites pass standalone empty-App
registration/close cleanup, real event-Window reports, capture mutation,
self-cancellation and view expiry, callback faults, adoption and callback clone
balance. Registered interception checks cover order after propagation stop,
restored propagation and actual binding/report delivery, clean modifier release,
faulted ordinary-key evidence, recursive interception rejection before nested
callbacks, registration cutoff, Window retirement/replacement, serial exhaustion,
and owned capture disposal.

The existing consumer, typed reports, focus scopes/actions, tab groups, listener,
pending input and timeout suites execute alongside these new checks. Four new
compiler-rejection fixtures produce their intended disposable-capture admission
and read diagnostics and are registered in the canonical checker.
All 67 tooling tests pass; the API inventory check passes with 66 reviewed
mappings and semantic coverage unset.

The focused helper/manifests are `.local/check-key-interception-solo.ps1` and
`.local/key-interception-solo/`; compiler logs are `.local/app-intercept-cf/`.
The complete optimized native checked and portable unchecked entries also pass
against frozen wave `app-key-interception-20261112a` (1,080 project inputs).
Frozen files and current C3 sources match their recorded SHA-256 hashes. Both
executables retain the default 1 MiB PE stack reservation:

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `562645fad4c0371b398c16f16a9a510e469ce45ba742cfef100a7a7e92ce0b0c` |
| Portable unchecked O1 | `de5991e80573d0105cea6727cefb4094ace0fd16dbf280a07b85249565268a89` |

The behavioral references are pinned GPUI App `observe_keystrokes` and
`intercept_keystrokes`, plus Window interceptor-set dispatch, at
`f0d896f2c18a543335eb155f729d36b624695591`. Explicit capture/value scopes,
deferred post reports, finite capacities and checked recursive-interception
rejection are C3 adaptations. No broad native input, IME, accessibility or
performance qualification is implied.
