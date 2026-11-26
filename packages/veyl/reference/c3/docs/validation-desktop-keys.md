# Desktop key consumer evidence

T219 / V262 adds actual Host-to-Window key consumption and native acknowledgement.
Production Host polling and the production consumer execute against a fake
private driver; no visible window or native key injection is used.

Focused portable checked O0 checks pass actual binding consumption and App
reports, unbound raw propagation, matching/foreign/duplicate tickets, saved false
acknowledgement retry, override rejection, callback replay fencing, pre-admission
invalid-map correction, callback faults, simultaneous callback/send failures,
Host/Window scope recovery, ticket-free key-up, named pending/expiry, numeric
expiry guards and native acknowledgement before requested retirement.

The first fault regression exposed that lexical macro returns bypassed the
normal optional-result branch. Deferred conservative acknowledgement now runs
after consumer cleanup and before Window retirement, preserving the original
callback fault and a retryable native decision if sending also fails. Fixture
corrections retained explicit target release, actual child focus and monotonic
expiry clocks; production ownership/route/clock guards rejected those mistakes.

Complete Windows checked and portable unchecked O1 suites pass against immutable
wave `desktop-keys-20261112a` (1,091 project inputs). All current and frozen
project SHA-256 hashes match; both executables retain the default 1 MiB PE
stack reserve. All 67 tooling tests pass; the API inventory check retains 76
reviewed mappings with semantic coverage unset.

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `ef4d59731c6dc9655db6c8e45a9f2a400620d642b4cfa580666d299bd7606dcd` |
| Portable unchecked O1 | `5e3506e59b5ec780ed76348cbe9ff2d52554af0767c7718ead1d8406130e5e3b` |

Local logs: `.local/desktop-keys-draft.log`, `.local/desktop-keys-runtime.log`,
`.local/desktop-keys-portable.log` and `.local/desktop-keys-tools.log`.
 Scoped C3 failure
and explicit-clock policy are adaptations over the pinned GPUI Window consumer;
this is not a global API parity or release-readiness claim. No broad native input,
IME, accessibility, multi-monitor or performance qualification is implied.
