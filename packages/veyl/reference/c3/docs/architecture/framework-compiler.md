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

## Implementation notes — FW-C2 (expression / type checker + constant folder)

### File map
- `framework/compiler/lang/types.c3` — `Ty` (scalar / optional / record / list / model / handle / poison), `Env`
  (injected imported records, handle kinds, `event.<arg>` hook), declaration tables (records, fields, slots, events),
  `Checked` = per-node side tables (type, conversion, builtin, slot/row/arg/field ref, adapt/wrap flags, folded
  `ConstVal`) + one `CodeUnit` per code unit (kind, range, type, instrs, stack, fallbacks, folded value).
- `framework/compiler/lang/builtins.c3` — builtin table (name, arity, signature), number-format spec parser
  (`parse_num_spec`, grammar = bundle ISA: `d ,d x X 0Nd .Nf .N%`, N ≤ 64, no leading zero, ≤ 5 bytes).
- `framework/compiler/lang/expr_check.c3` — entry `check(ast, env, diags, out)`: declarations, template walk, units,
  bidirectional typing, statement checks, static cost, `Checked.dump` (golden format).
- `framework/compiler/lang/fold.c3` — pure formatting helpers (`fmt_i`, `fmt_f`, shortest `str(f64)`), `Folder`
  (scratch arena + budget), closed-subtree folding, evaluation of every builtin and operator.
- `diag.c3` — UI2xxx / UI3103 codes, owned-note arena (H4).
- Tests: `tests/framework/compiler/types/{types_checks.c3, counter|quick_settings|exprs.uix + .types, neg/*.uix}`.
- `config/targets.json` `compiler-checks` also compiles `framework/bundle` (folder uses `fw::bundle::vocab`; the
  BI3 fmt parser swap needs it too). Framework → framework edge only; R9 still holds (no engine path).

### Model
- Runs only when the parse had no fatal diagnostic (`Diags.has_fatal`): every walk then sees a well-linked AST whose
  expression height ≤ 64 (UI1904). Checker walks still carry their own `MAX_AST_DEPTH` (256) guard as defense in depth.
- Code units = `@state`/`@prop` defaults, `@derived`, attribute / `class:` / `style:` bindings, `@if` conditions,
  text runs (one unit per run, interpolation = left fold of CAT), `on:` handlers (whole handler = one unit, C10).
- Typing is bidirectional: the context type is a hint. D27 literal adaptation (int literal → f64 in f64 context, flag
  `adapt`); pair rule extends D27 to binary operands and `?:` / `??` arms (the literal side adapts to the other side).
  Implicit wrap `T → T?` only at C2 positions (flag `wrap`). A poisoned unit (any error) is not folded or costed.
- Handler statements (H1): assign own `@state` only (UI2201 prop/derived/row; UI2202 shapes; UI2102 unknown target
  name), `emit` own `@event` with typed args, `if` with bool condition. Handle kinds come only from `Env`.

### Constant folder
- A node is closed when it reads nothing at runtime (no slot, row, member or event read; builtins are pure).
  `fold_top` folds the largest closed plain-scalar subtrees (literals included; the `fmt` spec argument is left as
  is); interpolation parts fold together
  with their conversion; optional `@state` defaults fold `none`. Folded value + 48-byte preview (UTF-8 cut) go to
  `Checked`; the cost counts the folded tree (one PUSH).
- Totality fallbacks (i64 saturation, divide / remainder by zero, non-finite f64, `i64(NaN)`) fold to the runtime
  value and add warning UI2502 (counted in `fallbacks`). Saturation counts as a fallback. A `fmt` result that rounds to
  zero prints without a sign (no `-0.00`; **impl**, spec silent; the VM must match).
- Adjacent constant text parts are not merged; if the encoder (FW-C8) ever merges them, the CAT count changes and the
  cost comparison must apply the same merge.

### Static cost (= framework-language.md §Clarifications "Exact per form"; asserted against BI3's encoder in FW-C8)
- Leaf 1 / depth 1; row field 2; `?.f` +1. Calls, binary ops, EMIT args: depth = max(i + dᵢ).
  `&&` `||` `??` +1, `?:` +2, operands at base depth. Unary, `has`, `fmt`, conversions, wrap +1. `!=` = +2.
  `x == none` = PUSH_NONE + EQ_O. Interpolation: parts + (k−1) CAT, depth max(d₀, 1 + dᵢ). Assign +1, emit +1,
  `if` = cond + JF + then (+ JMP + else), branch bodies at depth 0. RET / END +1.
- `>` / `>=` have no opcode: the encoder swaps operands into LT / LE (framework-bundle.md ISA table), so their depth
  = max(d(r), 1 + d(l)). Not listed in the per-form clarification; same count.
- UI2501 when instrs > 4096 or stack > 64 per unit.

### Caps (trust boundary, additions to FW-C1)
| Cap | Limit | Code | Where |
|---|---|---|---|
| Parse-fatal gate | any fatal parse diag | (checker skipped) | `check()` entry |
| Checker walk depth | 256 | UI1904 + note naming the walk (type / fold / cost / eval); unit poisoned (fail closed). Unreachable from source (UI1904 at 64 is fatal) | `expr`, `closed`, `cost`, `eval`; other walks (template, dump) stop silently |
| Folded string | 1 MiB | UI2503 | `Folder.room` before any copy |
| Fold scratch budget | 16 MiB peak per fold root: arena + `contains` KMP table (4 B per needle byte) (**impl**) | UI2503 (note names budget) | `Folder.room`, `Folder.contains`; arena reset per root |
| Code size | 4096 instrs / 64 stack | UI2501 | `end_unit` |
| `@foreach` nesting | 8 | UI3103 (once) | `foreach_block` |
| Records / fields / slots / events / event args / content slots | 4096 / 256 / 16384 / 1024 / 16 / 64 | UI2601 | declarations, template walk |
| Owned note | 160 B | (cut at UTF-8 boundary) | `Diags.add_owned` |

### Deviations / open calls taken
- H8: `parse_num_spec` calls BI3's `fw::bundle::parse_fmt_spec` (one grammar for checker, verifier and VM) and
  maps its kinds to the formatter's local `SpecKind`. FW-C1's parser accepts a wider spec shape (`00d`, `.05f`); the checker
  reports those as UI2107.
- H9: std float print not trusted: `str(f64)` = shortest round-trip (p = 1..17, parsed back), ECMAScript layout;
  verified on powers of two, 20,000 xorshift values and an edge table.
- `STYLE` bindings type as f64 hints (no unit checks until FW-C3). Unknown assignment target name = UI2102.
- Handle kinds and imported records only from `Env` (H5); real resolution = FW-C6.
- FW-D: the runtime `CONTAINS` opcode has the same n·m question (1 MiB string cap → naive search ~1e11-1e12 compares);
  the VM needs a linear search (or a per-call work charge) too.

### Security review (FW-C2)
Input = untrusted workspace source, already bounded by FW-C1 caps. Goals (fuzzed under --safe=yes, not proven): no
trap, bounded memory (1 MiB per string, 16 MiB scratch per root, arena reset per root), bounded time (every fold op linear in
its operand bytes, operand bytes bounded by the budget), bounded diagnostics (≤ 101),
deterministic output. No code execution, no I/O, no network.

| Threat | Mitigation | Test (types_checks.c3) |
|---|---|---|
| Malformed AST after fatal parse | checker skipped on `has_fatal` | checker fuzz (prefixes + mutations hit fatal paths) |
| Huge folded strings | 1 MiB check before copy | `string_bounds` 1 MiB ok / +1 byte UI2503 |
| Quadratic folding memory | 16 MiB budget per root, arena reset per root | `string_bounds` budget pair + reset forms |
| Quadratic folding time (`contains` on 1 MiB / 512 KiB built under the budget: ~2.7e11 compares with the naive search) | KMP `find_bytes`: ≤ 2·(n + m) compares; table counted against the 16 MiB budget | `contains_bounds`: a^16384 vs a^8191b work ≤ 2·(n + m), differential vs std search on all {a,b} strings ≤ 7/4 bytes, table at budget −1 / 0 / +1 |
| Oversized code | 4096 / 64 per unit | `cost_bounds` 4096/4097, 64/65 (expr + handler) |
| Deep `@foreach` | 8 | `foreach_bounds` 8/9 |
| Bundle-table overflow | caps above | `bundle_caps` each cap ±1 |
| Diagnostic flood | shared 100 cap | checker fuzz (≤ 101 diags) |
| Partial walk accepted (AST deeper than the 256 walk bound) | depth guards report UI1904, unit poisoned | `depth_guards`: hand-built PAREN chain, literal at depth 255 / 256 folds, 257 and 301 = one UI1904 + poisoned |

Guards shown failing: each guard weakened in the worktree (one string replacement, then `git checkout` restore; cap
comparison raised by one or check removed) and `check-framework.ps1 -Fast` re-run; every run went red (depth guards: cumulative, the note shows which guard fired next):

| Guard weakened | Red test |
|---|---|
| `has_fatal` gate removed | fatal parse diagnostic skips the checker |
| 1 MiB check removed | folded string 1 MiB + 1 must report UI2503 |
| 16 MiB budget check removed | fold budget must report UI2503 + note names the budget |
| `find_bytes` swapped for the naive counted search | contains linear work (67,117,056 compares vs bound 49,152) |
| `contains` table budget doubled | contains table over the budget fails (UI2503) |
| `eval_call` reverted to std `String.contains` | contains fold uses the linear search (0 compares; `Checked.fold_steps`) |
| arena `clear()` in `Folder.reset` removed | fold arena reset per root (both forms report UI2503) |
| `@foreach` depth `+ 1` | @foreach nesting 9 must report UI3103 |
| records / fields / content slots / slots / events / event args `+ 1` | each cap: limit+1 must report UI2601 |
| instrs `+ 1` | 4097 instructions must report UI2501 |
| stack `+ 1` | expression + handler stack 65 must report UI2501 |
| `GT` / `GE` swap case removed (default rule) | `min(n, n) > 1` / `>=` stack 3, mirrored `1 > min(n, n)` / `>=` stack 2 |
| spec width `+ 1` | spec `065d`, `.65f` rejected |
| spec leading-zero rule removed | spec `.05f`, `.00f` rejected |
| type walk guard silent (old) | depth 257 / 301: one UI1904 with the `type` note (got the `fold` note) |
| + fold (`closed`) guard silent | got the `cost` note |
| + cost guard silent | no diagnostic, unit accepted (= the old fail-open behaviour) |
| type + fold walks widened ×4 (eval reachable) | got the `eval` note; with eval + cost guards also silent: no diagnostic |

### Verification (FW-C2)
- `tools/check-framework.ps1 -Fast` and default (-O1), both `--safe=yes`: 118 parse + 287 type checks green (3 typed
  goldens; 16 negatives with exact spans; cost 4096/4097 + stack 64/65 in expressions and handlers; 1 MiB ±1; 16 MiB
  budget pair; arena-reset forms; `@foreach` 8/9; 6 bundle caps ±1; folder and fmt tables; spec accept/reject lists;
  shortest round-trip on ~20,000 values; Env injection; unit cases; checker fuzz over 4 corpora: no trap, ≤ 101
  diagnostics, deterministic on every 16th input).
- Fix round (after master merge with fw/bi3): `contains` linear work + differential + table budget ±1; `>` / `>=`
  swap depth in all 8 forms; depth guards at 255 / 256 / 257 / 301 on a hand-built AST; end-to-end contains asserts the fold's compare count.
- `tools/check-framework-bundle.ps1 -Fast`: 551 passed (348 before the fw/bi3 merge). `tools/check-portable.ps1 -Fast` green.
- `python -I tools/check-layers.py` clean; `python -m unittest discover -s tests/tools`: 264 OK.
- Built once with fw/bi3's `framework/bundle/*.c3` dropped in: compiles and passes (no name clash with `FmtSpec`).
- Not claimed: cost equality with the real encoder (FW-C8), import resolution (FW-C6), template / CSS checks (FW-C3+).
