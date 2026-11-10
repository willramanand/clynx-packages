# T18 clipboard validation

Headless Windows x64, 2026-11-09. The user's real clipboard was neither read nor
changed. No UI automation was used.

Portable model tests inject a fake service: exact multibyte selection copying,
cut and undo, failed-copy preserving text/history, failed-read preservation,
strict single-line paste, service thread validation and empty-selection no-op.
The editable-field test verifies active Ctrl+C routing and inactive shortcuts
never invoking the service.

Windows adapter tests replace every clipboard/global-memory operation with a
fake OS table; only the system's value-only Unicode conversion functions are
used. They verify one successful ownership transfer, borrowed read not freeing
system memory, balanced clipboard/lock scopes for missing-window/open/allocation/
lock/empty/set/conversion failures, unchanged output on read/conversion failure,
and rejection of malformed/unterminated UTF16. Eight independent SDK facts check
constants and native widths.

`tools/check.ps1 -Headless` passed with compiler checks enabled and disabled,
including fake-service/fake-OS clipboard checks, eight SDK clipboard facts,
50 input ABI/constant facts, generated-source checks, five tooling/architecture
checks and all compile-fail fixtures. Portable checks passed in both safety modes;
final application/check executables were rebuilt with compiler checks enabled.
Real clipboard copy/cut/paste, interoperability, live keyboard review, IME and
broader platform/performance qualification remain pending or unimplemented.
