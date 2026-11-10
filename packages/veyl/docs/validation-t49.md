# T49 in progress: copied Windows keyboard mapper

Executed on Windows x64, 2026-11-10. This checkpoint implements the copied
snapshot/capture and pure mapping/matching seam. T49 remains active: logical
binding registration, tree pending-chord integration and layout-change retirement
have not yet been connected to this mapper.

`tools/check-portable.ps1` and its `-Unchecked` mode pass. Mapping checks execute
1,344 synthetic cases: 21 US reference punctuation/digit pairs, both spellings
and all 32 modifier combinations. They verify received-key agreement, Shift
folding, display/native metadata and preservation of unrelated modifiers. The
expanded 117 named values also execute the existing parser matrix: 3,700
successful round trips and 44 explicit unrepresentable forms.

`tools/check.ps1 -Headless` passes offline generated binding/fixture checks,
five tooling tests, native fake adapter checks, checked and unchecked C3 suites,
and all three compile-fail ownership fixtures. Final native binaries are rebuilt
with compiler safety checks enabled. Runtime validation branches also execute in
the optimized unchecked suite.

Focused cases cover copied source buffers, French-style unshifted Unicode and
shifted digits, explicit US-equivalent policy, absent character preservation,
candidate collision order, supplementary Unicode, explicit OEM/ABNT physical
bindings, and letters retaining their Shift modifier. Actual-preview character
alternatives require an unmodified target. Character-preferred and owned replay
packets bypass commands; missing preview tickets reject. These pure values do
not grant native consumption or checked action-route authority.

Private Windows capture uses one explicit HKL for all MapVirtualKeyExW and
ToUnicodeEx calls. It records an eight-character layout ID and 24 candidate
entries, each with copied plain/shifted labels and dead-key flags. Synthetic
Shift state and nonmutating translation flags avoid modifying keyboard state.
Unavailable slots remain explicit; malformed translations or layout/ID changes
during capture reject the entire result. Capture requires the existing Windows
10 version 1607 nonmutating-translation capability.

Fake-API native checks execute all candidates and verify explicit HKL, synthetic
state, flags, missing scans, ASCII folding, dead labels, surrogate-pair and
multi-scalar UTF8 conversion. Sixteen failure cases exercise unavailable or
changing layouts/IDs, malformed IDs, invalid base labels, excessive positive and
negative translation counts, malformed UTF16 and controls. Every failure
preserves caller output. No fake API reads the real keyboard.

Independent C/C3 facts cover snapshot structures, offsets and limits. Raw C3
normalization rejects malformed counts, IDs, key values before enum conversion,
flags, label lengths, UTF8, noncandidate/duplicate slots and inconsistent dead
metadata. Publication is atomic. The actual current caller-thread Windows
layout was also captured read-only as `00000409`, with 24 candidates.

No layout was installed, activated or changed; no input was injected; no clipboard
was accessed. No native window or GPU presentation was executed. Other language
layouts, physical OEM/numpad keys, AltGr, dead-key sequences, IMEs, TSF,
standalone modifiers, broad performance/accessibility and other platforms remain
unqualified or unimplemented as recorded in the inventory. Friendly layout names
and live layout-change behavior remain open. This checkpoint does not complete
the keyboard subsystem or full port.
