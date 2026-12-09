# Stopped key capture evidence

T218 / V261 / B541 / B544 / B545 corrects stopped interception in the scoped
Window key consumer. The initial focused portable checked regression fails on
capture restoration against the old consumer; after restoring that route, the
pending-prefix case exposes unconditional cancellation in ordinary defaults.
The implementation preserves pending input on this private completion path.

Pinned references at `f0d896f2c18a543335eb155f729d36b624695591`:

- `crates/gpui/src/window.rs`: `dispatch_key_event`, `finish_dispatch_key_event`,
  `dispatch_key_down_up_event`, `on_key_event` and modifier finish guards.
  Git blob `28752574dc8450390fb072f3abf3bbdfe1ebc7bb`.
- `crates/gpui/src/elements/div.rs`: `paint_keyboard_listeners`, phase-filtered
  capture/bubble wrappers and focused keyboard-click registration order.
  Git blob `ce038047780c04b7888cb64ce305557f0ec6244c`.

Executed focused portable checked O0 checks include registered and lexical
stops, first-capture restoration, bypassed bindings, real Space default arming
and release, report delivery without a binding, bubble-only/wrong-type wrapper
gates, down-before-up paint order, descendant capture through nodes without key
wrappers, focused click precedence, stopped modifier finish, callback-fault
cleanup/recovery and retained prefix completion. Existing interception,
consumer, observation, focus, listener, pending and chord suites run alongside.

Complete Windows checked and portable unchecked O1 entries pass against immutable
wave `key-stop-20261112a` (1,089 project inputs). Every frozen and current project
input SHA-256 matches. Both binaries retain the default 1 MiB PE stack reserve.
All 67 tooling tests pass; the API inventory check passes with 76 reviewed
mappings and semantic coverage unset.

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `53bd0db41a15f2911b7386bf427cb3b4b7bf025ed50118951632bb97b2ebf155` |
| Portable unchecked O1 | `11381442822a5ff6264ab2e4b5c1e7567075491594f75d4b3fa25ec1da41daf6` |

Local logs: `.local/key-stop-red.log`, `.local/key-stop-green.log`,
`.local/key-stop-runtime.log`, `.local/key-stop-portable.log` and
`.local/key-stop-tools.log`. An intermediate live O1 focused compile was rejected
by its input-drift guard after formatting; it is excluded from passing evidence.
The frozen complete entries are final evidence.
No visible window, native key injection, IME, accessibility or performance
qualification is performed. The consumer remains opt-in; Host native key
acknowledgement and broader T211 API integration remain open.
