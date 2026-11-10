# T47: Binding inspection and structural context coverage

Executed focused headless checks on Windows x64, 2026-11-10.

`tools/check-portable.ps1` passes in checked and unchecked modes.
`tools/check.ps1 -Headless` passes offline generated binding/fixture checks, five
tooling tests, native fake input/IME/clipboard checks, checked/unchecked C3 suites
and three compile-fail ownership fixtures. Final native binaries are checked.
No live interaction or GPU presentation was executed for this increment.

Coverage tests exercise equal expressions, conjunction members, disjunctions,
descendant children, equality/negation subtrees, and deliberate limits of the
pinned structural heuristic. It is not reported as a complete Boolean solver.
Null/cyclic operands reject before recursion. Maximum shared AST subtrees test
memoized matching and nonmatching coverage without exponential expansion; this is
a bounded regression, not broad performance qualification.

Inspection tests distinguish static visibility from active context and runtime
source suppression. Narrow targeted controls retain broader stored bindings;
broader controls hide narrower stored bindings; numeric tags do not acquire
unproven named-context coverage. Raw exact queries include controls in reverse
registration order. Current action labels exclude shadowed and inactive original
registrations, including an inactive same-action/key sibling. Returned predicate
bytes remain copied after source-map mutation.

Possible-next queries preserve runtime alternatives, exclude disabled full
sequences and controls, and sort by depth/reverse registration. Strict extension
and empty-prefix behavior are checked. Full-sequence completion visibility is
distinct from shorter-prefix timing reachability, matching the selected upstream
query semantics.

Full capacity tests return all 64 entries, verify static/precedence order and
highest display selection, and preserve output when no highest binding exists.
Malformed/oversized prefixes, invalid actions, null scopes/output and forged map
data reject without replacing prior caller output. Large lists use heap staging
and explicit caller-owned storage rather than value-return copies.

Committed tree tests compare root/editor focus queries, inspect alternatives
while a chord is pending without changing its wait, and execute a completion
whose routed action agrees with the reported first candidate. Active frames
cannot expose staged inspection or replace caller output. Query results are
informational copied values; dispatch still requires a current checked route.

The original registration's activity requirement is an explicit C3 label-query
contract; no line-for-line upstream API equivalence is claimed. Keystroke parsing,
punctuation/numpad coverage, native layout equivalents, timer pause/modifier
behavior, real dead-key/AltGr/IME language review, clipboard interoperability,
accessibility/performance and other-platform qualification remain open or
deferred. Clipboard checks remain fake-only; the user's clipboard was untouched.
