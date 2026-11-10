# T49: copied Windows keyboard mapper and logical shortcut dispatch

Executed headlessly on Windows x64, 2026-11-10. The first checkpoint
`f3dc28f` implements copied snapshot/capture and pure mapping/matching. The
following integration adds logical registration, tree pending chords and checked
layout-change retirement. No live layout switching or GPU review is claimed.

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

## Logical registration and dispatch integration

Named maps copy original logical keys and an explicit current-layout or US
reference policy. Keyboard snapshots and enabled state participate in full map
equality; successful updates version atomically, while failed capture can suspend
logical matching without deleting registrations. Successful refresh re-enables
them. Legacy typed named bindings retain explicit named semantics. Static full
pattern controls compare normalized logical keys within that logical domain;
legacy physical sequence identity remains its own explicit domain. Runtime exact
candidate ordering still includes every matching registration.

The resolver retains actual physical strokes plus each copied preview and ticket,
including fallback command evidence. Tree admission still requires per-stroke
native proof for printable input. Ordered candidates and route revalidation use
the original actual-character evidence. Unhandled down/up/repeat packets replay
through the existing editor as owned input, without another native translation or
command match. Large resolver copies now stage on the heap.

Tree deliveries receive a checked generation and private full compact-map
snapshot. Named deliveries additionally capture the full original named map. Both
route paths reject changed layout labels even when revision and action values
are deliberately held equal in tests. A new delivery retires earlier delivery
generation authority; copied tokens do not grant exclusivity or implicit lifetime
management.

Focused integration cases execute French shifted digits, explicit US aliases,
Unicode actual-character alternatives without native named slots, normalized
no-action controls, restored pending registrations, source/context candidate
ordering, two- and four-stroke completion, timeout fallback, copied evidence,
forged evidence, mismatch retry, ordered literal default replay, action labels,
raw logical inspection, normalized pending completion inspection and mapped base
label/Shift display values. Maximum 64-rule/four-stroke maps execute, with atomic
capacity failure. Suspension and same-revision snapshot changes retire pending
input; resumption retains registrations. Legacy exact consumers now also reject
owned replay.

Windows WM_INPUTLANGCHANGE produces a distinct copied KEYBOARD_LAYOUT event,
leaving dead-key TEXT_BOUNDARY separate. The typed event/ABI normalization checks
execute. Tree dispatch cancels pending/held activation, and the DirectWrite field
regression cancels provisional composition while preserving committed text and
rejecting late results. Native window notification handling itself is compiled,
not exercised through a real window in this headless run. The demo refreshes its
snapshot on layout/focus notification, suspends logical bindings if capture fails,
and includes logical g h and explicit-US ctrl-@ registrations. It builds; its live
behavior remains unreviewed.

Friendly layout names, IME profile notifications through TSF, actual layout
switching and language/keyboard coverage remain open. Windows may change an IME
profile without WM_INPUTLANGCHANGE; this implementation does not claim complete
profile tracking. Core/Kit/other-platform completion is unaffected by this scoped
keyboard milestone.
