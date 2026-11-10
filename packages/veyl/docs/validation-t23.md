# T23 native IME focus/candidate integration

Windows host, 2026-11-09. A typed text-input settings value carries the focused
field's exact keyed identity, a clipped client caret rectangle and composition
state. The renderer validates its owner/thread and forwards values through the
private selected window adapter. Native handles and IMM structures stay private.
Settings use committed text/selection/scroll geometry; aborted frames cannot
replace the candidate anchor. An unfocused window or absent visible caret returns
the disabled zero-target value.

Windows cancels composition before reassociating a changed/disabled target and
blocks reentrant composition starts during cancellation. It restores the window's
default context for enabled text input, disables association elsewhere and places
the first candidate list using a rounded CFS_EXCLUDE caret region. Association
failures can retry on a subsequent settings call. Missing context or candidate
support returns unavailable while ordinary keyboard editing continues.

Fake-IMM checks cover cancellation, enable/disable flags, candidate exclusion
rounding, acquisition/release balance on success and every failure, unavailable
context, failed association and nonfinite/out-of-range rejection before native
conversion. Shared typed-value checks cover malformed/disabled target settings.
Field checks cover exact identity, provisional clipping, blur disable and aborted
anchor preservation. Native/C3 input/settings ABI comparisons now cover 64 facts.

`tools/check.ps1` passed safe/unchecked focused checks, native message-loop tests,
offline generation/architecture checks and three GPU-presented frames with zero
reported GPU errors. Portable safe and unchecked checks passed without native
linkage. Final executables were rebuilt with safety enabled. A live app review
then exercised field focus, physical-key insertion, Tab/Shift+Tab transitions and
undo while the settings/association adapter ran; the review window closed normally.
That review does not establish actual candidate availability or language behavior.

Real language-specific composition/candidate interaction, multiple
candidate lists, clause attributes, TSF/reconversion, high-DPI behavior,
accessibility and broad IME/platform/performance qualification remain open.

References: [candidate positioning](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immsetcandidatewindow),
[exclusion coordinates](https://learn.microsoft.com/en-us/windows/win32/api/imm/ns-imm-candidateform),
[default association](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immassociatecontextex),
[composition cancellation](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immnotifyime).
