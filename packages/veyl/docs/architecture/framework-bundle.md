# Framework bundle — FW-BD compiled UI bundle: container, sections, ISA, VM, load validation

Status: DESIGN 2026-11-13 (research lane, read-only; base master `1c42acb`). U5 [yes] (`framework-language.md:420`).
Inputs: FW-B spec [framework-language.md](framework-language.md) (normative semantics), FW-A [framework-abi.md](framework-abi.md),
E-A [engine-abi.md](engine-abi.md), contract §Bundle (`../framework-contract-draft.md:89-114`), F6 (`framework-direction.md:24`),
a11y NOW 5-7 (`accessibility.md:189-197`). Writer = FW-C step 8 (`framework-language.md:396-397`); validator + VM = FW-D.
This doc wins on bytes; FW-B wins on meaning.

## Problem
- FW-C step 8 must write bytes; FW-D must load them. The bytes are the runtime trust boundary (`framework-language.md:352`,
  `framework-abi.md:218`). Sources: dev server, app updates, cloned repos → treat as hostile.
- Contract fixes only the shape: LE, magic, major/minor, section directory, feature bits, no pointers, ISA versioned on
  its own, checksum ≠ auth, checked validation, provisional ceilings (`framework-contract-draft.md:91-109`).
- Still open: sections, template encoding, ISA + stack effects, style/token encoding, caps, bumps, reload identity, AOT.
- Spec facts that shape the bytes: expressions have no loops, are total, static cost ≤ 4096 instr / 64 stack
  (`framework-language.md:104-113`); static read sets + derived DAG (`:131-133`); style program = base + ordered
  (cond, Refinement) (`:196-199`); tokens late-bound by index (D10 `:436`); NodeKey carries template site u32
  (`accessibility.md:63`); compiler imports no engine module (D22 `:446`).

## Approach
- One file `.uib` (B1). LE. 8-aligned sections. Each section = typed subtables of fixed-size records. Refs = u32
  index or (first, count) range; NONE = `0xFFFFFFFF`. No pointers, no engine enum numbers in bytes.
- Decode, never map: loader copies (FW-A item 1), validates everything, decodes into runtime tables. Only validated
  string bytes stay as views into the copy.
- Template = site table (B10). Site index = NodeKey site; random access for inspector/reload; nesting checked in one pass.
- Expressions + handlers = typed stack bytecode, forward-only jumps → one-pass verifier; executed instrs ≤ code length
  → cost is static.
- Derived facts (read sets, derived topo order, token→site map, content hashes) are recomputed at load and never
  trusted from bytes (B8). Interface hash is stored (for `component_find`) and recomputed; mismatch → invalid.
- Vocabulary (elements, style props + units, roles, events + args, bindables, a11y props, media, builtins) = numbering
  the bundle owns, in one data file. FW-D maps it to engine enums → D22 holds.
- Shared module `fw::bundle` (format + writer + reader + validator) used by compiler and runtime → round trip in one place.

## Container
Header, 64 B at offset 0:
| off | field | rule |
|---|---|---|
| 0 | magic `89 50 54 42 0D 0A 1A 0A` (`\x89PTB\r\n\x1a\n`) | exact; catches text-mode mangling |
| 8 | u16 format_major, u16 format_minor | major ≠ 1 or minor > reader → `UNSUPPORTED` |
| 12 | u16 isa_major, u16 isa_minor | same rule, own number (contract `:93`) |
| 16 | u32 header_size | ≥ 64; bytes past 64 must be zero (EA5 style) |
| 20 | u32 section_count | 1..32 |
| 24 | u64 total_length | == byte count |
| 32 | u64 required_features | unknown bit → `UNSUPPORTED` (none defined in 1.0) |
| 40 | u64 optional_features | unknown bits ignored |
| 48 | u32 kind | 1 = APP; else `UNSUPPORTED` (theme packs / libraries LATER) |
| 52 | u32 crc32 | `std::hash::crc32` (already used `src/assets/decode.c3:2`) over all bytes, field zeroed; corruption only |
| 56 | u64 reserved | 0 |

- Section table at `header_size` (64 in 1.0): entries 16 B `{u32 id, u32 flags(bit0 REQUIRED), u32 offset, u32 length}`.
  - Sorted, unique ids. Offset 8-aligned and ≥ end of table. Checked u64 add ≤ total. No overlap. Gaps zero.
  - Unknown id: REQUIRED → `UNSUPPORTED`; otherwise skipped without parsing.
- Section payload = `u32 sub_count (≤ 16), u32 0` + subtable dir 16 B `{u16 sub_id, u16 rec_size, u32 count,
  u32 offset (section-relative, 8-aligned), u32 0}`.
  - count × rec_size (checked) == span. rec_size ≥ the reader's known size.
  - Unknown tail bytes must be zero, else `UNSUPPORTED` (mirrors EA5, `engine-abi.md:98-100`) → minor can append fields.
- Numbers: ints LE two's complement. f64 in expression constants, f32 in style/token values. Non-finite → invalid.
- Strings (STRS): `OFFS u32[n+1]` monotonic + `BYTES`. Id 0 = "". Each string UTF-8-checked once. Names are checked
  against FW-B lexical rules where they are used.
- Determinism: writer sorts + dedups strings/consts. No timestamps; absolute paths only in SMAP → same input = same bytes.

## Sections
| id | tag | subtables (bytes/record) | holds |
|---|---|---|---|
| 1 | STRS | OFFS 4, BYTES 1 | all UTF-8 |
| 2 | CNST | I64 8, F64 8 | expression constants |
| 3 | TYPE | REC 12 `{name, field range}`, FLD 8 `{name, type}` | records; scalar/optional/handle fields only (`framework-language.md:86-87`) |
| 4 | COMP | COMP 64 `{qname, lang maj/min, u64 interface_hash, ranges: slot, event, cslt, site, code; toggle_n, flags}` | components; lang version per `:349` |
| 5 | SLOT | SLOT 24 `{name, kind, bind policy, mode owned/virtual, type, default, key field, derived code}` | FW-A slots (`framework-abi.md:103-107`); record slot → flattened ABI ids (D15) derived from TYPE order |
| 6 | EVNT | EVT 12 `{name, arg range}`, ARG 8 `{name, type}` | component events |
| 7 | CSLT | 8 `{name (0 = default), flags}` | content slots |
| 8 | IMPT | 16 `{qname, u64 hash}` | plugins (`framework-abi.md:144-147`) |
| 9 | TMPL | SITE 40, ATTR 12 `{site, prop, value}` | site tables + static attrs |
| 10 | BIND | 16 `{target kind, u16 prop/bit, site, code, scope}` | every dynamic value |
| 11 | CODE | DESC 24, BYTES | expressions + handlers |
| 12 | ONEV | 12 `{site, event, code}` | handler wiring (vocab event or child EVT) |
| 13 | STYL | PROG 24, COND 12, ENTRY 12, OP 8, TRANS 32, POOL 4 | style programs |
| 14 | TOKN | 12 `{name, type, flags}` | token decls |
| 15 | THEM | THEME 12 `{name, value_first}`, TVAL 16, POOL 4 | dense values [theme][mode][token] |
| 16 | ASST | 16 `{name, kind, flags, u64 hash}` | asset refs |
| 17 | A11Y | 24 | per-site static semantics |
| 18 | SMAP | FILE 16, RANGE 20, MAP 12 | source map (optional) |
| 19 | META | KV 8 `{key, value}` | compiler id, manifest name (optional, informational) |
REQUIRED flag set on 1-6 and 9-15. Absent section = empty tables.

**TMPL site, 40 B:** `u8 kind, u8 flags, u16 elem, u32 parent, u32 end (subtree end, exclusive), u32 ref, u32 aux,
u32 style, u32 a11y, u32 text, u64 site_key`. Sites are pre-order per component: `parent < i < parent.end ≤ …`.
- ELEM: `elem` = vocab element. PLUGIN: ref = IMPT, aux = tag string. TEXT: `text` = static string, or BIND TEXT.
- IF: 1-2 BRANCH children (then, else). Condition = BIND IF_COND on the IF site. `else if` = IF inside the 2nd BRANCH.
- EACH: ref = list/model slot, aux = key field (i64|string). Children = row block, scope +1. Model only as the sole
  child of `virtual-list` (D13).
- SLOT: aux = CSLT, children = fallback content.
- CHILD: ref = COMP. Props via ATTR / BIND CHILD_PROP, events via ONEV. Children = FILL sites (aux = child CSLT).
  `style` = forwarded class program, applied above the child's own root program (U3).
- Unknown kind → `UNSUPPORTED` (contract `:100-101`).

**BIND targets:** TEXT, PROP (vocab prop, typed by element schema), CLASS_TOGGLE (bit), STYLE_NUM (prop + unit, D5),
IF_COND, A11Y (vocab a11y prop), CHILD_PROP (child slot), BIND2 (`@bind`: vocab bindable + own `@state`, D6),
DERIVED (slot). `scope` = row depth 0..8. Code result type == target type.

**CODE DESC, 24 B:** `u32 off, u16 bytes, u16 instrs, u8 kind EXPR|HANDLER, u8 max_stack, u8 scope_depth, u8 flags,
u32 result_type, u32 comp, u32 arg_schema`.
- `result_type` = type word (I1). `arg_schema` (I4): `0xFFFFFFFF` = NONE (EXPR; also handler with no event args);
  else bit 31 set = vocab event id (low 31 bits < vocab event count); else EVNT index < count. NONE tested first.

**STYL:**
- PROG `{base OP range, ENTRY range ≤ 32, COND range ≤ 32, TRANS range ≤ 8}`.
- COND `{kind STATE_SELF|STATE_GROUP|TOGGLE|MEDIA, u8 bit, site (self or ancestor), toggle}`.
- ENTRY `{u32 cond_mask over the program's COND list (all must hold), OP range}`, in cascade order (`:185-187`).
- OP 8 `{u16 prop, u8 vkind LIT|TOKEN|POOL, u8 unit, u32 value}`. POOL holds shadows (≤ 4), gradient stops (≤ 16),
  background layers (≤ 8), grid tracks (≤ 16).
- TRANS `{props mask, motion token|NONE, f32 duration, delay, reduced, u8 timing, f32[4]}` → E-T `Transition`
  (`engine-css-transitions.md:91-93`).
- Routing: interaction conds → engine `state_styles` (`api-gaps-w15.md:42`). Toggle + media conds → FW-D picks
  entries (`framework-language.md:198-199`).
- Each vocab prop row carries a `degrade` rule (U4): transition → instant, material → fallback, state shadow → base.
  A runtime missing that engine box degrades + diag; it never rejects.

**TOKN/THEM:**
- Aliases + modes are resolved at compile time. Mode index m = dark(bit0) | contrast-more(bit1) |
  transparency-reduced(bit2) (`:251-253`).
- Lookup `TVAL[theme][m][token]`: O(1). Theme swap = table swap.
- TVAL 16 `{u8 type, u8 unit, u16 n, u32 a, b, c}`. Scalars inline. Shadow list, material, typography, motion and
  font-family (asset ids + fallback mode) go via a POOL range. TVAL type == TOKN type.

**ASST (reference-only v1, B4):**
- Name follows engine rules: ≤ 256 B, no `\` or `:`, no `.`/`..` segments (`src/assets/source/names.c3:5,9-25`).
- Kind = image|icon|svg|font; optional FNV-1a hash.
- Resolved at mount via the host asset source. Missing image → placeholder + diag. Missing font under `strict` → diag
  (`:243-245`).

**A11Y, 24 B:** `{site, u16 role (vocab), u8 name_src NONE|LABEL|LABELLEDBY|CONTENTS, u8 live, u32 labelledby site,
u32 author_id str|0, i16 tabindex, u16 flags(hidden, focusable, name-from-contents)}`.
- Compiler decides the default role + name source (`:171-180`). Dynamic aria values = BIND A11Y.
- Feeds NOW-5 lowering (`accessibility.md:189`). AUTHOR_ID default = `Component/<site_key hex>#key` (B6).

**SMAP:** FILE `{path, u64 content hash, u32 size}`; RANGE `{file, start, len, line, col}`;
MAP `{u8 what SITE|BIND|CODE_PC|ENTRY|TOKEN, u32 index, u16 pc, range}`, sorted → binary search.
`PtahDiag.source_index/line/col` (`engine-abi.md:115-116`) come from RANGE. Stripped map → diag names
`Component/site_key#key`. Kept in release by default (B5).

## Expression ISA v1 (`isa 1.0`)
- Encoding: u8 opcode + fixed operands (u8/u16/u32 LE, unaligned in the stream). One data table (`isa.c3`) drives
  encoder, verifier, interpreter, dump and AOT.
- Types: B bool, I i64, F f64, S string, H handle<k>, R record row, L list/model, T? optional.
- **Type word** (I1), u32, used by PUSH_NONE, EQ_O, FLD, SLOT, `result_type`: bits 0-3 base (B=0 I=1 F=2 S=3 H=4 R=5
  L=6 M=7), bit 7 optional, bits 8-31 ref, other bits 0. Ref = TYPE REC index for R/L/M; for H = string id of the
  kind name (I2: `image`, `icon`, plugin kinds; no vocab table, writer dedups so id equality = kind equality; id 0
  invalid); 0 for B/I/F/S. PUSH_NONE / EQ_O operand = the `T?` word (bit 7 set).
- **Opcode numbers** (I3): dense u8 in ISA table row order (families expand in listed order), 0 = invalid, next = 1.
  The `isa.c3` table is the numbering; new ops only append (ISA minor, `since`). id ≥ table size → `UNSUPPORTED`.
- **Jumps** (JMP JF AND OR COAL): u16 unsigned offset, relative to the next instr, so backward is unrepresentable
  (contract `:104`). target = next_pc + offset; must be < code length and an instr start. Fixtures: jump past the end,
  jump to exactly the end (no instr there), jump into the middle of an instr → all `UI5143`. Offset 0 legal.

| op | operands | stack | semantics |
|---|---|---|---|
| PUSH_B/I/F/S | u8 / u16 k / u16 k / u32 s | → B/I/F/S | B operand 0/1 only |
| PUSH_NONE | u32 type | → T? | |
| SLOT | u16 slot | → slot type | own component; L only into LEN_L/EMPTY_L |
| ROW | u8 d | → R | d < scope_depth |
| FIELD / OFIELD | u16 f | R → T / R? → T? | f ∈ record. Field type `T?` flattens: result `T?`, never `T??` (I5); records hold no records → `?.` chains one deep |
| ARG | u8 i | → arg type | handler only (`event.<arg>`) |
| ADD SUB MUL DIV MOD _I | — | I I → I | saturate; `/0` `%0` → 0 + fallback (D3) |
| NEG_I | — | I → I | saturate (MIN → MAX). No `ABS_I`/`ABS_F` opcode (C1): `abs` = CALL |
| ADD SUB MUL DIV MOD NEG _F | — | F (F) → F | non-finite → 0.0 + fallback |
| CAT | — | S S → S | > 1 MiB → `VM_FAILED` |
| EQ_B/I/F/S/H | — | x x → B | same type; H same kind; −0 == 0 |
| EQ_O | u32 type | T? T? → B | none == none |
| LT_I LE_I LT_F LE_F | — | x x → B | `>`/`>=` = operand swap (pure → legal) |
| NOT | — | B → B | |
| JMP / JF | u16 | — / B → | JF jumps if false |
| AND / OR | u16 | B → B | short-circuit: deciding value kept + jump, else pop |
| COAL | u16 | T? → T \| → | present: unwrap + jump; absent: pop, fall into default |
| HAS / WRAP | — | T? → B / T → T? | |
| I2F / F2I | — | I→F / F→I | F2I truncates toward 0, saturates |
| STR_B/I/F | — | x → S | STR_F format = B2 |
| FMT_I / FMT_F | u32 spec | I/F → S | spec string id; ≤ 5 bytes, parsed at load by `fmt_spec.c3` (`:99-100`, N ≤ 64) |
| CALL | u8 builtin | per table | min max clamp abs (I/F), round floor ceil (F only, C6), len empty trim contains starts_with ends_with (S), len empty (L), plural |
| RET | — | [x] → | expr end: stack == [result type] |
| STORE | u16 slot | T → | handler only; own `@state`, same type (D7). Value kinds: scalar, optional, handle, record; never L or M (I6) |
| EMIT | u16 event, u8 n | n → | handler only; args typed per EVNT / vocab |
| END | — | [] → | handler end |

- **Cost.** 1 unit per instr. String ops add ⌈bytes touched / 64⌉. Static bound = instr count (forward-only), so
  compiler `UI2501` (`:112-113`) and the load check are the same rule. Instr counts per construct = the normative
  cost rule in framework-language.md §Clarifications; the encoder must produce exactly that count (FW-C8 asserts).
- **Builtins (B2).** `clamp(x,lo,hi) = min(max(x,lo),hi)`; round = half away from zero, F→F; plural n == 1 → one.
- **Never trap (D3, `:104-111`).**
  - Verifier removes type, stack and index traps; arithmetic is total.
  - Only failures: string > 1 MiB, update budget, OOM → binding keeps last value, txn discarded, `VM_FAILED` names the
    binding + range.
  - Repeated failure suspended until new input (contract `:110-113`). Fallbacks bump a per-binding counter + `UI5001`.
- **VM.** Cells 16 B `{tag, present, payload}`. Fixed 64-cell stack per eval. Strings = views in a per-update arena.
  Result copied into the binding cell only if changed (equal-value cutoff `:134`).
- **Budget per update.** 4,000,000 units + 32 MiB arena (B3). Row work is static (rows × Σ row-scope code length),
  shown in the inspector.

## Load validation (TRUST BOUNDARY)
Each stage reads only what earlier stages proved. All walks are iterative (no recursion), so hostile depth can't blow
the C stack.
1. len ≤ 64 MiB before alloc; then copy (`framework-abi.md:218`).
2. Header, CRC, versions, features.
3. Section table + subtable dirs: u64 checked math, alignment, overlap, zero gaps, zero record tails.
4. STRS UTF-8; CNST finite.
5. TYPE → COMP/SLOT/EVNT/CSLT → IMPT → TOKN/THEM → ASST.
   - Plugin by name + hash: absent → `MISSING_IMPORT`, different hash → `SCHEMA_MISMATCH` (`framework-abi.md:145-146`).
6. Every index < target count. Every range inside its table and owned by the same component (no reach across
   components). Enum values must be < reader vocab size; newer vocab → `UNSUPPORTED`.
7. TMPL: nesting, depth ≤ 64, EACH nesting ≤ 8, `site_key` unique per component, element accepts each ATTR/BIND prop
   with the right type, D13, required child props present (D26), CHILD graph acyclic, static expanded mount ≤ 100,000
   nodes (saturating DP over the child DAG).
8. CODE, per DESC (abstract interpretation):
   - opcode known; operands in range; instrs ≤ 4096, bytes ≤ 32 KiB;
   - stack ≤ max_stack ≤ 64; jump targets on boundaries; type stacks equal at joins;
   - op legal for EXPR vs HANDLER; ROW depth in scope; RET type == DESC type == target type.
   - Full rule list + codes `UI5140-5154`: §Clarifications 2026-11-13.
9. Read sets derived from bytecode → derived DAG topo order (Kahn). Cycle → invalid, diag names the chain (contract
   `:77-78`). Token→site map from STYL.
10. STYL/THEM:
    - values finite; ranges: cubic x ∈ [0,1] (`:260`), blur ≤ 256, opacity [0,1];
    - caps; COND site = self or ancestor in the same row scope; TOKEN type match;
    - every theme has a value for every token × mode.
11. A11Y: role in vocab; labelledby in same template + row scope; author ids unique per scope; tabindex in range.
12. SMAP indices; line/col < 2^24. 13. Recomputed interface hash == COMP hash (B12).

- Failure → free all, no handle.
  - Malformed → `BUNDLE_INVALID -22`; newer version/feature/vocab → `UNSUPPORTED -9`; OOM → `OUT_OF_MEMORY -24`
    (`engine-abi.md:78-83`; ABI exposes only these, `framework-abi.md:211-212`).
  - Diag `UI51xx` `{section, sub, record, field}`. Text sanitized (control chars escaped), no addresses.
- Checks are explicit code, never asserts/contracts (`engine-abi.md:87-88`). Cost linear in bytes + O(V+E); dup
  detection by sort/hash, never quadratic.

**Caps** (constants in `format.c3`; each gets a ±1 test):
| item | cap | source |
|---|---|---|
| bundle | 64 MiB | contract `:106` |
| header_size | 4,096 (8-aligned, ≤ file) | here (step 1) |
| sections / subtables per section | 32 / 16 | here |
| strings / string bytes / one string | 262,144 / 16 MiB / 1 MiB | literal 64 KiB at compile (`:94`) |
| constants (I64 + F64) | 65,536 | u16 operand |
| components | 4,096 | files `:355` |
| slots per comp / per bundle | 16,384 / 262,144 | contract `:106` |
| events per comp / args per event | 1,024 / 16 | here |
| records / fields per record | 4,096 / 256 | here |
| content slots per comp / imports | 64 / 256 | here |
| sites per comp / depth / EACH nesting | 65,536 / 64 / 8 | depth `:354` |
| attrs per site | 256 | `:354` |
| bindings / code descs / code bytes | 1,048,576 / 1,048,576 / 16 MiB | here |
| per code: instrs / bytes / stack | 4,096 / 32 KiB / 64 | `:112-113` |
| handler STORE + EMIT | 32 | `:68` |
| static mount nodes | 100,000 | contract `:107` |
| ops per refinement / entries / conds / transitions | 128 / 32 / 32 / 8 | STATE_STYLE_LIMIT `api-gaps-w15.md:78`, E-T |
| shadows / stops / bg layers / grid tracks | 4 / 16 / 8 / 16 | `framework-language.md:211-216` |
| tokens / themes / TVAL | 8,192 / 64 / 1,048,576 | here |
| assets / name bytes | 16,384 / 256 | `names.c3:5` |
| SMAP files / ranges | 4,096 / 4,194,304 | here |
| runtime string / update units / arena | 1 MiB / 4,000,000 / 32 MiB | contract `:107`, B3 |

## Versioning / format bumps
- Start at format 1.0 and ISA 1.0. Vocab numbering belongs to the format minor, except builtins → ISA minor.
- Writer stamps the **lowest** minor that covers the features used. A reader below that minor → `UNSUPPORTED`.
- Format minor = anything additive: new optional section/subtable, appended record field (zero = old meaning),
  new vocab value, new site/bind kind.
- ISA minor = new opcode or builtin. ISA major = changed meaning of an existing op (e.g. saturation rule).
- Format major = reorder, resize, removal, or changed meaning of an existing field or kind. A reader supports exactly
  one major. Bundles are build output → rebuild with `ptah build`; no bundle migration tool.
- Feature bits: registry table in `format.c3`, never reused; none in 1.0.
- Golden bundles per minor (`tests/framework/data/bundle/v1_0/…`) stay loadable for the whole major.
- Format bumps never bump the C ABI (statuses fixed). Lang version per COMP: shown in diags, otherwise not read.

## Hot reload (FW-G)
- Candidate goes through the same full validator, aside (`framework-abi.md:137-142`, contract `:146-152`).
  No relaxed dev path: dev bundles come from untrusted repos too.
- Identity map:
  - COMP by qname. SLOT by (name, full type) → preserved / reset / dropped counts.
  - Site by `site_key` = u64 FNV-1a over (parent key, kind, tag/elem name, `id` attr or ordinal among siblings of the
    same kind + tag). Edits elsewhere keep NodeId + incarnation + focus (`accessibility.md:192-194`).
  - Bindings, styles and tokens rebuilt wholesale; derived values recomputed.
- Component whose derived content hash is unchanged → no remount, no re-eval.
- Token-only change → THEM swap only, zero tree diff (`accessibility.md:198-199`).
- Template/style edits leave the interface hash unchanged → host code untouched.
- v1 = full-bundle reload; delta bundles LATER, only if FW-G measures a need.

## AOT reuse (FW-H, conditional `ROADMAP.md:89`, F6)
- Input = verified CODE (typed, forward-only, ≤ 4096 instrs) → straight-line C3: JF/JMP → if/else, stack → locals,
  same runtime helpers for totality / strings / budget. Needs no new bundle data.
- Link: host AOT table `{bundle content hash, code index → fn}`. Hash match → call native; else interpret.
  Bundle is still fully validated; AOT code = trusted host binary.
- Bytecode stays the reference: differential VM vs AOT over the same corpus + random inputs, fallback counts included.
- LATER: template AOT (static site instantiation) if startup profiling asks; release hosts may embed the bundle bytes
  (host side; R7 limits `$embed` to `framework/`).

## File map (framework layer only; modules `fw::bundle`, `fw::vm`; R1 `two-track-plan.md:60`)
New:
- `framework/bundle/{format,bytes,strings,sections}.c3` — consts, caps, LE + checked math, container
- `framework/bundle/primitives.json` (moved, B9) + `vocab.lock.json` + generated `vocab_gen.c3`;
  `tools/gen-fw-vocab.py` (stdlib, `python -I`)
- `framework/bundle/{isa,verify,writer,reader,deps,interface,site_key,dump}.c3`
- `framework/bundle/validate/{tables,template,style,tokens,a11y,smap}.c3`
- `framework/vm/{value,interp,builtins,fmt,budget}.c3`

Changed (FW-C files): `framework/compiler/lang/ir.c3` (lowering target); `framework/cli/main.c3`
(`ptah bundle dump|verify`); metadata emitter calls `fw::bundle::interface` (one canonical-JSON hash).

Tests: `tests/framework/bundle/{container,strings,vocab,verify,tables,template,style,tokens,a11y,smap,deps,fuzz}/`,
`tests/framework/vm/`, data `tests/framework/data/bundle/{v1_0/*.uib,mutations/*.json}`. A mutation spec =
`{section, sub, record, field, value, expect status, code}`, applied to fresh writer output → fixtures never go stale.

Lead-only: `config/targets.json`, runner registration, doc edits below. No engine file touched; FW-D maps vocab →
engine Role / Field / Material / Transition in its own files.

## Steps (one session each; cap 8)
1. [O] Container core: format, bytes, strings, header/section/subtable read + write, CRC, caps, `UI51xx` diag shape.
   Security review.
   Check: round trip; every-prefix truncation → `BUNDLE_INVALID`, no crash; each container cap ±1; corrupt fixtures
   (magic, total_length, overlap, misalign, nonzero gap, nonzero tail → `UNSUPPORTED`, unknown REQUIRED → `UNSUPPORTED`,
   bad UTF-8, CRC), each shown red with its check disabled.
2. [S] Vocab: stable ids in `primitives.json` (elements, props + units + degrade, roles, events + args, bindables,
   a11y props, media, builtins); generator → `vocab_gen.c3`; drift check vs engine names.
   Check: generator golden; reused/reordered id fixture → generator fails; role set == kebab of
   `src/accessibility/values.c3:24` (renamed-role fixture red).
3. [O] ISA table + encoder + verifier. Security review.
   Check: both example corpora verify; one fixture per rule (bad opcode, operand range, mid-instr jump, jump past end,
   jump to exactly the end, join type mismatch, stack 65, 4097 instrs, STORE in EXPR, ROW out of scope, RET type),
   each red with the rule disabled; 1e6 random + 1e6 mutated codes → no crash/hang, same verdict on rerun.
4. [O] Interpreter `fw::vm`: cells, arena, builtins, fmt, totality, budget, fallback counters.
   Check: per-op goldens (saturation edges, `/0`, `%0`, −0, fmt N = 64, B2 table); 1e5 random closed typed exprs → VM
   result + fallback count == FW-C step 2 constant folder; 1 MiB + 1 CAT → `VM_FAILED` keeps last value; budget + 1 fails.
5. [O] TYPE/COMP/SLOT/EVNT/CSLT/IMPT/TMPL/ATTR/BIND/ONEV/A11Y write + decode + validate; deps derivation; mount bound;
   interface hash recompute.
   Check: Counter + QuickSettings round trip == IR; hash == FW-C step 3 golden; runtime-derived graph dump == FW-C step
   4 dump; cycle diag names the chain; CHILD cycle and 100,001 static nodes rejected; per-check corrupt fixtures red
   when the check is disabled.
6. [O] STYL/TOKN/THEM/ASST write + decode + validate; mode index; degrade rules.
   Check: QuickSettings programs == FW-C step 7 golden; Lumen THEM dump == FW-C step 6 golden; fixtures (cubic x 1.01,
   blur 257, NaN f32, token type mismatch, non-ancestor cond site, 33 entries, 9 transitions) red when disabled;
   asset-name corpus == engine rules.
7. [O] = FW-C step 8: IR → writer, SMAP, `ptah build` emits `.uib`, `ptah bundle dump|verify`.
   Check: two builds byte-identical; both examples build + verify; dump goldens; `VM_FAILED` fixture → `file:line:col`;
   stripped → `Component/site_key#key`; CLI exit codes.
8. [O] Load pipeline `fw::bundle::load` (copy, staged validation, all-or-nothing, status map; FW-D wires the ABI) +
   fuzz + phase-end security review.
   Check: mutation fuzz 1e6 per example (bit flip, insert/delete, section splice, field min/max, count × size overflow)
   → only OK / `BUNDLE_INVALID` / `UNSUPPORTED` / `MISSING_IMPORT`, live allocs back to 0, max ms/iteration recorded;
   `bundle_truncated_each_prefix` + `bundle_oversize_rejected_before_alloc` (`framework-abi.md:219`) green; 64 MiB
   synthetic validation time recorded (not a gate).

Order: 1-3 need only FW-B. 4 needs FW-C 2. 5 needs FW-C 3-4. 6 needs FW-C 6-7. 7 = FW-C 8. 8 before FW-D mount work
(B7). Nothing needs G-F.

## Verification
- Every step: focused `-Fast` → optimized with lifetime checks → `check-portable` + `check-layers`
  (`framework-language.md:401`). Each new guard shown red on old code or with its check disabled; how it was shown goes
  in implementation notes.
- Phase end: all fixtures; fuzz 1e7 total (bundles + codes) → zero crash/hang/leak; both examples build → verify → dump
  golden; VM == folder differential.
- Not claimed here: runtime perf, reload UX, a11y output (FW-D/F/G prove them). Validation time is measured and
  recorded, not gated until FW-F budgets.

## Security review (steps 1, 3, 5, 8; reviewer effort high)
Each item has a test.
- S1 Size cap before alloc (`bundle_oversize_rejected_before_alloc`); copy before validate.
- S2 Checked arithmetic on every offset/count (`count_times_size_overflow`, `offset_plus_len_wrap`).
- S3 No unchecked index: table-driven test sets every ref field to count, count + 1 and NONE where illegal
  (`ref_eq_count_rejected[kind]`).
- S4 Bytecode verifier: rule fixtures + random/mutated codes (step 3). The VM trusts only verified code; there is no
  "unverified" entry point. Caps S-a..S-e (step 3, one fixture each):
  - S-a DESC ranges ascending, non-overlapping, covering CODE BYTES exactly → total verify work ≤ 16 MiB. Without it,
    1M descs aimed at one 32 KiB code = 32 GiB of verify work.
  - S-b one user per DESC (BIND, ONEV or derived SLOT; checked in step 5). Each code verified once, row/arg env taken
    from that user.
  - S-c join-snapshot scratch ≤ instrs × 64 × 4 B ≈ 1 MiB, allocated once per load, reused. No recursion; every loop
    advances the pc.
  - S-d FMT spec string > 5 bytes rejected before parsing (`UI5152`).
  - S-e type word: unknown base kind or nonzero reserved bits → `UNSUPPORTED`; ref ≥ count → `BUNDLE_INVALID`
    (`UI5153`).
- S5 Runtime resources: string 1 MiB, unit budget, arena (`cat_cap_plus_one`, `budget_plus_one`).
- S6 Iterative graph walks, nesting depth capped (`deep_nesting_65`, `child_chain_4097`).
- S7 Hashes detect only: `site_key` duplicates rejected; interface hash = mismatch detection, not auth (D10); CRC is not
  auth. Signing LATER; provenance is the host's call.
- S8 Diag text sanitized + bounded, no addresses (`diag_control_chars_escaped`).
- S9 Plugins only by name + hash from the host registry; a bundle never names a library (FW-A D9).
- S10 Assets: names only, engine rules; no paths, no `..` (`asset_name_rules_corpus`).
- S11 Unknown optional sections skipped unparsed (`unknown_optional_section_skipped`).

## Open calls (defaults taken)
- B1 Extension `.uib` (matches `.uix`) [yes] | `.ptb`.
- B2 Spec gap: `str(f64)` and bare f64 interpolation are undefined (`framework-language.md:99-103`). Default:
  shortest round-trip, `.` decimal, no grouping, exponent outside [1e-6, 1e21) (ECMAScript Number::toString).
  round = half away from zero, F→F; clamp with lo > hi → hi. Needs a FW-B clarification patch.
- B3 Update budget 4,000,000 units + 32 MiB arena [yes] | contract 100,000 instrs (`framework-contract-draft.md:108`).
  Why: 1k-row `list_reset` × 30 row bindings × 10 instrs = 300k → false `VM_FAILED`. Configurable per app desc.
- B4 Assets by reference only [yes] | embedded blobs (single-file release; widens the decoder attack surface → later
  minor with decoder caps).
- B5 SMAP kept in release [yes] | strip by default.
- B6 AUTHOR_ID default uses `site_key` hex, not site index → stable across template edits [yes]; edit
  `accessibility.md:66`.
- B7 Steps 1-6 + 8 run early on the framework lane (pure `fw`, no engine import) [yes] | wait for G-F with FW-D.
- B8 Derived facts recomputed at load, never stored [yes] | stored + verified.
- B9 `primitives.json` moves to `framework/bundle/` (compiler + runtime share it) [yes] | stays at
  `framework/compiler/lang/` (`framework-language.md:367`).
- B10 Template = site table [yes] | op stream (smaller; no random access by NodeKey site).
- B11 One bundle per project; cross-bundle component libraries LATER (IMPT component kind + hash = minor).
- B12 Interface hash = FNV-1a over canonical JSON of `{component, slots, events, records}` only (`format` + additive
  keys excluded → metadata minors keep the hash). FW-A golden `0x5c1fa3d2e8b47706` (`framework-abi.md:153,170`) is
  illustrative: no key subset of the golden JSON hashes to it (full object → `0xb9929e8149313e4d`). Regenerate in
  FW-C step 3.

## Clarifications 2026-11-13 (pre-1.0)
Gaps found by the pre-BI3 audit; lead accepted all defaults. Format 1.0 + ISA 1.0 unreleased → edits in place, no bump.
Ids: I = ISA gap (here), C = language vs bundle conflict ([framework-language.md](framework-language.md)
§Clarifications). Inline patches: type word / opcode numbers / jumps (§ISA), DESC `arg_schema`, OFIELD, STORE, FMT, CALL
rows, S-a..S-e (§Security review). Dropped `ABS_I` (C1): `abs` = CALL builtin, as vocab rows `abs_i` / `abs_f`.
- I1 type word, I2 handle kind via kind-name string id, I3 dense opcodes (0 invalid), I4 `arg_schema`, I5 OFIELD
  flattening, I6 STORE value kinds: see ISA section.
- `fmt_spec.c3` (`parse_fmt_spec(String) → FmtSpec?`): pure, shared by verifier, VM and FW-C2 `fmt()` check. Owner =
  BI3 (framework-language.md H8); spec string ≤ 5 bytes (S-d).
- Cost: encoder instruction count must equal the language cost rule (C11).

**Verifier rules (BI3)**; each = one fixture, red with its `CheckId` off (`-Mutation`):
- Opcode: id ≥ table size → `UNSUPPORTED`; `since` > stamped minor → `BUNDLE_INVALID` (same as vocab).
- Operands: truncated → invalid; every index < its count (I64/F64 consts, strings, slots, fields, events, builtins);
  PUSH_B only 0 or 1.
- Jumps: target rule above. Every instr reachable (fall-through or jump target). Last reachable instr = RET or END.
- Stacks at joins: equal depth and equal type words.
- Op kind: STORE, EMIT, ARG, END handler-only; RET expression-only.
- L consumed only by CALL `len_l` / `empty_l`. WRAP of an optional invalid. EQ_H needs the same handle kind.
- RET: stack exactly `[result_type]`. END: stack empty. STORE + EMIT ≤ 32.
- DESC: kind ∈ {0, 1}; flags = 0; `off + bytes` checked as u64; declared `instrs` == actual count; actual stack ≤
  `max_stack` ≤ 64; `scope_depth` ≤ 8; `arg_schema` NONE for expressions; `ROW d` < `scope_depth`.
- Ranges: S-a; user: S-b; scratch: S-c.

**New check codes** (appended to step-1 `UI51xx` list; new `CheckId` rows in `format.c3`):
`UI5140` desc · `5141` opcode · `5142` operand · `5143` jump · `5144` stack type / underflow · `5145` stack cap ·
`5146` join · `5147` op illegal for the code kind · `5148` ROW scope · `5149` result type · `5150` instrs / bytes ·
`5151` unreachable or falls off the end · `5152` fmt spec · `5153` type word · `5154` effects (STORE / EMIT cap, arg
schema).

## Implementation notes — step 1 (container core)
Files: `framework/bundle/{format,bytes,strings,sections}.c3`, one module `fw::bundle` (std only; CRC =
`std::hash::crc32`, IEEE, stdlib, not engine `src/assets`). Tests `tests/framework/bundle/{main,support}.c3`,
`container/{container_checks,corrupt_cases}.c3`, `strings/strings_checks.c3` (module `fw::tests::bundle_checks`).
Runner `tools/check-framework-bundle.ps1 [-Fast] [-Unchecked] [-Mutation]`; sources = `config/targets.json`
`frameworkTargets.bundle-checks`; `tools/check-portable.ps1` runs it (non-mutation) after the compiler checks.
- API: `read_container(src, allocator, &Container, &Diag) → LoadStatus {OK, BUNDLE_INVALID, UNSUPPORTED,
  OUT_OF_MEMORY}`; `Container.section(id)`, `SectionView.sub(id)`, `SubtableView.record(i)`, `StringTable.get`,
  `ConstTable.get_i64/get_f64`, `Container.free()`. Writer: `StringPool` / `ConstPool` (sort, dedup, remap) →
  `SectionSpec` → `write_container(&ContainerSpec, allocator)`; `restamp_crc`.
- Diag `{status, code, section, sub, record, field}` + text `UI51xx msg`; field = byte offset in record/header; text
  ASCII, `\` and non-printables → `\\` / `\xNN`, ≤ 160 B, no addresses. Codes: 5100 size, 5101 magic, 5102 format
  version, 5103 isa, 5104 header field, 5105 total_length, 5106 features, 5107 kind, 5108 crc, 5110 section table,
  5111 section range, 5112 gap, 5113 unknown required, 5114 subtable dir, 5115 subtable range, 5116 record tail,
  5117 record size, 5120 strings, 5121 UTF-8, 5122 constant, 5130 cap, 5199 OOM.
- Calls taken (step 1):
  - Check order: magic → major → total_length → CRC → minor/isa/features/kind/reserved → header_size. Major before CRC:
    another major may move every field.
  - Section table sits at `header_size` (64 in 1.0); bytes 64..header_size zero else `UNSUPPORTED`. New cap
    `MAX_HEADER_SIZE` 4096, 8-aligned.
  - Canonical layout required: section offsets ascend in id order, subtable offsets ascend in sub_id order → overlap
    check linear. Writer emits exactly that.
  - Nonzero reserved / unknown field (header reserved, header tail, payload `u32 0`, subtable `u32 0`, record tail,
    unknown section flag bit) → `UNSUPPORTED`. Nonzero padding gap → `BUNDLE_INVALID`.
  - Blob subtables (STRS BYTES, CODE BYTES) need rec_size == 1. Sub ids = 1-based in §Sections listing order
    (`KNOWN_SUBTABLES` in `format.c3`). Unknown sub_id in a known section: range + gap checked, never read.
  - Known id the 1.0 writer flags REQUIRED (1-6, 9-15) stored without the flag → `BUNDLE_INVALID` (UI5110; lead call).
  - Subtable rec_size 0 → own check + message (UI5117). Writer refuses an empty spec (`WRITE_INVALID_SPEC`):
    section_count ≥ 1. `StringPool.init` OOM stays sticky; `build()` → `WRITE_OUT_OF_MEMORY`.
  - Open call: STRS allows embedded NUL (valid UTF-8). NUL policy for strings crossing the C ABI as ZString —
    decide in steps 5/8.
  - Writer enforces no caps (pools excepted): FW-C step 7 runs the reader over its own output.
  - `Container` holds fixed `SectionView[32]` × `SubtableView[16]` (~21 KiB); heap-allocate if stack matters.
- Red proof: every check has a `CheckId`; `active(id)` folds to `true` unless built with `-D FW_BUNDLE_MUTATION`
  (`tools/check-framework-bundle.ps1 -Mutation`), which disables one check per fixture and requires the outcome
  (status, code, text) to change. 61 fixtures + the every-prefix sweep (TOTAL_LENGTH off) → 62/62 red. The normal
  build carries no hook.
- Deviation: test target not in `config/targets.json` — R9 (`check-layers.py`) rejects any framework path there, so
  the runner script holds its roots. Lead: fold into the FW-C framework runner.
- Gates (2026-11-13): `-Fast` 151/151 (90 direct + 61 fixtures); `-O1 --safe=yes` 151/151; `-O1 --safe=no`
  151/151; mutation `-O0` + `-O1` 62/62 red; `check-portable -Fast` pass; `check-layers` 0; `tests/tools` 165 OK.

| Security item | Mitigation | Test |
|---|---|---|
| S1 size cap | len > 64 MiB or < 64 rejected before any alloc; copy, then validate the copy | `bundle_oversize_rejected_before_alloc` (tracking allocator: 0 allocations at 64 MiB + 1), `bundle cap 64 MiB accepted`, `bundle_truncated_each_prefix`, same with total_length + CRC restamped (never OK, no leak; safe yes + no), `header_size past end 4096` |
| S2 checked math | `add_u64` / `mul_u64` on every offset, span, table end, constant total | `count_times_size_overflow` (0x2000_0001 × 8 wraps in u32), `offset_plus_len_wrap (len)` + `(u32 wrap)`, `section end = total + 8`, `checked_math` edges |
| S8 diag text | sanitize + bound, numbers only from the reader | `diag_control_chars_escaped`, `diag text bounded`, `utf8 diag text escaped` |
| S11 unknown optional | id not known + REQUIRED clear → bounds-checked, payload never read | `unknown_optional_section_skipped` (0xFF payload), `unknown REQUIRED section` → `UNSUPPORTED`, `known required section without REQUIRED flag` → `BUNDLE_INVALID` |
| OOM | `malloc_try` / `realloc_try`; all-or-nothing free; sticky pool OOM | `read OOM → OUT_OF_MEMORY`, writer OOM at each allocation (strings, constants incl. `build_words`, container) until an allocation-free pass: no leak, `StringPool init OOM` |

## Implementation notes — step 2 (vocab)
Files: `framework/bundle/primitives.json` (data), `framework/bundle/vocab.lock.json` (append-only id record),
`tools/gen-fw-vocab.py` (stdlib, `python -I`) → `framework/bundle/vocab_gen.c3` (committed), hand-written
`framework/bundle/vocab.c3`; module `fw::bundle::vocab` (imports std + `fw::bundle` only). Tests
`tests/tools/test_fw_vocab.py` (45), `tests/framework/bundle/vocab/vocab_checks.c3` (wired in `main.c3`).
`tools/check-framework-bundle.ps1` runs `gen-fw-vocab.py --check` before compiling.
- Tables (rows, 1.0): element 16, attr 19, event 16 (+ typed args), bindable 4 (D6), style_prop 77 (kind, units mask,
  degrade, engine fields), unit 8, state 6, media 3, role 182, a11y_prop 15, builtin 20; 145 nested values (attr enums,
  style keywords, a11y enums), each list with its own ids.
- Row = `{id, name, since?, retired?, …}`. Ids dense, in listing order. `since` = minor that added the row (format
  minor; builtins: ISA minor), non-decreasing by id, ≤ reader minor read from `format.c3`. Removal = `retired: true`
  (id stays valid in bundles; compiler stops emitting it).
- Lock = per id list `[name, since, signature, sets?]` (signature = attr/a11y/bindable type, event args, prop
  kind/degrade, unit/media css, builtin params → result). Lock list must stay a prefix of the current list: reuse,
  reorder, rename, removal, since change, signature change → error. Sets (element `attrs` / `events`, style_prop
  `units`) only grow: removal → error, additions allowed; element `required` only shrinks: a new required attr →
  error (old bundles omit it). Lock sets follow the current rows, so `--check` flags a lock missing an addition.
  `versions` records each table's minor kind (format / isa); a change → error. `frozen.{format,isa}` minors (none yet;
  1.0 unreleased) reject new rows stamped with a frozen minor. Generator appends new rows to the lock; `--check` never
  writes; a malformed lock (entry shape, frozen, versions) → generator error, never a traceback.
- Width caps (encoding operands): builtin ≤ 256 (CALL u8), a11y enum values ≤ 256 (A11Y `u8 live`), every other
  table / value list ≤ 65,536 (u16), since ≤ 255, unit ≤ 32 (u32 mask). Offset / count arrays are `uint`, so a
  list at its cap still emits. Each cap has a committed red test with its edge green: builtin 257, aria-live values
  256 / 257, unit 32 / 33, attr `axis` values 65,536 / 65,537, since 256; each fails with its guard removed.
- `vocab_gen.c3` + `vocab.lock.json` are `eol=lf` (`.gitattributes`): the golden test byte-compares them, and a
  `core.autocrlf=true` checkout otherwise gets CRLF (golden red on such a clone before the attribute, green after).
- Engine drift (names as data, D22; files read as text): `engine_enums` maps alias → `path#Enum`. Table/row `mirror`
  → active names == kebab of the engine enum (role table ↔ `Role`, aria-live values ↔ `Live`). Every `engine`
  `Enum.MEMBER` (style fields, cursor/align/… keywords, listener kinds, a11y properties) must exist. FW-D may build
  its vocab → engine mapping from these names; ids never carry engine numbers.
- C3 API: `count`, `name`, `find` (binary search over a name-sorted index), `count_at(minor)`, `check(t, value, minor)`
  (≥ reader size → `UNSUPPORTED`; known but newer than the stamped minor → `BUNDLE_INVALID`; else `OK`),
  `values_of` / `value_name` / `find_value` / `check_value`, `element_has_attr/event`, `prop_allows_unit`,
  `uses_isa_minor`. `check_value` on a row without a value list: attr / a11y → `BUNDLE_INVALID` (an enum type is fixed
  by the row's signature, never gains a list), style_prop → `UNSUPPORTED` (may gain keywords in a later minor).
  `element_has_*` / `prop_allows_unit` return false for ids past their tables (no unchecked index). Generated
  per-row constants (`vocab::ROLE_CHECK_BOX`) + parallel arrays; name collisions between row constants and arrays
  fail generation.
- Red proof:
  - Python: every guard has a mutation on a fresh temp copy of the committed files → generator exit 1 with the named
    message: swapped element ids (reordered), swapped `display` keywords (nested reorder), new name on `tooltip`'s id
    (reused), popped builtin (removed), enum attr → string (list removed + meaning), swapped `scroll` args (meaning),
    since past reader minor, new row in a frozen minor, id gap, duplicate name, lexical, unknown reference, unknown
    unit/degrade, decreasing since, constant collision, stale `vocab_gen.c3`, missing lock, since moved with the
    reader minor raised (lock guard alone), element attr / event removed, new required attr, style unit removed,
    degrade changed, table version changed, malformed lock entries / versions, cap overflows (see width caps). Drift:
    engine `CHECK_BOX` → `CHECKBOX` (renamed-role fixture red both ways), added engine role, `Field.WIDTH` rename,
    `Live` member removed, `CursorStyle.POINTING_HAND` rename, listener enum renamed. Retire + append makes the renamed
    role green again. The 11 review-fix guards failed against the pre-fix generator + lock.
  - C3 bounds: `element_has_attr/event(0xFFFF_FFFF, …)`, `prop_allows_unit(PROP_COUNT, …)` and value-less rows per
    table are direct checks.
  - Golden: delete output + lock, regenerate twice → byte-identical to the committed files.
  - C3: with `status_for` comparisons loosened (`>` / `minor + 1`) and the generated `ELEMENT_SORTED` / `ELEMENT_ROLE`
    tampered, the suite failed 19 checks (rule edges, newer-vocab per table, round trip, sorted index, cross refs);
    restored → green.
- Calls taken (step 2):
  - Extra tables beyond the step list: `attr` (element attribute schema with types + required, needed by ATTR/BIND
    PROP and load check 7), `unit` (OP `unit` byte; 0 = none), `state` (COND STATE bit). Style keywords + attr enum
    values numbered per owner row.
  - Event args, attr enum values (`axis`, `placement`, `dismiss`), `text-overflow` `ellipsis-start/-middle`, pointer/key
    event set on layout boxes are first proposals where FW-B names no values: review before 1.0 freezes.
  - Builtins numbered per typed overload (`min_i`/`min_f`, `len_s`/`len_l`); round/floor/ceil f64 only (FW-B: f64 →
    f64); `f64() i64() str() has fmt()` are opcodes, not CALL builtins. Numbered by ISA minor (ISA minor = new builtin,
    §Versioning).
  - Style props = longhands only (shorthands expand at compile time). ✗ rows without a U4 degrade (transform, blend,
    filter, z-index, …) and partial values (`baseline`, `space-around` on `justify-content`) stay out → later minor.
  - `primitives.json` holds no initial styles yet (FW-B `:161`); they need the STYL encoding (step 6).
  - Event args snake_case (`offset_x`, `payload_str`, …), unlike kebab vocab names: handlers read them as
    expression identifiers, and expression identifiers have no `-`.
  - Roles: every engine role is allowed for authors in 1.0 (role table mirrors `Role` whole). `unknown` is reserved
    for the engine; author use → compile warning later (FW-C3), not a vocab rule.
- Open call: no per-(element, attr) / per-(element, event) / per-(prop, unit) `since` yet. Today a set addition is
  only stamped by the added row's own `since`; adding an existing attr to an element in minor N lets a bundle stamped
  N-1 use it unflagged. Needs a pairing `since` (or a per-minor set snapshot in the lock) before the first set
  addition after 1.0 freezes.
- Deviation: no `config/targets.json` / `check-portable` wiring (fw/c1 owns framework target wiring). `tools/check.ps1`
  runs `tests/tools` (includes `--check` on the repo) but not the C3 suite; lead folds the runner in.
- Gates (2026-11-13, after review fixes): `-Fast` / `-O1 --safe=yes` / `-O1 --safe=no` 348/348 (151 step 1 + 197
  vocab); mutation `-O0` + `-O1` 62/62 red; `tests/tools` 210 OK; `check-layers` 0; `check-portable -Fast` pass.
  `test_fw_vocab` 45/45 on a `core.autocrlf=true` clone.

## Implementation notes — step 3 (ISA + encoder + verifier)
Files: `framework/bundle/isa.c3` (opcode table `OPS`, CODE DESC codec, type words, `CodeBuilder`, `disasm`),
`framework/bundle/verify.c3` (`verify_code`, `check_desc_ranges`, `DescClaims`, `VerifyScratch`),
`framework/bundle/fmt_spec.c3` (`parse_fmt_spec`); `format.c3` gains `UI5140-5154` + 57 `CODE_*` `CheckId` rows.
Module `fw::bundle` (imports std + `fw::bundle::vocab`). Tests `tests/framework/bundle/verify/`: `verify_checks.c3`
(test env, direct checks), `rule_cases.c3` (79 fixtures), `examples.c3` (Counter + QuickSettings),
`fuzz_codes.c3` (property + fuzz), `golden/{counter,quick_settings}.txt` (LF; `tests/framework/** -text`).
- API:
  - `OPS[op]` = `{name, operands, pops, pushes, kinds, since}`, `OP_COUNT` 54 (0 = invalid); `instr_bytes`, `is_jump`.
  - `CodeDesc` + `decode_desc` / `encode_desc` (24 B); `type_word(base, ref, optional)`, `type_opt`, `TYPE_*`.
  - `CodeBuilder`: `init` / `reset` / `free`, `emit(op, a, b)`, `label` / `jump(op, l)` / `bind(l)`, `raw`,
    `finish() → CodeOut? {bytes, instrs, max_stack}`. It counts instrs and tracks depth on both jump paths. Misuse is
    sticky (underflow, unbound label, label depth disagreement, > 4096 labels / instrs, > 32 KiB) → `finish` fails. It
    never checks types.
  - `disasm(code, &ByteBuf)`: `pppp  NAME operands`, pc in decimal. Jumps print `+off -> target`, CALL prints the
    builtin name, type words print as hex. Unknown opcode → `.byte 0xNN`, truncated → `.trunc`. Never reads past the
    code.
  - `verify_code(code_bytes, index, &desc, &CodeEnv, &VerifyScratch, &Diag) → LoadStatus`.
  - `CodeEnv` = what step 5 resolves from the code's single user:
    - minors, comp, const counts, `StringTable`
    - component slot types + kinds
    - bundle records (field ranges + type words), EVNT arg ranges
    - own event range, row depth + row record per depth
    - `want_kind` / `want_result` / `want_arg_schema`: what the user expects (EXPR + property type for BIND /
      derived SLOT, HANDLER + the ONEV event's schema). Step 5 fills them from the real user, never from the DESC.
  - `check_desc_ranges(descs, code_len)` (S-a + caps); `DescClaims.init/claim/free` (S-b, called by step 5).
- Diag location: DESC field → sub DESC (1) + byte offset in the record. Instr → sub BYTES (2) + absolute offset in
  CODE BYTES. Record = DESC index.
- Calls taken (step 3; spec gaps → documented defaults):
  - Operand scopes: SLOT / STORE u16 = component-local slot index. EMIT u16 = component-local event (`own_event_first
    + ev`; ≥ own count → `UI5142`). FIELD / OFIELD u16 = field index inside the record. ARG u8 = index into the
    handler's resolved `arg_schema` args.
  - DESC ↔ user match: kind ≠ `want_kind` → `UI5140`; expression `result_type` ≠ `want_result` → `UI5149`; handler
    `arg_schema` ≠ `want_arg_schema` → `UI5154`. Without it a self-consistent DESC naming pointer_down (7 args) on a
    0-arg ONEV would let `ARG 6` read past the real args.
  - DESC kind > 1 and nonzero flags → `UNSUPPORTED` (reserved-value convention of step 1). DESC `comp` ≠ its user's
    component → `UI5140`.
  - DESC `scope_depth` deeper than the user's rows → `UI5148`. Handler `result_type` ≠ 0 → `UI5149`.
  - Opcode 0 → `BUNDLE_INVALID`; ≥ 54 → `UNSUPPORTED`; `since` > stamped ISA minor → `BUNDLE_INVALID`.
    - No 1.0 op has `since` > 0, so the since fixture calls the shared rule `op_status_for` directly.
    - CALL checks the builtin with `vocab::check(BUILTIN, b, isa_minor)`.
    - Vocab `arg_schema` events use `format_minor` (`UNSUPPORTED` past the table, `UI5154`).
  - STORE target not an own `@state`, or of an L / M type → `UI5142` (operand rule). EQ_O on an R / L / M word →
    `UI5144`. PUSH_NONE / EQ_O with a non-optional word → `UI5153`.
  - LIST builtin params (`len_l`, `empty_l`) accept a non-optional L or M word. Every other use of L / M (RET, WRAP,
    EMIT args, ops) → `UI5144`.
  - Join rule: a jump records its stack at the target. A later jump or the fall-through must match it (`UI5146`). An
    instr after JMP / RET / END with no pending jump → `UI5151`.
  - Actual stack ≤ DESC `max_stack` (not ==); the encoder emits the exact max.
  - 4097 instrs: DESC cap (`UI5150`) first. If that check is disabled, the decode scratch bound stops at 4096 with its
    own text. That bound is not a `CheckId`, so it can never be turned off.
  - Cost rule, depth reading (language §Clarifications says "max over i of (i + depth(argᵢ))"):
    - Branch operands (`&&`, `||`, `??`, ternary) all start at the base depth: depth = max of the operand depths.
    - Interpolation = left-fold CAT: depth = max(d₀, 1 + dᵢ).
    - Handler statements: STORE = value + 1; EMIT = args + 1, depth like a call; `if` = cond + JF + then (+ JMP +
      else).
    - The exact per-form list now sits in framework-language.md §Clarifications, Cost rule (FW-C2 implements it).
  - FMT spec grammar: `d` `,d` `x` `X` `0Nd` (N 1..64) `.Nf` `.N%` (N 0..64), no leading zeros. `x` / `X` take i64
    only. Empty spec → parse error (`UI5152`).
- Not wired into load yet: step 5 builds the `CodeEnv` per user (incl. `want_*` from the real user) and claims
  DESCs; step 8 runs `check_desc_ranges`. Until then the verifier runs only from tests.
- Order (S-a): `check_desc_ranges` must pass before any `verify_code`. `verify_code` re-checks its own slice with
  `add_u64`, but contiguity, total cover and the DESC / byte caps live only in `check_desc_ranges`.
- Red proof:
  - Every rule fixture runs in the `-Mutation` build with its own check disabled; the outcome (status, code, text)
    must change, nothing may leak, nothing may trap → 79/79 red (+ 62/62 step-1 fixtures).
  - The mutation build also disables each of the 57 verifier checks in turn under 10,000 fuzzed codes → no trap.
  - Fixture coverage check: every `CODE_*` `CheckId` has at least one fixture.
  - Goldens: the first run (no golden) failed with the actual text written to `build/`; the text was reviewed, then
    copied.
  - Property test vs encoder: with `CodeBuilder.jump` not counting its instr, `-Fast` goes 526 passed / 14 failed
    (property check, 3 example cost checks, builder test, golden, 3 fixtures); restored → green.
- Property: random well-typed codes from a fixed seed, all checked against the independent cost-rule count + depth;
  each must verify OK, and `max_stack − 1` must fail with `UI5145`.
  - Expressions: B / I / F / S / S? / I?, ternary, `&&` `||` `??`, interpolation, fmt, CALL over every vocab builtin
    whose params are scalar or LIST.
  - Also ARG (handlers bound to an own 2-arg event), OFIELD, EQ_F, R? / H? optionals (WRAP, PUSH_NONE, HAS, EQ_O).
  - Handlers: STORE / EMIT (incl. re-emitted args) / if / if-else.
  - Every opcode 1..53 appears in the generated set (asserted).
  - Sizes: 50,000 at `-O1`, 5,000 at `-O0`; largest code 215 instrs.
- Fuzz (own xorshift, fixed seeds):
  - Random codes: mostly known opcodes with small operands, plus raw bytes. DESC fields are random (kind, max_stack,
    scope, flags, result word, comp, arg_schema; instrs mostly the real count).
  - Mutated codes: set / flip / opcode / insert / delete / truncate, 1-4 edits on the 21 examples + 75 generated codes.
  - Every case also randomises the code offset in the blob and short blobs.
  - Counts: 1e6 + 1e6 at `-O1`; 1e5 + 1e5 in `-Fast` (`-O0`, chosen by `env::COMPILER_OPT_LEVEL`).
  - Determinism: a re-run of each seeded prefix gives the same outcome hash. Hashes are equal between `--safe=yes`
    and `--safe=no`.
  - All of UI5140-5154 are reached; OK verdicts too.
- Gates: `check-framework-bundle.ps1` `-Fast` / default / `-Unchecked` 551/551 (61 corrupt + 79 verifier
  fixtures); `-Mutation` 62/62 + 79/79 red + 57 × 10,000 no trap. Fuzz `-O1`: random 1e6 → 17 OK, max 71 µs
  (unchecked 17 µs), hash `6dea7c276c48c2e7`; mutated 1e6 → 2175 OK, max 234 µs (unchecked 105 µs), hash
  `962520b960d9a118`. Max times vary by run (timer noise; earlier runs 78-133 µs). Property 50,000 codes (12,464
  handlers), largest 215 instrs. `test_fw_vocab` 46 OK, `tests/tools` 265 OK (pre-fix run), `check-layers` 0,
  `check-portable -Fast` pass, `git diff --check` clean.
- Red proof for the review fixes: the 4 new fixtures (3 DESC ↔ user, list EMIT arg) are red under `-Mutation`; the
  builder operand checks on the old `isa.c3` → `-Fast` 547 passed / 4 failed (u8, u16, no-operand, CALL past table).
- Deviation: none left. Encoder count == cost rule for every example and property code; statement costs now in the
  language doc.

| Security item | Mitigation | Test |
|---|---|---|
| S-a ranges | DESC `off` must equal the previous end; last end == CODE BYTES length (u64 `add_u64`); DESC count ≤ 1,048,576, bytes ≤ 16 MiB before the walk | `desc range gap`, `desc ranges short of blob`, `desc count over cap` (1,048,577 zero records), `code bytes over cap`, S-a direct checks |
| S-b one user | `DescClaims` bitset, one claim per DESC, index < count | `desc second user`, claim out of range, zero-DESC claims, claims OOM |
| DESC ↔ user | kind, result word, arg_schema must equal the user's `want_*` | `desc kind differs from user`, `desc result differs from user`, `arg_schema 7-arg vocab, user 0 args` |
| S-c scratch | one `malloc_try` of 1.01 MiB (`snap` 4096 × 64 u32 + instr starts + depths) per load, reused; per-code state on the stack (64-slot stack, 16 args) | `scratch_bound` (tracking allocator: 1 allocation for all 21 examples), scratch OOM, uninitialised scratch refused |
| S-d fmt | spec string > 5 bytes rejected before parsing; parser reads only within the string | `fmt spec 6 bytes`, `fmt spec does not parse`, grammar table (12 good, 16 bad) |
| S-e type word | unknown base / reserved bits → `UNSUPPORTED`; ref range per base; `L?` / `M?` invalid; checked for DESC `result_type` and every PUSH_NONE / EQ_O operand | 9 type-word fixtures |
| bounds | every index checked before use (consts, strings, slots, fields, events, args, builtins, ROW, jumps). Operand bytes proved by decode before any read. Every env lookup is guarded again (`at < len` → poison) | operand fixtures; fuzz with checks off |
| u64 math | `off + bytes` and DESC range ends via `add_u64`; env range `first + i` in `ulong` | `desc slice past blob`, fuzz `d.off` random u32 |
| no recursion, loops advance | decode: `pc += size ≥ 1` or stop; interpretation: one forward pass `k++` (jumps are forward-only); jump lookup = binary search; EMIT pops ≤ 255; args ≤ 16 | fuzz max ≤ 234 µs per code at `-O1` (runs vary), < 50 ms asserted. Worst case (reviewer, `-O1` safe): 4096 instrs, depth 64, JMP chain ≈ 163 µs / code → ≈ 225 ms for a 16 MiB bundle of such codes |
| checks disabled never trap | poison word `0xFFFF_FFFF` for unknown types; hard stack bound 64 under the DESC cap; decode scratch bound 4096 | mutation build: 79 fixtures + 57 × 10,000 fuzzed codes |

## Edits for lead (with this doc)
- `ROADMAP.md:80` tick FW-BD on approval; add box "FW-BD impl steps 1-6, 8 (framework-bundle.md, B7)"; FW-C box notes
  that step 8 = this doc's step 7.
- `framework-language.md:99-103` (B2), `:367` (B9). `framework-contract-draft.md:108` (B3).
  `framework-abi.md:136,153,170` (B12). `accessibility.md:66` (B6).
