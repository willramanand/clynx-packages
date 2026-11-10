# T27 contextual command bindings

Windows host, 2026-11-09. A copied bounded key map stores exact named strokes,
context IDs, shared `gpui::action::Id` command values and repeat policy. Public
registration replaces an existing stroke/context atomically and advances a checked
revision; removal/clear follow the same rule. `ui::Action` aliases that portable
identity. Maps retain no callbacks, text slices or native state.

Element context tags publish with committed action nodes. Matching chooses the
nearest active ancestor tag before global fallback. A consumed binding cancels
held pointer/key activation; the application clears its text controller's drag
state too. Key-match handoff revalidates the tree, committed epoch, focused origin,
map revision/current command and context before producing an action route. Blur,
composition and stale layout prevent command delivery. The caller supplies current
composition eligibility to both admission and handoff.

The tree dispatcher conservatively leaves printable strokes and AltGr-like
combinations to text entry until native key/text correlation is implemented. It
admits nontext command keys and Control+Latin-letter commands. Maps can store
broader named strokes for future/custom consumers, but this increment does not
claim safe arbitrary printable-key interception, chords or a context-expression
DSL. Programmatic bound commands do not synthesize button activation counts.

Focused checks cover value-copy independence, scope precedence/fallback, exact
modifiers, replacement/no-op versions, repeat policy, removal/clear, full-capacity
replacement and failure rollback, exhausted revisions, forged map values,
committed/aborted context publication, stale frame/focus/map handoff, composition/
blur/layout gates, conservative text handling and cancellation of held activation.
A negative test incorrectly invoked a reference receiver with null; C3 checked
builds enforce that precondition before the body. The nullable tree adapter now
provides the tested explicit rejection before invoking value methods (B62).

`tools/check.ps1` passed safe/unchecked focused checks, native input, generators/
architecture and three presented GPU frames with zero reported GPU errors.
Portable safe/unchecked checks passed without native linkage. Final executables
were rebuilt safe. Live review observed Ctrl+I application command, root F5 reset,
editor F5 override, ancestor shortcut fallback while editing, ordinary typing and
undo. The review window was closed afterward.

This is an original bounded C3 design using the earlier pinned GPUI dispatch-path
reference as architectural context. It does not reproduce GPUI's complete keymap
predicate/chord/replay or action-payload APIs. Full key/text correlation, chords,
layout-specific keys and broader keyboard/IME qualification remain open.
