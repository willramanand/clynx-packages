# T48: Logical keystroke grammar and broader named input

Executed focused headless checks on Windows x64, 2026-11-10.

Both `tools/check-portable.ps1` modes pass. `tools/check.ps1 -Headless` passes
offline generated binding/fixture checks, five tooling tests, native fake input/
IME/clipboard checks, checked/unchecked C3 suites and three compile-fail ownership
fixtures. Final native binaries are checked. The demo builds with textual F5,
Ctrl+K Ctrl+R and g h registrations. No window interaction or GPU presentation
was executed for this increment.

Parser checks cover copied key/simulation bytes, all supported modifier aliases,
duplicates, explicit-OS secondary behavior, ASCII uppercase and case-insensitive
names, Unicode logical keys, modifier-only priority, literal hyphen/input-arrow
syntax and multi-scalar/hyphen simulation suffixes. Canonical single/sequence
formatting, Unicode whitespace splitting and named binding admission execute.
Unsupported logical punctuation is rejected by named conversion instead of being
assigned a US virtual key. Simulation metadata requires explicit removal before
named conversion and is never used to synthesize editor input.

The 116 typed names and all 32 modifier combinations form 3,712 conversion cases.
3,668 representable combinations round-trip through canonical Windows spelling;
44 ambiguous manually constructed Shift/Alt key combinations reject before output
mutation. OS spelling is also checked for macOS/Linux as a value policy only, not
native backend support. Source/key/input/sequence bounds, malformed UTF8, invalid
grammar, forged lengths, insufficient output and unsupported map admission fail
atomically. Sequence formatting refuses whitespace-bearing simulation text that
would split into multiple tokens.

Native pure-message tests cover every added OEM slot, numpad digits/operators,
application-menu mapping and regular versus extended Numpad Enter. Added key and
Function values participate in independent C/C3 ABI verification. Unknown raw
modifier/key fixtures were updated beyond the expanded admitted range. These are
SDK/fake packet checks, not physical-keyboard/layout execution.

Portable UI checks verify Numpad Enter activation, Function-modified edit/button
guards and the OEM native-preview admission requirement. Native DirectWrite field
tests use fake clipboard services to check Function-modified copy/cut/paste
suppression while owned Function-modified replay still inserts its literal.
Composition tests preserve preedit and focus under Function+Escape/Tab. The demo's
Escape close command now requires no modifiers. No real clipboard was read or
written, and no keyboard layout was selected or changed.

The five modifier-key identities and Function bit are parsed/portable values;
standalone modifier event transport and hardware Fn capture are not claimed for
Windows. OEM slots are not character identities; Num Lock and layout differences
remain relevant. Logical/native equivalent mapping is T49. Real OEM/numpad/dead-key/
AltGr/IME review, timer/modifier parity, broad performance/accessibility and
other-platform qualification remain open or deferred. This does not complete
the keyboard subsystem or full port.
