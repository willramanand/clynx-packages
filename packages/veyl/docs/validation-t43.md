# T43: Printable shortcut admission and literal replay

Executed focused headless checks on Windows x64, 2026-11-10. Implementation is
ready for live integration review; this task remains open for that evidence.

`tools/check-portable.ps1` and its `-Unchecked` mode pass with the test-only
platform backend. `tools/check.ps1 -Headless` builds the native demo and runs the
checked/unchecked native suites, five tooling/architecture tests, pinned binding
and fixture checks, and three compile-fail ownership fixtures. Final native
binaries are checked. No interactive window or GPU smoke was run for T43.

New portable tests verify per-stroke preview evidence, matched literal suppression,
missing-proof route rejection, fresh repeatable printable commands, timeout and
mismatch down/up replay, native-pass text ordering, copied multi-scalar Unicode
suffixes after an ambiguous fallback, repeat text and one-step undo. Text,
character-preferred input and composition start resolve admitted literals before
their original event is retried. Composition captures the resulting buffer, and
its undo preserves the preceding literal edit. A changed map cannot turn a
character-preferred key into a fresh command.

The transport checks fill all 128 buffered packets with 256-byte owned previews,
mutate original source bytes, and verify ordered copied replay. Null output and
queue overflow preserve caller output and admitted pending data. Results use a
caller-owned buffer, and resolution stages large values on the heap. This fixes
the stack overflow found when preview text enlarged value-return results.
Replayed events have no native decision ticket and cannot rematch shortcuts.

Default editor tests keep previews as metadata and give each owned replay literal
one history edit. Native DirectWrite field/controller checks verify Unicode replay
and undo, bypass of clipboard interpretation for owned replay, and bypass of
copy/cut/paste for character-preferred input. All clipboard checks use fake
services; the user's clipboard was untouched. Portable checks also prevent
character-preferred input from invoking select-all or arming Space activation.

The demo builds with g h bound to Swap and an unmatched g retained for timed
literal replay. Between replay and an original composition-start event, it defers
native text-input settings so an intermediate composing=false update cannot
cancel the new native composition. Live execution of this ordering, actual IME,
dead-key/AltGr layouts, GPU presentation of this increment, clipboard
interoperability, accessibility/performance and other-platform qualification
remain unverified or deferred. Synthetic composition tests are not language or
IME qualification.

The legacy exact command consumer remains conservative. Context predicates,
keybinding string parsing, source/disabled precedence, punctuation/numpad mapping
and full upstream keymap compatibility remain separate work. This increment
does not complete the text subsystem or full port.
