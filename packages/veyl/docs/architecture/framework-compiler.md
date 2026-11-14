# Framework compiler — FW-C implementation record

Spec: [framework-language.md](framework-language.md) (APPROVED; grammar, caps, steps). This doc records how each FW-C
step was built, choices the spec left open, and deviations. Layer rules: modules under `fw::` only (R1); the compiler
imports no engine module (D22); std only (stdx allowed, unused so far).

## Implementation notes — FW-C1 (lexer + parser)

### File map
- `framework/compiler/lang/diag.c3` — `DiagCode` registry (code, message), caps constants, `Diags` (bounded list,
  `UI1999`), `Diags.render` (one line per diagnostic, `UIxxxx L:C-L:C [warning: ]message[: note][ (related …)]`).
  Warnings (`Diags.add_warning`) count toward the cap like errors.
- `framework/compiler/lang/source_map.c3` — line starts; offset → 1-based line + byte column (UTF-16 = LSP layer).
- `framework/compiler/lang/ast.c3` — flat `Node` array (kind, flags, byte range, first/last/next child links, name
  spans into source, decoded text spans into one `strings` arena), `fix_extents`, stable `dump`.
- `framework/compiler/lang/lexer.c3` — code-mode tokens (decls, expressions, handlers). Never reports: bad tokens
  carry their code, reported only when consumed (U2 re-reads a lookahead string as the closing quote).
- `framework/compiler/lang/parser.c3` — entry `parse(source, ast, diags)`, declarations, expressions, statements.
- `framework/compiler/lang/markup.c3` — byte-wise template scanner, elements, attributes, interpolation, `<style>`
  capture, whitespace normalization (extra file vs spec map: keeps parser.c3 reviewable).
- Tests: `tests/framework/compiler/main.c3`, `tests/framework/compiler/parse/{parse_checks.c3,*.uix,*.ast}`.
- Runner: `tools/check-framework.ps1` (`-Fast` → `-O0`, else `-O1`; `--safe=yes` unless `-Unchecked`; `-Update`
  rewrites goldens), called by `tools/check-portable.ps1` after the engine suite (not for `-Entry` / `-Wave`), followed
  by `tools/check-framework-bundle.ps1` (target `frameworkTargets.bundle-checks`).
  Target = `config/targets.json` `frameworkTargets.compiler-checks`; R9 (`tools/check-layers.py`) keeps engine targets
  free of framework paths and framework targets free of engine paths.

### Ownership
`Ast` owns `nodes` + `strings` and borrows `source` (caller keeps it alive until `Ast.free`). `Diags` owns its list;
notes are static strings. No node holds a pointer; children are indices. Release = `Ast.free` + `Diags.free`. Runtime
lifetime/bounds checks stay on in optimized check builds (`--safe=yes`). No memory-safety claim beyond that.

### Parse model
- Header: code lexer with `stop_at_nl` — a newline at group depth 0 ends a declaration. A token on the next line is
  never consumed by a declaration (`nl_stop`: `accept`, names, types, primaries, unary operands, member names and
  keyword words via `tok_is` such as `default` / `queue` / `as`); a missing piece is reported at the end of the
  previous token.
  Recovery = resync to the next line (`UI1021` for trailing junk).
- First non-declaration token starts the template (so `@unknown …` in the header is template interpolation).
- Template: byte scanner; code regions (`@(…)`, `@if (…)`, directive values, handlers) hand the code lexer an exact
  byte position. U2: inside an attribute value a `"` in operand position starts a nested string literal; in operator /
  statement-end position at paren depth 0 it is the closing quote.
- `@if … else if … else`: one `if` node, children = (cond, block) pairs + optional else block (flat, no recursion).
- Whitespace (spec Text bullet): runs → one space while scanning; whitespace-only text dropped unless between two
  interpolations; first/last template child trimmed. A text run split only by an `@* *@` comment or a recovered
  error continues the previous TEXT node (whitespace on both sides collapses to one space). CRLF inside a static
  attribute value is stored as LF.
- Recovery: declarations → next line; record fields → `;`/`}`; statements → `;`/`}`/closing quote; elements →
  a mismatched close tag is left for the matching ancestor (`UI1022` per unclosed element, related = open tag);
  `class:`/`style:`/`on:`/`@bind:` with a missing name skip their `="…"` value.
- Every node range covers its children (`fix_extents` after parse; recovery and fatal stops close nodes early).
  Diagnostic ranges are clamped to the source.

### Caps (trust boundary)
Spec = framework-language.md §Security review point, §Expression language, §Reactivity handlers bullet.

| Cap | Limit | Code | Where | Spec |
|---|---|---|---|---|
| File size | 4 MiB | UI1901 fatal | `parse()` before any scan | §Security |
| Tokens | 1,000,000 | UI1902 fatal | `count()`: every code token + markup item (tag, attr, text, `/>`, close tag, `@` item) | §Security |
| Template depth | 64 | UI1903 fatal | elements + `@if`/`@foreach` blocks, checked before open | §Security |
| Expression depth | 64 | UI1904 fatal | recursion counter (`enter`) **and** node height (`finish`); parens, unary, chains count | §Security |
| Attributes / element | 256 | UI1905 fatal | `element()` | §Security |
| String length | 64 KiB | UI1906 | decoded string literals, static attr values, interpolation text segments (run dropped) | §Expression literals |
| Handler statements | 32 | UI1907 (once) | per handler, nested included | §Reactivity handlers |
| Handler nesting | 4 | UI1908 | `stmt_block`, deeper block skipped iteratively | §Reactivity handlers |
| Format width | 64 | UI1909 | `0Nd` / `.Nf` / `.N%` | §Expression interpolation, §Security |
| Name length | 255 bytes | UI1910 | identifiers, qnames, tags, attr names, units | **impl choice** (spec silent) |
| Diagnostics | 100 | UI1999 then stop | `Diags.add` / `add_warning` (warnings count); `Diags.limit` = MAX_DIAGS, tests lower it | §Type checking |
| AST walk depth | 256 | (none; structural) | `fix_extents`, `dump` stop below it | **impl choice**: bound = template 64 × 2 + attr + handler 4 × 2 + expr 64 |

Not FW-C1 (later steps): import depth 32, file count 4096, token JSON / manifest caps (step 6), import path rules.
Resource caps are fatal (parse stops; partial AST kept); syntax errors are not. Text runs are bounded by file size only.

### Deviations / open calls taken
- TAG / attribute names accept `[A-Za-z_][A-Za-z0-9_-]*` (TAG also `.` for qualified component tags); spec lexical
  says kebab `[a-z][a-z0-9-]*` → casing/charset enforcement left to the template checker (FW-C3), parser stays lenient.
- A template line starting with `//` right after the header is read as a header comment (the code lexer owns trivia up
  to the first template token). Inside the template proper `//` is literal text, per spec.
- Columns are UTF-8 byte columns (LSP converts).
- Integer literals out of i64 range → UI1014 at parse time (value 0 kept). Float text kept verbatim for FW-C2.
- `&` not followed by a `;`-terminated name within 12 bytes = literal `&` (`a & b`); unknown `&name;` = UI1015.
- Bare `on:click="name"` = `emit name` (flag `bare`), per grammar `| ID`.
- Language version: `@ui 1[.MINOR]`; major ≠ 1 → UI1002. UTF-8 validated up front (overlong, surrogate, truncated →
  UI1003 fatal); a leading BOM is skipped.
- Leniencies kept (later checker steps may tighten): last record field may omit its `;` before `}`; comments and
  blank lines are allowed before `@ui`; `<style/>` (self-closed) is an ordinary element, not a style block.
- A top-level template line starting with `@word` within edit distance 2 of a declaration keyword (`@componnet`, or
  `@state` after markup) gets warning UI1031 and is parsed as an interpolation. Loose tag-name checking (casing,
  charset, unknown tags) is carried to FW-C3.
- Unterminated string inside a directive / handler value: the code lexer already ends the literal at the newline
  (UI1011); no extra close-at-newline rule added (review nit 11 judged not needed).

### Security review (FW-C1)
Input = untrusted workspace bytes. Design goals (fuzzed under --safe=yes, not proven): never trap, never read out of bounds, bounded memory/time/recursion,
bounded output.

| Threat | Mitigation | Test (tests/framework/compiler/parse/parse_checks.c3) |
|---|---|---|
| Huge file → memory/time | 4 MiB cap before scanning | `caps` file size ±1 |
| Token flood | 1M token cap, counted on consume | `caps` tokens ±1 (exact accounting probe) |
| Deep nesting → stack overflow | template 64, expr 64 (counter + height), handler nesting 4 (iterative skip), AST walks capped 256 | `caps` template (elements, blocks), expr (parens, unary, left chain, `??`, member, template path), nesting ±1; `deep_nesting`: 500k `(`, 500k `!`, 500k template `-`, 100k nested `if (c) {` |
| Wide nodes | 256 attrs | `caps` attributes ±1 |
| Long strings / names | 64 KiB decoded, 255-byte names | `caps` string literal, attr value (entity-decoded), name ±1 |
| Diagnostic flood | 100 + UI1999, then stop; every caller checks `fatal` after a diagnostic before scanning on (`text_run` / `path_interp` also refuse to start at a stop) | `diag_cap` (100 → no UI1999; 150 errors / 150 warnings → 100 + one UI1999; cap hit by the stray-declaration warning and by a stray `<`); `corpus_fuzz` low-cap sweep: every prefix at caps 0/1/2/5 and every mutation at one of them, so each diagnostic site is also tested as the one that stops |
| Malformed UTF-8 | validated first, fatal UI1003 | `unit_cases` invalid / overlong / surrogate / truncated |
| Out-of-range index | every byte read via `byte()`/`peek()` or after `< len`; diag ranges clamped; node/name/text spans checked | `corpus_fuzz`: every prefix of 7 corpora + 13 byte mutations at every offset; invariants: node + name + text spans in bounds, links valid, children inside parent, height ≤ 64, ≤ 101 diags, render runs |
| Integer overflow | i64 literal parse checked; format width digits capped | `unit_cases` integer max / overflow; `caps` format width |
| Code execution / network | none: parser only builds an AST | n/a |

Guards shown failing: each mitigation was weakened in a scratch copy of `framework/compiler/lang/` (one `sed` per
guard: cap comparison raised by one, check removed) and the check binary rebuilt against it; every run went red
with the named test:

| Guard weakened | Red test |
|---|---|
| file size `> MAX + 1` | file size: limit+1 must report UI1901 |
| tokens `> MAX + 1` | tokens: limit+1 must report UI1902 |
| name `> MAX + 1` | name length: limit+1 must report UI1910 |
| expr depth (counter + height) `+ 1` | expression depth (parens): limit+1 must report UI1904 |
| string `> MAX + 1` | string literal length + attribute value length |
| handler statements `+ 1` | handler statements: limit+1 must report UI1907 |
| handler nesting `+ 1` | handler nesting: limit+1 must report UI1908 |
| format width `+ 1` | format width: limit+1 must report UI1909 |
| template depth (both sites) `+ 1` | template depth (elements) + (blocks) |
| attributes `+ 1` | attributes: limit+1 must report UI1905 |
| diag cap `+ 1` | 150 errors → 100 + UI1999; mutation invariants (diag count) |
| `fatal` checks after the cap-stop sites removed (markup.c3 at 774a415) | low-cap sweep panics (index past source end) |
| UTF-8 validation removed | invalid / overlong UTF-8 rejected |
| diag range clamp removed | syntax_edges prefix invariants (diag range) |
| `fix_extents` removed | recovery goldens differ (child ranges) |
| header line-resync guard removed | recovery_decls golden differs |
| `enter()` depth check removed | `deep_nesting` crashes (stack overflow; height check alone cannot stop recursion) |
| handler nesting check removed | handler nesting: limit+1 must report UI1908 |
| `nl_stop` removed from unary / member name / `tok_is` | unary operand / field name / slot default on next line |
| CRLF drop in static attr removed | crlf golden differs (CR kept in value) |
| comment text merge removed | recovery_template golden + text split by a comment |
| stray-declaration warning removed | misspelled / late declaration warns |

### Verification (FW-C1)
- `tools/check-framework.ps1 -Fast` (-O0 --safe=yes) and `tools/check-framework.ps1` (-O1 --safe=yes): 118 checks
  green (7 goldens; 6,949 prefixes + 90,246 byte mutations under invariants, each again at a lowered diag cap
  (prefixes × 4 caps, mutations × 1); 17 cap ±1 pairs; 4 deep-nesting runs; diag cap + cap-stop repros; 36 unit
  cases). -O1 run ≈ 5 s.
- `tools/check-portable.ps1 -Fast`: engine suite + framework compiler + bundle checks green.
- `python -I tools/check-layers.py` clean; `python -I -m unittest discover -s tests/tools`: 166 OK (adds R9
  framework-target test).
- Not claimed: LSP/UTF-16 columns, import/manifest caps (FW-C6), fuzzing beyond the corpus mutations.
