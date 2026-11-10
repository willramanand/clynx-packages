# T15 text-input validation

Headless work on Windows x64, 2026-11-09. No mouse/keyboard automation used.

The native value-only decoder check passed for ordinary units, surrogate pairs,
malformed replacement, explicit reset boundaries and UTF32 scalar validation.
The live-window message-pump regression was extended for `WM_CHAR`, supplementary
scalars, `WM_UNICHAR` and focus-reset behavior, and compiled with warnings as errors.
It has not been executed since the user reserved the computer.

Portable checks cover scalar UTF8 encoding, invalid/undersized output rejection,
explicit inactive dispatch, insertion through history, complete scalar deletion,
mapped Ctrl+A/Z/Shift+Z, selection extension, malformed event rejection and
text/navigation not activating ordinary buttons. Native normalization checks
include text/edit-key order and surrogate rejection. Forty-seven C/C3 facts check
the expanded packet/batch/constants.

`tools/check.ps1 -Headless` passed safe/unchecked regressions, all compile-fail
fixtures, generated-source/ABI checks and tooling/architecture checks. The portable
checks passed in both compiler safety modes. Final executables were rebuilt with
compiler checks enabled. No live-window check or GPU smoke ran during this increment.
Native live input, text-field widget/caret/selection rendering, clipboard, IME,
grapheme/bidi behavior and visual qualification remain pending or unimplemented.
