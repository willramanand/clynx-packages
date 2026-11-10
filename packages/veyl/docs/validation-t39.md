# T39: copied key sequences and portable resolver

Executed on Windows x64, 2026-11-09.

Focused checked/unchecked shared tests cover copied sequence registration,
replacement/removal, exact versus prefix lookup, independent resolver copies,
nearest-scope prefix ownership and prevention of ancestor/global completion of
a local pending chord. Existing single-key bindings and tree routes keep passing.

Independent scenario checks cover ambiguous exact actions waiting until deadline,
the longest exact fallback, a complete four-key chord suppressing shorter actions,
ordered unmatched suffix replay, no-fallback replay before a fresh command and
an input arriving exactly at expiry. Expiry is one-shot per resolver value.
Repeat cannot progress pending input or extend its deadline; explicit repeatable
single-key commands and unmatched repeat metadata are preserved.

Pending map comparison checks exact used entries as well as revision, including
a same-revision changed copy. Map/context replacement and explicit cancellation
discard stale prefixes. Replacement at an expired deadline cancels before old
fallback dispatch. Invalid/forged counts, absent pending scope, invalid input/map/
contexts, backward clock and deadline overflow reject without state publication.

`tools/check.ps1 -Headless` runs generated-file identity, five tooling tests,
native decoder/ABI checks, checked/unchecked suites and compile-fail fixtures.
The increment changes shared shortcut values only; live chord input and GPU/native
window smoke are not claimed for it. Final Windows binaries are checked.

Tree focus/blur/composition lifecycle, native timed polling, key/text correlation,
safe native replay and demo adoption remain. This is not full upstream keymap
compatibility: context predicates, binding-source precedence, disabled bindings,
string parsing and broader keyboard layouts remain. Broad performance/platform,
IME and accessibility qualification is deferred.
