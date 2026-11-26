# Emoji paint and global action integration validation

T244/V287 and T245/V288 have focused optimized native/portable execution.
Combined frozen wave `emoji-global-actions-20261112b` contains 1,166 inputs;
manifest SHA256 is
`828b39ed414beeec0c0ccab58857202e72e73934fea3529adebc04000b9ec960`.
It preserves A's membership and every other captured byte, correcting only the
new A8-only GPU probe's optional image input. All B snapshot/current hashes
match at publication. Complete optimized Windows checked and portable unchecked
suites pass. Both optimized GPU modes pass 40 frames / 819,200 channel comparisons
each, zero mismatches, maximum ideal error 1/255 and 767 unequal RGB texels.
The four new actual no-COLR emoji cases pass alongside the prior 36-frame oracle.
All frozen snapshots and staged source bytes match (standard newline normalization
only); subsequent T246 worktree changes are excluded. See
[binary/log/input identities](emoji-actions-results.json).

Focused emoji checks pass portable O0/O1 checked, native O0/O1 checked and native
O1 unchecked; the existing subpixel/styled focused entry also passes O1 checked.
These cover actual DirectWrite NOCOLOR, copied plain/styled policy, phase-zero
origins, foreground-independent black/opacity, COLR planes, source retirement,
clipped/unused validation and atomic failures. The new GPU oracle adds four
independent phase-zero mask comparisons without changing tolerances.

Focused global-action checks pass portable O0/O1 checked and native O1 checked.
They cover newest-first ordering, Element suppression, candidate/raw fallback,
accepted command/report/Host acknowledgement, cancellation/re-registration,
faults, retirement, reentry, stale views/controls and explicit owned capture
cleanup. App remains within the compiler's 64KiB automatic-object limit; no
stack enlargement or mass fixture heap conversion was used.

All three new disposable capture copy/read/set fixtures reject at their intended
diagnostics from the canonical table. The table now contains 117 fixtures; the
previous 114 passed at `4be43fe`, and are not claimed rerun for this slice.
Prior 72-test tooling evidence is scoped to that preceding milestone. The new
focused native runner executed real tests; it accepts explicit test/testing
dependencies and reports focused scope separately from complete qualification.

No shown windows, native compositor, live IME/accessibility, measured idle
CPU/memory, non-Windows or release qualification is implied. Planning remains
61% overall / 68% Windows; Kit excluded and global API coverage unset.
