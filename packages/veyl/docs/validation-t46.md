# T46: Layered runtime keymap precedence and unhandled input

Executed focused headless checks on Windows x64, 2026-11-10.

Both `tools/check-portable.ps1` safety modes pass. `tools/check.ps1 -Headless`
passes generated binding/fixture identity checks, five tooling tests, native fake
input/IME/clipboard checks, checked/unchecked C3 suites and three compile-fail
ownership fixtures. Final native binaries are checked. The demo compiles with
layered Editor/F5 registration and ordered candidate/default replay handling.
No live window interaction or GPU presentation was executed for T46.

New tests retain all ordered exact candidates, sort by depth/registration, and
place unconditional rules at the deepest scope. They cover all sixteen pairings
of four action/control source priorities, shallower controls, maximum source
index, inactive controls, ordinary source-independent registration order,
suppressed weaker targeted unbinds and action-specific unbinds with different
predicate shapes.

Pending tests distinguish registration precedence from exact depth: later longer
bindings remain pending beside deeper exact bindings; later exact bindings
suppress older longer bindings at either ancestor/descendant depth. Full-sequence
no-action/targeted-unbind removal and subsequent restoration are checked. An
ordered resolver/tree chord can start beside a deeper exact command and finish
at an ancestor. Timeout still returns its original exact fallback. A forged
fallback context is rejected against the captured candidate.

Candidate route tests cover an unhandled first action, explicit alternative
selection, cursor exhaustion, stale frames/map revisions, forged indices and
missing copied sequences. Disabled printable bindings pass the original native
key and leave its preview as metadata. A synthetic passed text event then inserts
exactly once; this does not execute a real keyboard layout.

Review found that matched command input had been discarded before candidate
handling was known. Copied unhandled-input buffers now preserve a single key,
complete printable chord and timed down/up fallback for ordinary replay if no
action handles them. Replayed values contain no native ticket. One regression
fills all 128 pending packets then completes a chord, verifying all 129 owned
default packets fit without stack value-return growth. The caller must discard
this buffer after a handled command, or drain it once after candidate exhaustion;
copying a result does not provide exclusive exactly-once authority.

Capacity/revision tests retain all 64 duplicate ordered registrations, reject a
65th atomically, remove/re-add the highest-priority entry, and reject malformed
control/action shapes and unknown rule kinds without replacing output. Existing
legacy map, conditional frame, ownership, literal replay and IME model regressions
continue to pass in both safety modes. Clipboard checks remain fake-only; the
user's clipboard was untouched.

This is selected runtime keymap behavior, not the complete upstream module.
Inspection/context-superset APIs remain T47. Keystroke parsing, punctuation/numpad
coverage, layout equivalents, timer pause/modifier behavior, real dead-key/AltGr
and IME language testing, accessibility/performance and other-platform
qualification remain open or deferred. Earlier live/GPU results do not qualify
this increment.
