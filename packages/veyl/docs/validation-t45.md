# T45: Named contexts in committed shortcut dispatch

Executed focused headless checks on Windows x64, 2026-11-10.

`tools/check-portable.ps1` and its unchecked mode pass. `tools/check.ps1 -Headless`
passes offline generated binding/fixture checks, five tooling/architecture tests,
native fake input/IME/clipboard checks, checked/unchecked native C3 suites and
three compile-fail ownership fixtures. Final native binaries are checked. The
demo builds with named Editor/F5 and Demo/g h conditions alongside numeric
application commands. No live window, GPU presentation or actual IME/language
review was executed for this increment.

New map tests cover copied rule/condition independence, deepest condition and
numeric scope precedence, last-registration ties, replacement order, AST-based
removal, revision-preserving no-ops, repeat policy, full capacity and exhaustion.
Malformed predicates/paths and null scope pointers preserve prior map/output.

Tree tests execute named-only ancestry, copied frame admission, committed routing,
numeric/named delivery-domain rejection, aborted/failed frame preservation and
stale route rejection after commit. Ordinary redraws and reordered equivalent
context entries retain pending input; actual mode changes retire it even when the
condition's eligibility remains true. Disabling/removing the focused named target
and changing between numeric/named consumers also retire the prefix.

Timeout tests replay a printable literal once through common editor/history
dispatch. Invalid maps preserve both pending input and caller output. A separate
regression replaces a map with an equal-revision value whose inactive rule
differs. It now cancels by comparing the full copied map, fixing the bug that a
filtered-map-only comparison missed.

Admission tests reject null/malformed contexts, post-layout mutation and retired
frames without replacing admitted values. Invalid context-query targets preserve
caller output. Null pointer guards run before C3 reference-receiver methods,
fixing the checked-build panic found during those tests. The maximum fixture
uses 16 ancestor contexts, each with all 16 entries and 64-byte values, alongside
all 128 buffered key packets; expiration returns the full ordered replay without
large value-return stack growth. This is a bounded regression, not a performance
qualification.

Large named maps, snapshots, staging and result buffers use explicit caller/heap
storage. They retain no caller pointers, native state or disposable resources.
Assignment copies these values; it does not retain a lease. Runtime admission and
route checks remain ordinary branches in unchecked builds.

Full upstream keymap compatibility remains open: unconditional-depth behavior,
layered source metadata, no-action/targeted Unbind and exact/pending precedence
are T46. Keystroke string parsing, punctuation/numpad coverage, real dead-key/
AltGr layouts, IME/clipboard interoperability, accessibility/performance and
other-platform qualification also remain open or deferred. The user's clipboard
was untouched.
