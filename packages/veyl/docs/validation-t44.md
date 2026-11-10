# T44: Named key contexts and predicate value engine

Executed focused headless checks on Windows x64, 2026-11-10.

Both `tools/check-portable.ps1` modes pass. `tools/check.ps1 -Headless` passes
offline binding/fixture identity checks, five tooling tests, checked/unchecked
native suites and three compile-fail ownership fixtures. Final native binaries
are checked. These checks do not open a window or run GPU presentation.

New portable regressions cover copied flag/value context admission, duplicate
first-declaration behavior, copied source/AST independence, Unicode names and
whitespace, non-ASCII numeric/newer-letter property anchors and Vim operator
values. Complete three-flag truth tables test Boolean precedence/grouping and
double negation. Equality distinguishes absent keys and flag-only entries.

Ancestor tests cover intervening contexts, strict distinct-node relationships,
left association/grouping, repeated context names, reset child scope and
full-stack negation during deepest-depth search. Empty stacks never match.
Nested negation over a maximum 16-context path completes with memoized queries;
the tests do not establish a general performance qualification.

Malformed syntax, UTF8, oversized words/source, excessive nesting/nodes, full
context admission and oversized paths reject. Tests corrupt token lengths, AST
edges and operation representation to exercise ordinary runtime checks before
slicing/recursion, including in unchecked builds. A 63-node flat expression
evaluates successfully. Multi-word context/equality checks cover the corrected
C3 start:length slicing bug found during implementation.

The Unicode generator now pins UnicodeData.txt and PropList.txt alongside the
existing Unicode17 data. It emits 844 alphanumeric intervals and ten whitespace
intervals, verified offline against the recorded SHA256 identities. Existing
grapheme data and all 766 conformance cases remain unchanged and pass. Data and
license references are recorded in [unicode-data.json](unicode-data.json).

This increment implements the copied value/parser/evaluator engine. Committed
tree and map integration remains T45; existing numeric contexts continue to work.
Predicate display/superset analysis, source precedence, keystroke parsing,
accessibility/IME/performance and other-platform qualification remain open.
No live behavior or full keymap compatibility is claimed by these checks.
