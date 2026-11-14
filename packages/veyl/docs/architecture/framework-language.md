# Framework language — FW-B markup, expressions, styles, tokens

Status: APPROVED by user 2026-11-13 (FW-B); U1-U7 decided as the bracketed defaults (§Decisions).
Inputs: F1-F17
([framework-direction.md](framework-direction.md)), FW-A [framework-abi.md](framework-abi.md) (value slots, list models,
metadata JSON, schema hash), [precedents](../research/framework-precedents.md) DSL recs, [contract draft](../framework-contract-draft.md)
§Bundle and VM validation + §Authoring styles, [product-direction](../product-direction.md) design table, Lumen reference
`docs/reference/veryaos/{tokens/tokens.json,docs/Materials.md,docs/Shell.md}`. Bundle bytes + ISA + VM = FW-D.
Wording: **value slot** = typed cell crossing the ABI (FW-A). **Content slot** = markup projection point (`@slot`).

## Problem
- F2/F3/F8/F12/F13/F16 fix only the direction. FW-C needs one exact grammar, type rules, diagnostics, and style/token semantics.
- Style compiler target exists, with gaps. `style::Refinement` = typed field bitmask with merge/inherit
  (`src/ui/style/values.c3:23,99`, `merge.c3:84,90`), applied by `Element.refine` (`style/element.c3:99`).
  Gaps: state styling limited to `hover_bg`/`pressed_bg`/`focus_ring` (`elements/tree.c3:189-194`; GAP-S); no shadow
  field in Refinement (setter only, `tree.c3:178`; GAP-S4); no transitions (E-T), transforms, backdrop blur (E-M); text
  cascade design-only
  (`text-style-cascade.md`).
- Lumen needs Frost/Clear Glass materials (blur 24/36 px, saturate 1.5/1.8, solid fallback), light/dark tokens,
  hover/pressed/focus states (`Materials.md`, `tokens.json`).

## Goals / non-goals
- Goals: one file kind per concern; typed, total, loop-free expression language; static dependencies; built-in behavior
  primitives (F11); CSS subset + utility classes compiled to Refinement tables; first-class tokens with themes, materials,
  motion; a11y attributes (F16); diagnostics with source ranges; version pragma.
- Non-goals: JS, user functions, loops, host calls in bindings (F1/F3); full CSS/DOM; styled widget catalog (F11);
  locale-aware formatting (later decision); bundle encoding (FW-D); a11y tree/UIA adapter (`accessibility.md`, FW-F).

## File kinds (D1)
| Kind | Ext | Content |
|---|---|---|
| Component | `.uix` | `@ui 1` pragma, header declarations, template, optional `<style>` block (component-scoped) |
| Stylesheet | `.css` | Strict subset, first statement `@ui 1;`. Design-system rules, imported by components |
| Tokens | `.tokens.json` | DTCG-inspired JSON (`$type`/`$value`) + own `$modes` + per-mode value maps, not strict DTCG (D12). One file set per theme |
| Manifest | `ptah.json` | `{"ui":1,"components":[…],"styles":[…],"themes":{name:[files]},"assets":{name:path},"plugins":[metadata]}`; explicit lists, no globs; sole name source for `@import` + assets (D19) |

## Grammar sketch (EBNF-ish; `@` keywords; `//` comments)
```
file      = "@ui" VERSION NL { decl NL } template [ "<style>" css "</style>" ] ;
decl      = "@component" QNAME | "@import" STRING [ "as" ID ] | "@import" "plugin" QNAME [ HEX64 ]
          | "@record" ID "{" { ID ":" type ";" } "}"
          | ("@prop"|"@state") type ID [ "=" constexpr ] [ "bind" "(" ("queue"|"reject") ")" ]
          | "@derived" type ID "=" expr | "@event" ID "(" [ type ID { "," type ID } ] ")"
          | "@slot" ( "default" | ID ) ;
type      = ("bool"|"i64"|"f64"|"string"|ID|"handle<" ID ">"|"list<" ID ">"|"model<" ID ">") [ "?" ] ;
template  = { node } ;
node      = element | text | "@" ifblk | "@" each | interp ;
element   = "<" TAG { attr } ( "/>" | ">" { node } "</" TAG ">" ) ;      // TAG = built-in | imported component | "slot" | "fill"
attr      = ID [ "=" ( STRING | "\"" interp-string "\"" ) ]               // static, typed by element schema
          | "class:" ID "=" "\"" expr "\""                                // class toggle (bool)
          | "style:" PROP [ "." UNIT ] "=" "\"" expr "\""                 // numeric style binding, D5
          | "on:" EVENT "=" "\"" stmts "\"" | "@bind:" PROP "=" "\"" ID "\"" | "id=" STRING ;
ifblk     = "if" "(" expr ")" "{" template "}" [ "else" ( "{" template "}" | ifblk ) ] ;  // } else if (…) {
each      = "foreach" "(" ID "in" ID "key" path ")" "{" template "}" ;   // key mandatory
interp    = "@" path | "@(" expr [ ":" FMTSPEC ] ")" ;  "@@" = literal "@"
stmts     = stmt { ";" stmt } ;  stmt = ID "=" expr | "if" "(" expr ")" "{" stmts "}" [ "else" "{" stmts "}" ]
          | "emit" ID "(" [ expr { "," expr } ] ")" | ID ;                // bare ID = emit ID() with zero args
```
- `@component` qualified name = metadata `component` (FW-A). `@record` shared via `@import "types.uix"`.
- Value slot kinds (F13): `@state` = written by host + inline handlers; `@prop` = parent supplies (host for roots);
  `@derived` = read-only. `list<R>` = FW-A engine-owned keyed list; `model<R>` = host-pulled virtual list.
- `@foreach`: key = field path of type i64|string. Every `@foreach` over one slot uses the same key; it goes into metadata
  `key`. `@foreach` over `model<R>` legal only as single child of `<virtual-list>` (D13).
- `@bind`: target must be own `@state` slot of matching type (prop/derived → `UI2301`). Policy from slot decl (F12; FW-A D6
  default `queue`). Bindables: `text-input.value`, `scroll.offset-x/offset-y`, `popover.open` (D6).
- Handlers: sequential; reads see earlier writes from same handler. All writes join the dispatch transaction (FW-A Batches),
  origin USER. Assign targets = own `@state` only; rows and props immutable from markup (D7). `event.<arg>` gives
  element/child event args (per-event schema in primitives.json). Caps: 32 statements, nesting 4. Handled event stops
  propagation; no event modifiers, no lifecycle events in v1 (D20).
- Content slots: `<slot/>`, `<slot name="x"/>`; caller passes children or `<fill slot="x">…</fill>` (D2).
  `<slot>` children = fallback content. Scoped slots (slot args) LATER.
- Lexical: ID `[A-Za-z_][A-Za-z0-9_]*` (decls, fields, events); TAG/attr/EVENT/PROP kebab `[a-z][a-z0-9-]*`; QNAME =
  dotted IDs. Reserved: `true false none if else foreach in key emit event`. Comments: `//`, `/* */` in decls/exprs/
  handlers; `@* … *@` in template (`//` in text is literal); `/* */` in CSS.
- Text: bare text/interpolation inside a non-`text` element = anonymous `text` child (parent text fields, flattened).
  Whitespace runs → one space; whitespace-only runs between tags dropped; content edges trimmed. Entities:
  `&lt; &gt; &amp; &quot; &#N; &#xH;` only. `@` after a letter/digit is literal (`a@b.c`); `@path` stops at `.` not
  followed by ID.
- Attribute values: exactly one `@path`/`@(expr)` = typed expression; other text with `@` = string interpolation; no
  `@` = static, parsed per element schema (`row-height="32"` → number); valueless = `true`. Directive attrs (`class:`,
  `style:`, `on:`, `@bind:`) hold raw expr/stmts. Inside quotes, expressions lex as tokens: string literals and parens
  nest, closing `"` only at depth 0 (Razor rule, U2).
- `id="x"`: static, unique per component (per row inside `@foreach`); target of `aria-labelledby`/`anchor`; UIA
  AutomationId (`accessibility.md:66`).
- Child components: attrs = child `@prop`s (no default = required, `UI3202`); `on:<event>` binds child `@event`, args
  via `event.<arg>`; no `@bind` on components (D7); `class` on component tags → U3. Event args + record fields =
  scalars, optionals, handles only (FW-A `UiValue`, D15 flattening). Records qualify with the component namespace
  (`demo.Item`). `list<R>` → metadata `"type":"model","mode":"owned"`; `model<R>` → `"mode":"virtual"` (D21).

## Expression language
- Types: `bool`, `i64`, `f64` (always finite), `string` (UTF-8), `T?`, records (field read only), `list<R>`/`model<R>` (only
  in `@foreach`, `len`, `empty`), `handle<K>` (K = `image`/`icon` or plugin kind; equality only, `has` on `handle<K>?`
  only, C5). No implicit coercion except: integer literal types as f64 where f64 expected (D27); lifting `T` → `T?`
  at fixed positions (C2).
- Literals: `true false none`, `42 0x2A 1_000`, `1.5 1e-3`, `"…"` with `\n \t \" \\ \u{…}` escapes (≤ 64 KiB).
- Precedence low → high: `?:` (right) · `??` (right) · `||` · `&&` · `== !=` · `< <= > >=` · `+ -` · `* / %` ·
  unary `! -` · postfix `.f`, `?.f`, call. `&&`/`||`/`?:`/`??` short-circuit. `+` on string×string concatenates;
  string×number = error (use `str()` or interpolation). Equality same-type only; no ordering on strings/records.
- Optionals: `T?` used as `T` = `UI2104`. Use `x ?? d`, `x?.f` (→ optional), `has(x)`. No flow narrowing in v1 (D4).
- Interpolation in text and attribute strings: `Hi @user.name`, `@(n:,d)`. Spec mini-language: i64 `d ,d 0Nd x X`;
  f64 `.Nf .N%`; strings none. N ≤ 64. Invariant output (`.` decimal, `,` grouping); locale later (D16). bool → `true`/`false`.
  `str(f64)` and bare f64 interpolation = shortest round-trip, `.` decimal, no grouping, exponent form outside
  [1e-6, 1e21) (ECMAScript Number::toString; framework-bundle.md B2).
- Builtins (fixed, deterministic, pure; additions need decision entry, F3):
  `min max clamp abs` (i64 or f64, same type; `clamp` lo > hi → hi, B2) · `round floor ceil` (f64→f64 only, C6;
  `round` = half away from zero; i64 arg → `UI2101`, write `f64(i)`) ·
  `f64(i) i64(f) str(x)` · `len empty trim contains starts_with ends_with`
  (string; `len` = Unicode scalars, D14) · `len empty` (list/model) · `has` · `fmt(x, "spec")` · `plural(n, one, other)`.
- Totality (D3): every well-typed expression yields a value, never traps.
  - i64 `+ - *`, unary `-` saturate to i64 range.
  - `x / 0`, `x % 0` → 0.
  - f64 NaN/±inf results → 0.0.
  - `i64(f)` truncates toward 0, saturates, NaN → 0.
  - Each fallback bumps a per-binding counter + dev-overlay diagnostic (`UI5001`).
  - Resource limit exceeded (1 MiB string result) = only runtime failure: binding keeps last value, transaction
    discarded, `VM_FAILED` names the binding (contract §Bundle).
- Static cost: no loops, no recursion → compiler computes each expression's instruction count + stack depth.
  Over 4096 instructions or 64 stack values → compile error `UI2501`, not a runtime limit. Counting = normative
  cost rule (§Clarifications, Cost rule); unit = one code (expression or whole handler, C10).

## Type checking + diagnostics
Pipeline: parse → resolve imports (manifest names only, no search path) → declarations → expressions → template schemas
(built-ins, plugins via metadata JSON, child `.uix`) → styles/tokens → deps.
Diagnostic = `{code, severity, file, byte range, line:col-line:col, message, related[], fix?}`, JSON for LSP/overlay.
Codes: `UI1xxx` syntax, `UI2xxx` types/kinds, `UI3xxx` template/a11y, `UI4xxx` styles/tokens, `UI5xxx` runtime
(VM-reported, mapped back through source maps). Samples:
- `UI2101` type mismatch; `UI2104` optional used as T; `UI2201` write to derived/prop.
- `UI2301` @bind target; `UI2401` derived cycle (names the chain); `UI3101` @foreach key missing/not scalar.
- `UI3201` unknown attribute; `UI3202` missing required prop; `UI3301` interactive element without accessible name.
- `UI4101` unsupported CSS property (names its support-table row); `UI4102` unsupported selector;
  `UI4201` missing token; `UI4202` token cycle; `UI4203` token type mismatch.

Recovery: parser resyncs at decl/element/statement boundaries; ≤ 100 diagnostics per file, then `UI1999`. Codes live in
one registry table, never reused. Warnings fail `build` only with `--deny-warnings`.

## Reactivity
- Every binding (text, attribute, class toggle, `style:`, `@if` condition, derived) has a static read set. Ternary and
  short-circuit read the union of both branches.
- Derived values form a DAG; cycle = compile error.
- After commit: evaluate dirty nodes in topological order, each at most once; equal results stop propagation (equal-value
  cutoff). Inline handlers are the only markup effects.
- `@foreach` row scope: per-row bindings depend on row fields and/or outer slots. Row edit (`list_update`, `model_changed`
  range) dirties only that row's row-field bindings. Outer-slot change dirties that binding in materialized rows only
  (virtual list: visible + overscan).
- `@if` false → subtree unmounted: bindings detached, child instances destroyed, child `@state` reset. Key move keeps node
  identity + focus (FW-A).
- Theme/token change dirties only style programs using the changed tokens (static token → element map).
- FW-F counters prove dependent-only evaluation; static DAG is a bet needing evidence (precedents Risks).

## Built-in elements (F11 primitives + base)
| Element | Attributes / bindables | Events | Engine today |
|---|---|---|---|
| `box` `row` `column` `grid` | layout via classes | pointer, key | `Element` + Taffy (`tree.c3:116-226`) |
| `text` `image` `icon` | `src` (manifest asset name or `handle<K>`), `fit=contain\|cover\|fill` | — | label/shaped/styled text; `picture` + `ImageFit` (`tree.c3:26,184,195`) |
| `button` | `disabled` | `click` | `on_click`/`focusable`/`enabled` (`tree.c3:191-193`) |
| `text-input` | `@bind:value`, `placeholder`, `multiline`, `max-length`, `disabled` | `input` `commit` `focus` `blur` `key-down` | `text_input.c3:7` Controller; F17 upstream port |
| `scroll` | `axis`, `@bind:offset-x/-y` | `scroll` | `scroll_y/x` (`tree.c3:227-229`), `Tree.scroll_by` (`scroll.c3:28`) |
| `virtual-list` | `row-height` (required v1), `overscan` | — | `uniform_list.c3:59`; variable heights later (`variable_list.c3:42`) |
| `popover` | `@bind:open`, `anchor` ref, `placement`, `dismiss=outside\|escape\|both\|none` | `dismiss` | `anchored.c3:7` + deferred priority (`deferred.c3:7,14`) |
| `focus-scope` | `trap`, `restore`, `autofocus` | — | `Tree.push_focus_trap` (`focus_scopes.c3:44`) |
| `drag-source` / `drop-target` | `payload` (i64\|string), `kind` | `drag-start` `drag-enter` `drag-leave` `drop` | `on_drag/on_drop` (`drag.c3:4-6`); value payloads need work |
| `tooltip` | `text` or children, `delay-ms`, `placement` | — | element tooltip exists (`interactivity.c3`, 1.5A); markup primitive needs work |

Initial styles (UA-sheet equivalent, primitives.json): `row` flex row; `column`, `box` flex column; `grid` grid;
`button` flex row, items center; `scroll` clip + scroll on `axis`. Text fields inherit inside one template
(compile-time flattening).

Plugins (FW-A) add elements under qualified tags (`<vendor.knob>`) with the same metadata schema.

## Accessibility attributes (F16)
- Every element accepts `role`, `aria-label` (expr), `aria-labelledby` (ref), `aria-description`, `aria-checked`
  (bool|`mixed`), `aria-expanded`, `aria-selected`, `aria-disabled` (`disabled` implies it), `aria-value` / `-min` / `-max` /
  `-text`, `aria-live` (`off|polite|assertive`), `aria-hidden`, `tabindex` (`-1` = programmatic only; `0` = tree order;
  positive = local order inside nearest focus-scope). Values are typed expressions, dirty like any binding.
- `role` vocabulary = engine role enum names (`src/accessibility/values.c3:24`, AccessKit-shaped), kebab-cased (`switch`,
  `check-box`, `list-item`, `tab`, `dialog`, …). Unknown role = `UI3302`.
- Default roles: `button`→button, `text-input`→text-input (multiline → multiline-text-input), `scroll`→scroll-view,
  `virtual-list`→list (rows list-item), `popover`→dialog when it is a `focus-scope trap`, else group, `tooltip`→tooltip,
  `image`→image, `text`→label, layout boxes→generic-container (pruned when no semantics).
- Compile-time rules:
  - `UI3301`: interactive element (button, text-input, `on:click` owner, focusable, interactive role) with no computable
    name. Name from `aria-label`, `aria-labelledby`, or text descendants of name-from-contents roles
    (accessibility.md A4).
  - `UI3303`: `image`/`icon` without `aria-label` or `aria-hidden`.
  - `UI3304`: role `switch`/`check-box` without `aria-checked`.
  - `UI3305`: name expression that can be empty → warning.
- Engine builds the tree from these values (design `accessibility.md`; FW-F proves minimal UIA tree). Spec scope = markup +
  diagnostics only.

## Styling
**Cascade.** Layers low → high: design-system `.css` → component `<style>` → utilities (D8). Within a layer: specificity
(class/pseudo = 1, type = 0.1), then source order. No `!important`. No `dark:` variant: themes only via tokens. Classes known
statically (`class="…"` literal + `class:x` toggles) → matched rules per element known at compile time.

**Selectors.** Allowed: type (`text`), `.a`, `.a.b`, descendant ` `, child `>`, lists `a, b`, ≤ 3 compounds, scoped to
own template (D15). Pseudo-classes: `:hover :active :focus :focus-visible :focus-within :disabled`; on a non-subject
compound only `:hover`/`:active` (engine group_hover/group_active, `api-gaps-w15.md:52`). ≤ 32 condition entries per
element (`STATE_STYLE_LIMIT`) else `UI4106`. Rejected (`UI4102`): `*`, `#id`, attribute, `+ ~`, `:not :has :nth-*`,
`::before/::after`, cross-component selectors. Media: `@media (prefers-reduced-motion: reduce)`,
`(prefers-contrast: more)`, `(prefers-reduced-transparency: reduce)` only.

**Compile target.** Element → style program = base `Refinement` + ordered `(condition mask, Refinement)` entries.
Conditions: interaction states, toggles (own + ancestor `class:`), media prefs. Runtime merges matching entries in order via
`Refinement.merge`. Token-valued fields store token indices, resolved against the active theme table (D10). Interaction
conditions → engine `Element.state_styles` (GAP-S S1/S2); toggles + media → FW-D picks entries, re-resolves on change.

### CSS support table (engine state 2026-11-13; one data table drives compiler + this doc)
| Property | Status | Maps to / gap |
|---|---|---|
| `display` flex/grid/block/none, `flex-direction`, `flex-wrap` | ✓ | Container/Wrap (`values.c3:11-12`), `display_none` (`visibility.c3:8`) |
| `flex-grow/shrink/basis`, `gap`/`row-gap`/`column-gap`, `aspect-ratio` | ✓ | `tree.c3:134-143` |
| `align-items/self/content` | ◐ | no `baseline` on Element `Align` (`tree.c3:21`); Taffy has it (`layout/style.c3:12`); E-CSS adds BASELINE (flex rows) |
| `justify-content` | ◐ | start/center/end/space-between; around/evenly in Taffy (`layout/style.c3:13`), missing on `Justify` (`tree.c3:24`); E-CSS adds both |
| `width/height/min-*/max-*`, `padding`, `margin` (incl. auto) | ✓ | px, rem, %, auto (`layout/style.c3:6-8`, `margins.c3:12`); `em vw vh calc()` ✗ |
| `position` relative/absolute + insets | ✓ | `tree.c3:154-168`; fixed/sticky ✗ |
| `overflow` hidden/clip/scroll/auto | ✓ | `clip`, `scroll_x/y` (`tree.c3:226-229`) |
| `grid-template-*`, `grid-auto-*`, `grid-column/row`, `justify/align-items/self` | ◐ | ≤ 16 tracks, px/rem/%/fr/auto/min/max-content/fit-content (`layout/grid.c3:7-12`); named areas ✗ |
| `background-color` | ✓ | Fill SOLID |
| `background-image: linear-gradient()` | ◐ | angle + 2 stops, sRGB/OKLab (`gradient.c3:6-8`); multi-stop ≤ 16, radial, ≤ 8 layers = E-CSS; `url()` ✗ |
| `border-width` (sides), `border-color`, `border-style` | ◐ | one color for all sides (per-side = E-CSS); solid/dashed only (`border_dash.c3:5`) |
| `border-radius` (corners) | ✓ | `corners.c3:5`; elliptical ✗ |
| `box-shadow` (list, inset, spread) | ◐ | Element `shadows` (`shadow.c3:5`, blur ≤ 256); Refinement `SHADOW` = GAP-S4 (≤ 4 per refined style) |
| `opacity`, `visibility`, `cursor` | ✓ | Refinement OPACITY/VISIBILITY/CURSOR |
| `outline` / focus ring | ◐ | color only (`tree.c3:194`); Lumen `focus-ring` = 2-ring shadow → via `box-shadow` once state shadows exist |
| state styling on any property | ◐ | today hover/pressed bg + focus color (`tree.c3:189-194`); GAP-S S1-S3 `state_styles` = general conditional merge |
| `material:` (ours); `backdrop-filter` rejected | ✗ | E-M M1-M5 ([engine-materials.md](engine-materials.md) §2): `Element.material`, Refinement bit 40; today window-level DWM only (`platform/window_background.c3:5`). Fallback until M5 (D9, U4) |
| `transition` | ✗ | E-T ([engine-css-transitions.md](engine-css-transitions.md) §B): colours, opacity, shadows, corners, lengths; gradients/enums discrete; ≤ 8 per element (U4) |
| `transform`/`translate`/`scale`/`rotate` | ✗ | no element transform; `translate*` px/rem → inset offsets (U7, E-T §B); scale/rotate/% ✗ |
| `mix-blend-mode`, `filter`, `z-index`, `direction`, `writing-mode` | ✗ | designs exist (blend-layers, layout-direction, writing-modes); filter = image grayscale only (`tree.c3:188`) |
| `color`, `font-family/size/weight/style/stretch`, `line-height`, `letter-spacing` | ✓ | TextRefinement (`typography/values.c3:30`), `Font` (`text/font.c3:5-7`) |
| `text-align` (start/center/end), `white-space` (normal/nowrap), `text-overflow`, `line-clamp` | ◐ | incl. start/middle truncation (`truncation/values.c3:6`); `justify`, `pre*` ✗ (`typography/values.c3:11`) |
| `text-decoration`, `font-feature-settings` | ◐ | underline/strike/wavy (TextPaint); features ≤ limit (`features.c3:7`) |
| text inheritance | ◐ | compile-time flattening inside one template; cross-component needs 2A cascade (`text-style-cascade.md`) |
| `text-transform`, `@keyframes`/`animation`, `@container`, width `@media`, custom `--props` | ✗ | later; `@container` engine seam exists (`container_query.c3:11`) |

Values: hex/`rgb()`/`hsl()` colors; px rem % fr ms s deg; `var(--token)` only for tokens (compile-checked).
Shorthands `background`, `border`, `padding`, `margin`, `transition` expand to rows above. Status: ✓ accepted; ◐ listed
subset, rest `UI4101`; ✗ `UI4101` + hint; rows naming an engine box follow U4 until it lands.

**Utility classes.** Generated from the token set + fixed vocabulary, expanded to the same rules in the utility layer:
spacing `p-* px-* py-* m-* gap-*` (space tokens), `w-* h-* min-w-0 grow shrink-0`, `row col wrap items-* justify-* self-*`,
`grid cols-N` (N ≤ 16), `text-<typography token>`, `bg-<color>`, `text-<color>`, `border border-<color>`,
`rounded-<radius>`, `shadow-<shadow>`, `opacity-N`, `truncate`, `hidden`, `material-<material>`. Variant prefixes:
`hover: active: focus: focus-visible: disabled: motion-reduce:`. Unknown utility → `UI4103` with nearest-match hint.

### Tokens (`.tokens.json`, schema `ui-tokens/1`)
- Types: `color`, `dimension`, `number`, `duration`, `easing` (cubic-bezier | `spring{stiffness,damping,mass}`),
  `font-family`, `font-weight`, `typography`, `shadow` (list), `motion`, `material`.
  - `font-family` = ordered bundled font assets + `fallback: "system" | "bundled-only"`. Default `system`: bundled →
    engine chain → OS fonts for uncovered scripts (F15). Theme-level `"$fonts": {"strict": true}` forces bundled-only;
    uncovered script then diagnosed, not silent tofu.
  - `typography` = family + size + line-height + weight + tracking.
  - `motion` = `{duration, easing, reduced, delay?}` → E-T `Transition {delay_ms, duration_ms, reduced_ms, Timing}`.
  - `material` = `{tint, blur, saturate, edge, rim, fallback, elevation?, noise?}` → `ui::Material` (blur = CSS σ px)
    + `border: 1px solid edge` + `box-shadow: rim[, elevation]` (E-M §2; rim kept in fallback, Lumen `Materials.md:35`).
- Aliases `{token}`; cycles → `UI4202`; type checked per use site.
- `$modes` axes: `appearance: light|dark` (follows `preferences.c3:6`), `contrast: normal|more` (`high_contrast`, `:9`),
  `transparency: full|reduced` (Lumen Lite; OS read = E-M M5 `FrameScheduler.reduce_transparency`, absent today).
  Per-mode values; missing mode → base.
- Theme = token file set. Swap loads a new table at runtime; no recompile, no host change.
- Material policy: engine takes `fallback` (solid tint) for E-M reasons REDUCED, CONTRAST, POLICY (UI) or COUNT, POOL,
  SIZE, CPU_ADAPTER, LOST (renderer); reports which via inspector + diagnostic. Layout never changes (E-M §5).
  Fallback stays always-taken (D9) until E-M M5 ships ([engine-materials.md](engine-materials.md)); not lifted yet.
- Motion:
  - `transition: <props|all> <var(--motion-x) | duration [easing] [delay]>`, ≤ 8 per element; animatable set = E-T §B;
    cubic-bezier x1,x2 ∈ [0,1] else `UI4204`. Lengths re-layout per frame → flagged in inspector.
  - Reduced motion (`frame_scheduler.c3:23`) → token `reduced` duration (default 0 = instant, no frames; E-T C-T2).
    Cross-fade LATER (engine has none).
  - Frames requested only while a transition runs; idle = no wakes.

## Example — Lumen Quick Settings (`lumen/QuickSettings.uix`)
```
@ui 1
@component lumen.QuickSettings
@import "lumen/base.css"
@record Tile { id: string; label: string; detail: string?; icon: handle<icon>; on: bool }
@prop  list<Tile> tiles
@prop  i64 active_count            // host-computed: counting rows would need a loop (F3 escape valve)
@state bool dnd = false            // host observes via on_change (origin USER)
@derived string summary = active_count == 0 ? "All off" : str(active_count) + " on"
@event toggled(string id)
@event details(string id)

<column class="qs material-frost p-5 gap-4" role="dialog" aria-label="Quick Settings">
  <row class="items-center justify-between">
    <text class="text-subtitle">Quick Settings</text>
    <text class="text-caption text-ink-muted" aria-live="polite">@summary</text>
  </row>
  <grid class="cols-3 gap-2">
    @foreach (t in tiles key t.id) {
      <row class="tile" class:on="t.on">
        <button class="tile-main" role="switch" aria-checked="@t.on" on:click="emit toggled(t.id)">
          <icon src="@t.icon" aria-hidden/>
          <column class="grow min-w-0">
            <text class="text-body-strong truncate">@t.label</text>
            @if (has(t.detail)) { <text class="text-caption truncate sub">@(t.detail ?? "")</text> }
          </column>
        </button>
        <button class="chevron" aria-label="@("Open " + t.label + " settings")" on:click="emit details(t.id)">
          <icon src="chevron-right" aria-hidden/></button>
      </row>
    }
  </grid>
  <row class="items-center gap-3">
    <text class="text-body grow" id="dnd-label">Do not disturb</text>
    <button class="switch" class:on="dnd" role="switch" aria-checked="@dnd" aria-labelledby="dnd-label"
            on:click="dnd = !dnd"><box class="knob"/></button>
  </row>
</column>

<style>
.qs { width: 360px; border-radius: var(--radius-2xl); }
.tile { border-radius: var(--radius-lg); background: var(--surface-raised); color: var(--ink);
        transition: background-color var(--motion-fast); }
.tile:hover { background: var(--surface-hover); }
.tile:active { background: var(--surface-pressed); }
.tile.on { background: var(--accent); color: var(--on-accent); }
.tile.on:hover { background: var(--accent-hover); }
.tile .sub { color: var(--ink-muted); }
.tile.on .sub { color: var(--on-accent); }
.tile-main:focus-visible, .chevron:focus-visible { box-shadow: var(--focus-ring); }
.switch { width: 40px; height: 22px; padding: 2px; border-radius: var(--radius-pill); border: 1px solid var(--line-strong); }
.switch.on { background: var(--accent); border-color: var(--accent); justify-content: end; }
.knob { width: 16px; height: 16px; border-radius: var(--radius-pill); background: var(--ink); }
.switch.on .knob { background: var(--on-accent); }
</style>
```
Token excerpt + host line: [framework-language-examples.md](framework-language-examples.md).

Canonical Counter (`demo/Counter.uix`; metadata = FW-A golden `framework-abi.md:168-174`):
```
@ui 1
@component demo.Counter
@record Item { id: i64; name: string }
@state i64 count = 0
@derived string label = "Count: " + str(count)
@state string title bind(queue)
@prop model<Item> items
@event clicked()

<column class="gap-2 p-4">
  <text-input @bind:value="title" aria-label="Title"/>
  <text class="title">@label</text>
  @if (count > 10) { <text class="warn">Big</text> }
  <virtual-list row-height="24">@foreach (item in items key item.id) { <row>@item.name</row> }</virtual-list>
  <button on:click="clicked">Add</button>
</column>
```

## Versioning / format bumps
- Source: `@ui MAJOR[.MINOR]` mandatory (`UI1001` if missing). Compiler supports a version set. Minor = additive
  syntax/builtin, gated by declared minor. Major = any semantic change; migration via CLI rewrite (`ptah migrate`).
- Metadata JSON (FW-A `format: 1`): additive optional keys `lang`, `content_slots`, `bindables`, `a11y` → minor, no major.
- Tokens: `ui-tokens/1`. Bundle sections (style programs, token table, source maps) + expression ISA versioned in FW-D.
  Bundle records each component's language version.

## Security review point
Bundles stay the runtime trust boundary (FW-D). Compiler, LSP and dev server parse workspace files (possibly untrusted
repos) → FW-C steps 1 and 6 get security review:
- Caps: file ≤ 4 MiB, ≤ 1M tokens, template depth ≤ 64, expression depth ≤ 64, ≤ 256 attributes/element, import depth
  ≤ 32, ≤ 4096 files, token JSON ≤ 4 MiB / depth 32, manifest ≤ 1 MiB / depth 32, ≤ 100 diagnostics/file.
- Import paths: relative, inside project root; reject `..`, `\`, `:` as asset names do (`assets/source/names.c3:9-25`).
- Never runs code, never fetches network. Format width ≤ 64.
- Each cap gets a test.

## File map (FW-C)
New (framework layer, modules under `fw` only, R1; K5 `two-track-plan.md:233`):
- `framework/compiler/lang/{lexer,parser,ast,diag,source_map,manifest}.c3`
- `framework/compiler/lang/{types,builtins,expr_check,template_check,a11y_check,deps}.c3`
- `framework/compiler/style/{css_parse,support_table,selectors,cascade,utilities,tokens,programs}.c3`
- `framework/compiler/lang/ir.c3` (logical bundle input)
- `framework/cli/main.c3` (`ptah check|build|migrate`; LSP later in FW-F/G)
- `framework/bundle/primitives.json` (built-in element + a11y schemas + initial styles, plugin metadata shape; shared
  by compiler + runtime, framework-bundle.md B9)

Compiler imports no engine module (D22): support table names engine fields as data, FW-D maps them;
`tools/check-support-table.py` (stdlib, `python -I`) diffs names vs `src/ui/style/values.c3:23`.

Tests: `tests/framework/compiler/{parse,types,template,a11y,deps,css,tokens,cascade,ir}/` (`.uix` corpora + goldens).
Lead-only: `config/targets.json` (`ptah` CLI target, framework layer; R9), runner registration.

Engine follow-ups this spec needs (not FW-C; separate roadmap items): Refinement `SHADOW` + conditional state merge;
`Justify` around/evenly, `Align` baseline; style transitions; element transforms; reduced-transparency preference; tooltip
markup primitive; backdrop blur (E-M); text cascade 2A; tree capacity (1.5H; `tree.c3` LIMIT 64 / DEPTH 16).

## Steps (FW-C, one session each; cap 8)
1. [O] Lexer + parser for `.uix` (decls, template, handlers, expressions, `<style>` capture) → AST with byte ranges.
   Security review. Check: parse goldens; every-prefix truncation corpus no crash; each cap ± 1 test.
2. [O] Expression checker: types, optionals, builtins, constant folding, totality fallbacks, static instruction/stack
   bound (cost rule, §Clarifications; must equal ISA encoder count), handler statements (component-local: assign
   own `@state`, emit own `@event`, `if`; H1). Check: typed goldens; negative corpus with expected code + range;
   `UI2501` at 4097 instructions / stack 65 (per code unit, handler = one unit).
3. [O] Template + interface + a11y checker: element schemas, attribute typing, slot kinds (F13), `@bind`, `@foreach` key,
   handlers, default roles, `UI33xx`. Check: diagnostics corpus; metadata JSON for Counter + QuickSettings equals FW-A
   schema golden; interface hash stable across template-only edits.
4. [O] Dependency graph: read sets, derived DAG, cycles, row scopes, token → element map. Check: graph-dump goldens;
   cycle names the chain; one-slot edit dirties only expected bindings (static count).
5. [S] CSS subset parser + support table as data (rows exactly as above) + selector/property/value validation.
   Check: one test per ✗ row and per rejected selector; support doc generated from the table, diffed.
6. [O] Manifest + token loader (types, aliases, modes, materials, motion, fonts incl. `bundled-only`) + Lumen
   `tokens.json` importer + utility vocabulary generation. Security review. Check: Lumen import golden;
   `UI4201`/`4202`/`4203`; utility expansion goldens.
7. [O] Cascade → style programs (layers, specificity, order, condition masks, text flattening, transitions).
   Check: QuickSettings goldens; randomized state sets: compiled merge = reference cascade evaluator.
8. [O] IR lowering + source maps + `ptah check/build` CLI + JSON diagnostics + bundle writer per `framework-bundle.md`
   (U5; if doc absent: IR only, writer → FW-D step 1). Check: IR goldens for both examples; CLI exit codes; diagnostics
   snapshot.

## Verification
- Every step: focused `-Fast` → optimized with lifetime checks → `check-portable` + `check-layers` (E-L2). New guards
  shown failing on old code.
- Phase end: full corpora, both examples compile with no errors (U4 warnings allowed), Lumen tokens import.
- FW-F proves runtime claims (dependent-only evals, a11y tree, material fallback). No rendering, IME or a11y qualification
  claimed passed here.

## Risks
- Language creep (QML lesson) → builtin/statement additions need decision entries.
- Static DAG may need runtime tracking → FW-F counters decide.
- CSS familiarity invites unsupported CSS → every ✗ row errors with a hint; table generated.
- Style gaps (transitions, materials, state shadows) block Lumen fidelity → engine follow-ups on roadmap before FW-I.
- a11y name inference can be wrong → `UI3305` warnings + inspector view.

## Decisions (user approved all bracketed choices 2026-11-13)
- U1 Names: keep `@ui`, `.uix`, `UIxxxx`, `ui-tokens/1`; CLI + manifest `ptah` / `ptah.json` [yes].
- U2 Expression attrs: Razor `"…"`, expression-aware lexing [yes] | Svelte `{…}` | single-quoted inner strings.
- U3 `class`/`class:` on component tag: forwarded to child root, parent rules above child's own [yes] | reject.
- U4 Rows waiting on an engine box: accept + `UI4104` + degrade (transition → instant, material → fallback, state
  shadow → base) [yes]; E-CSS rows without faithful degrade stay `UI4101` | strict for all.
- U5 `framework-bundle.md` (sections, ISA, caps) written now by research lane; FW-C step 8 ships writer [yes] | IR only.
- U6 Tokens: own DTCG-inspired `ui-tokens/1` + Lumen importer; strict DTCG import/export LATER [yes] | strict DTCG.
- U7 `translate*()` px/rem → inset offsets summed at compile time [yes] | `UI4101` + hint.

## Open calls (defaults taken)
- D1: `.uix` components, `.css` subset (`@ui 1;`), `.tokens.json`, `ptah.json` manifest (U1).
- D2: keep `@slot` for content projection; docs say "content slot" vs "value slot".
- D3: saturating i64; `/0`, `%0` → 0; non-finite f64 → 0.0; counters + dev diagnostic.
- D4: no optional narrowing in v1.
- D5: no color/length expression types; dynamic style = class toggles + `style:prop.unit` on numeric fields.
- D6: bindables `text-input.value`, `scroll.offset-x/-y`, `popover.open`; `@state` targets only.
- D7: markup never writes rows or props.
- D8: layers design-system < component < utilities; no `!important`; no `dark:` variant.
- D9: `backdrop-filter` rejected → `material:` with mandatory fallback; fallback always taken until E-M M5 ships
  (lead lifts then).
- D10: classes resolved at compile time; token values late-bound by index (theme swap without recompile).
- D11: compiler in C3, one `ptah` binary (CLI, later LSP/dev server), embeddable in dev runtime (U1).
- D12: DTCG-inspired token JSON + own `$modes`; Lumen importer; strict DTCG LATER (U6; DTCG mode support unverified).
- D13: `@foreach` over `model<R>` only inside `<virtual-list>`.
- D14: `len(string)` counts Unicode scalars; no case-mapping builtins in v1.
- D15: ≤ 3 compound selectors, own template only.
- D16: invariant formatting; locale/i18n decision later.
- D17: font fallback default `system` (F15 revised); strict bundled-only via token/theme flag.
- D18: positive `tabindex` local to nearest focus-scope; tree order otherwise.
- D19: one JSON project manifest, explicit lists; no globs, no search path.
- D20: handled event stops propagation; no modifiers, no lifecycle events in v1.
- D21: `list<R>` = metadata `mode:"owned"`, `model<R>` = `mode:"virtual"` (FW-A §List models adds the key).
- D22: compiler imports no engine module; support table pins engine field names as data; drift script.
- D23: bare text in any element = anonymous `text`; HTML-like whitespace collapse; 5 entities only.
- D24: `ref` folded into `id` (AutomationId + labelledby/anchor target).
- D25: `else if` without `@`; template comments `@* *@`.
- D26: props without default required at child sites; root props start at type zero value.
- D27: integer literals adapt to f64 context; no other coercion.
- D28: no `@foreach` index var, no `+=` in v1; additions = minor version.

## Clarifications 2026-11-13 (pre-1.0)
Spec gaps found by the pre-FW-C2/BI3 audit; lead accepted all defaults. Language + ISA still 1.0 (unreleased), so no
bump. Ids: H = FW-C2 gap, C = language vs [framework-bundle.md](framework-bundle.md) conflict (I = ISA gaps, there).
Bundle side: framework-bundle.md §Clarifications.

**Cost rule** (normative; must equal the ISA encoder's count; FW-C8 asserts equality on every emitted code):
- 1 instruction each: literal, `none`, slot, row, `event.x`, field.
- `!=` = EQ + NOT. `>`/`>=` swap operands (no extra op): emitted r then l into LT / LE, so depth =
  max(d(r), 1 + d(l)). `&&` / `||` / `??` add 1. Ternary adds 2 (JF + JMP).
- Implicit wrap (C2) adds 1. CALL / conversion (`f64`, `i64`) / `has` / `fmt` add 1. `str(string)` adds 0 (identity).
- Interpolation with k parts = parts + (k−1) CAT.
- Every code ends with +1 RET (expression) or +1 END (handler).
- Stack depth = max over i of (i + depth(argᵢ)). Count after constant folding.
- Exact per form (FW-BI step 3; CodeBuilder + property test agree with this list):
  - Leaf (literal, `none`, slot, `event.x` = ARG): 1 instr, depth 1. Row field = ROW + FIELD: 2, depth 1.
    `?.f` = OFIELD: +1, depth unchanged.
  - Calls, binary ops and EMIT args: count = Σ args + ops; depth = max over i of (i + dᵢ).
  - `>` / `>=`: operands emitted swapped (r then l, into LT / LE) → depth max(d(r), 1 + d(l)); count as above.
  - `&&`, `||`, `??`, `?:`: every operand starts at the base depth → depth = max of the operand depths. Count adds
    +1 (AND / OR), +1 (COAL), +2 (JF + JMP).
  - Interpolation = left fold of CAT: count = parts + (k−1) CAT, each non-string part +1 conversion,
    `str(string)` +0; depth = max(d₀, 1 + dᵢ).
  - Unary `!` / `-`, `has`, `fmt`, conversions, implicit wrap: +1, depth unchanged.
  - `!=` = EQ + NOT (+2). `x == none` = PUSH_NONE + EQ_O (+1 leaf, +1 op; depth max(d₀, 2)).
  - Handler statements: assign = value + 1 (STORE). Emit = args (with their wraps) + 1 (EMIT), depth like a call.
    `if` = cond + JF + then; with `else` also + JMP + else. Branch bodies start at depth 0.
  - Handler depth = max over its statements. Handler ends with +1 END, expression with +1 RET.
- `UI2501` when instrs > 4096 or stack > 64, per code unit; a whole handler = one unit (C10).

**FW-C2 gaps**
- H1: handler statements are checked in FW-C2, not FW-C3 (component-local data only): assign own `@state` (`UI2201`
  for prop/derived/row), `emit` own `@event` with typed args, `if` conditions. Child-component events = `UNKNOWN`
  poison type, no diagnostic until FW-C3.
- H2: new codes (registry, never reused):
  - `UI2102` unknown name · `UI2103` unknown field · `UI2105` unknown builtin or bad arity · `UI2106` default not
    constant · `UI2107` format spec does not fit type · `UI2109` unknown type · `UI2110` duplicate name (incl.
    shadowing, H6) · `UI2111` `none` without type context · `UI2112` bad type (`list<i64>`, `list<R>?`).
  - `UI2202` bad assign target · `UI2203` emit unknown event or wrong arity · `UI2204` `event` outside a handler.
  - `UI2502` warning: constant expression hits a fallback · `UI2503` folded string over 1 MiB · `UI2601` bundle cap
    exceeded (static note names the cap) · `UI3103` `@foreach` nesting over 8 (C9).
  - Existing and reused: `UI2101`, `UI2104`, `UI2201`, `UI2501`, `UI1014`.
- H3: float literal that becomes infinite (`1e400`) → reuse `UI1014`. Integer literal in f64 context rounds to nearest.
  i64 MIN cannot be written as a literal (parser rejects it); documented, no fix.
- H4: `Diag.note` was static text only → `Diags` gets an owned, bounded note arena (≤ 160 B per note), so
  "expected i64, found string" prints. Counts toward the same 100-entry cap.
- H5: `@import` has no resolver before FW-C6 (manifest). FW-C2 checks one file + an injected env (imported records,
  `event.<arg>` hook). Real resolution = FW-C6.
- H6: shadowing (row variable reusing a slot name or outer row name) → `UI2110`.
- H7: interpolation semantics:
  - optional → `UI2104`; record, list or handle → `UI2101`; string is itself (`str(string)` = identity).
  - `x` / `X` on negative i64 = two's-complement hex; `0Nd` width includes the sign; `,d` puts the sign before the
    groups; `.Nf` rounds the exact binary value, ties away from zero. A `.Nf` / `.N%` result that rounds to zero
    prints unsigned (`fmt(-0.001, ".2f")` = `0.00`, never `-0.00`); the VM must match.
  - `trim` strips Unicode White_Space.
  - Spec string ≤ 5 bytes (BI3 S-d).
- H8: `fmt()` spec validation calls `fw::bundle::fmt_spec` (BI3 owns it). If BI3 not merged yet, build `fmt()` last.
- H9: C3 std float parse/print is unverified. FW-C2 must check `str(f64)` shortest round-trip (try p = 1..17, parse
  back) against test vectors before relying on std, then ECMAScript layout (B2).

**Conflicts (language vs bundle)**
- C1: `abs` is a builtin only (`abs_i` / `abs_f` via CALL); no `ABS_I` opcode (bundle doc).
- C2: implicit wrap `T` → `T?` allowed at these positions only: assignment (`@state`), call/emit argument, join
  (ternary branches), equality (`T? == T`), default, derived. Costs 1 (cost rule). Nowhere else; operands of
  arithmetic stay `UI2104`.
- C3: `??` right side must be plain `T`; left `T?`; result `T`. For a `T?` result write `has(a) ? a : b`.
  Optional right side → `UI2101`.
- C4: record equality (and list/model) → `UI2101`; compare fields.
- C5: `has` needs `T?` (incl. `handle<K>?`); `has` on a non-optional → `UI2101`.
- C6: `round` / `floor` / `ceil` f64 only (builtin list patched). `min` / `max` / `clamp` / `abs`: i64 or f64.
- C7: `plural(n, one, other)`: n is i64, branches string. Mixed i64/f64 builtin arguments only via D27 literals;
  otherwise `UI2101`.
- C8: interpolation conversions = H7. ISA has STR_B/I/F only; no op for optional / record / handle.
- C9: `@foreach` nesting ≤ 8 (bundle cap) → `UI3103`.
- C10: `UI2501` is per code unit; a whole handler (≤ 32 STORE + EMIT) is one unit.
- C11: checker cost and encoder count must agree (cost rule above); FW-C8 asserts equality on every emitted code,
  until then both sides test against the same table.
