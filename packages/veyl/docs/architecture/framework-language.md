# Framework language — FW-B markup, expressions, styles, tokens (PROPOSAL)

Status: proposal 2026-11-13 (research lane). Not an approved language freeze. Inputs: F1-F17
([framework-direction.md](framework-direction.md)), FW-A [framework-abi.md](framework-abi.md) (value slots, list models,
metadata JSON, schema hash), [precedents](../research/framework-precedents.md) DSL recs, [contract draft](../framework-contract-draft.md)
§Bundle and VM validation + §Authoring styles, [product-direction](../product-direction.md) design table, Lumen reference
`docs/reference/veryaos/{tokens/tokens.json,docs/Materials.md,docs/Shell.md}`. Bundle bytes + ISA + VM = FW-D.
Wording: **value slot** = typed cell crossing the ABI (FW-A). **Content slot** = markup projection point (`@slot`).

## Problem
- F2/F3/F8/F12/F13/F16 fix only the direction. FW-C needs one exact grammar, type rules, diagnostics, and style/token semantics.
- Style compiler target exists, with gaps. `style::Refinement` = typed field bitmask with merge/inherit
  (`src/ui/style/values.c3:23,99`, `merge.c3:84,90`), applied by `Element.refine` (`style/element.c3:99`).
  Gaps: state styling limited to `hover_bg`/`pressed_bg`/`focus_ring` (`elements/tree.c3:186-191`); no shadow field in
  Refinement (Element setter only, `tree.c3:175`); no transitions, transforms or backdrop blur; text cascade design-only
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
| Tokens | `.tokens.json` | DTCG-shaped JSON (`$type`/`$value`) + `$modes` extension (D12). One file set per theme family |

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
          | "on:" EVENT "=" "\"" stmts "\"" | "@bind:" PROP "=" "\"" ID "\"" | "ref=" STRING ;
ifblk     = "if" "(" expr ")" "{" template "}" [ "else" ( "{" template "}" | "@" ifblk ) ] ;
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
  element/child event args. Caps: 32 statements, nesting 4.
- Content slots: `<slot/>`, `<slot name="x"/>`; caller passes children or `<fill slot="x">…</fill>` (D2).

## Expression language
- Types: `bool`, `i64`, `f64` (always finite), `string` (UTF-8), `T?`, records (field read only), `list<R>`/`model<R>` (only
  in `@foreach`, `len`, `empty`), `handle<K>` (opaque asset/plugin handle; equality and `has` only). No implicit coercion.
- Literals: `true false none`, `42 0x2A 1_000`, `1.5 1e-3`, `"…"` with `\n \t \" \\ \u{…}` escapes (≤ 64 KiB).
- Precedence low → high: `?:` (right) · `??` (right) · `||` · `&&` · `== !=` · `< <= > >=` · `+ -` · `* / %` ·
  unary `! -` · postfix `.f`, `?.f`, call. `&&`/`||`/`?:`/`??` short-circuit. `+` on string×string concatenates;
  string×number = error (use `str()` or interpolation). Equality same-type only; no ordering on strings/records.
- Optionals: `T?` used as `T` = `UI2104`. Use `x ?? d`, `x?.f` (→ optional), `has(x)`. No flow narrowing in v1 (D4).
- Interpolation in text and attribute strings: `Hi @user.name`, `@(n:,d)`. Spec mini-language: i64 `d ,d 0Nd x X`;
  f64 `.Nf .N%`; strings none. N ≤ 64. Invariant output (`.` decimal, `,` grouping); locale later (D16). bool → `true`/`false`.
- Builtins (fixed, deterministic, pure; additions need decision entry, F3):
  `min max clamp abs round floor ceil` (num) · `f64(i) i64(f) str(x)` · `len empty trim contains starts_with ends_with`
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
  Over 4096 instructions or 64 stack values → compile error `UI2501`, not a runtime limit.

## Type checking + diagnostics
Pipeline: parse → resolve imports (manifest names only, no search path) → declarations → expressions → template schemas
(built-ins, plugins via metadata JSON, child `.uix`) → styles/tokens → deps.
Diagnostic = `{code, severity, file, byte range, line:col-line:col, message, related[], fix?}`, JSON for LSP/overlay.
Codes: `UI1xxx` syntax, `UI2xxx` types/kinds, `UI3xxx` template/a11y, `UI4xxx` styles/tokens, `UI5xxx` runtime
(VM-reported, mapped back through source maps). Samples:
- `UI2101` type mismatch; `UI2104` optional used as T; `UI2201` write to derived/prop.
- `UI2301` @bind target; `UI2401` derived cycle (names the chain); `UI3101` @foreach key missing/not scalar.
- `UI3201` unknown attribute; `UI3301` interactive element without accessible name.
- `UI4101` unsupported CSS property (names its support-table row); `UI4102` unsupported selector;
  `UI4201` missing token; `UI4202` token cycle; `UI4203` token type mismatch.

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
| `text` `image` `icon` | `src` handle, `fit` | — | label/shaped/styled text, `picture` (`tree.c3:181,192-209`) |
| `button` | `disabled` | `click` | `on_click`/`focusable`/`enabled` (`tree.c3:188-190`) |
| `text-input` | `@bind:value`, `placeholder`, `multiline`, `max-length`, `disabled` | `input` `commit` `focus` `blur` `key-down` | `text_input.c3:7` Controller; F17 upstream port |
| `scroll` | `axis`, `@bind:offset-x/-y` | `scroll` | `scroll_y/x` (`tree.c3:224-226`), `Tree.scroll_by` (`scroll.c3:28`) |
| `virtual-list` | `row-height` (required v1), `overscan` | — | `uniform_list.c3:59`; variable heights later (`variable_list.c3:42`) |
| `popover` | `@bind:open`, `anchor` ref, `placement`, `dismiss=outside\|escape\|both\|none` | `dismiss` | `anchored.c3:7` + deferred priority (`deferred.c3:7,14`) |
| `focus-scope` | `trap`, `restore`, `autofocus` | — | `Tree.push_focus_trap` (`focus_scopes.c3:44`) |
| `drag-source` / `drop-target` | `payload` (i64\|string), `kind` | `drag-start` `drag-enter` `drag-leave` `drop` | `on_drag/on_drop` (`drag.c3:4-6`); value payloads need work |
| `tooltip` | `text` or children, `delay-ms`, `placement` | — | element-level tooltip lands with W1.5A; markup primitive needs work |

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
    name. Name from `aria-label`, `aria-labelledby`, or own static/interpolated text descendants.
  - `UI3303`: `image`/`icon` without `aria-label` or `aria-hidden`.
  - `UI3304`: role `switch`/`check-box` without `aria-checked`.
  - `UI3305`: name expression that can be empty → warning.
- Engine builds the tree from these values (design `accessibility.md`; FW-F proves minimal UIA tree). Spec scope = markup +
  diagnostics only.

## Styling
**Cascade.** Layers low → high: design-system `.css` → component `<style>` → utilities (D8). Within a layer: specificity
(class/pseudo = 1, type = 0.1), then source order. No `!important`. No `dark:` variant: themes only via tokens. Classes known
statically (`class="…"` literal + `class:x` toggles) → matched rules per element known at compile time.

**Selectors.** Allowed: type (`text`), `.a`, `.a.b`, descendant ` `, child `>`, ≤ 3 compounds, scoped to own template
(D15). Pseudo-classes: `:hover :active :focus :focus-visible :focus-within :disabled`. Rejected (`UI4102`): `*`, `#id`,
attribute, `+ ~`, `:not :has :nth-*`, `::before/::after`, cross-component selectors. Media:
`@media (prefers-reduced-motion: reduce)`, `(prefers-contrast: more)`, `(prefers-reduced-transparency)` only.

**Compile target.** Element → style program = base `Refinement` + ordered `(condition mask, Refinement)` entries.
Conditions: interaction states, toggles (own + ancestor `class:`), media prefs. Runtime merges matching entries in order via
`Refinement.merge`. Token-valued fields store token indices, resolved against the active theme table (D10).

### CSS support table (engine state 2026-11-13; one data table drives compiler + this doc)
| Property | Status | Maps to / gap |
|---|---|---|
| `display` flex/grid/block/none, `flex-direction`, `flex-wrap` | ✓ | Container/Wrap (`values.c3:11-12`), `display_none` (`visibility.c3:8`) |
| `flex-grow/shrink/basis`, `gap`/`row-gap`/`column-gap`, `aspect-ratio` | ✓ | `tree.c3:134-143` |
| `align-items/self/content` | ◐ | no `baseline` on Element `Align` (`tree.c3:21`); Taffy has it (`layout/style.c3:12`) |
| `justify-content` | ◐ | start/center/end/space-between; around/evenly in Taffy (`layout/style.c3:13`), missing on `Justify` (`tree.c3:24`) |
| `width/height/min-*/max-*`, `padding`, `margin` (incl. auto) | ✓ | px, rem, %, auto (`layout/style.c3:6-8`, `margins.c3:12`); `em vw vh calc()` ✗ |
| `position` relative/absolute + insets | ✓ | `tree.c3:154-168`; fixed/sticky ✗ |
| `overflow` hidden/clip/scroll/auto | ✓ | `clip`, `scroll_x/y` (`tree.c3:223-226`) |
| `grid-template-*`, `grid-auto-*`, `grid-column/row`, `justify/align-items/self` | ◐ | ≤ 16 tracks, px/rem/%/fr/auto/min/max-content/fit-content (`layout/grid.c3:7-12`); named areas ✗ |
| `background-color` | ✓ | Fill SOLID |
| `background-image: linear-gradient()` | ◐ | angle + 2 stops, sRGB/OKLab (`gradient.c3:6-8`); multi-stop, radial, `url()` ✗ |
| `border-width` (sides), `border-color`, `border-style` | ◐ | one color for all sides; solid/dashed only (`border_dash.c3:5`) |
| `border-radius` (corners) | ✓ | `corners.c3:5`; elliptical ✗ |
| `box-shadow` (list, inset, spread) | ◐ | Element `shadows` (`shadow.c3:5`, blur ≤ 256); no Refinement field → add `SHADOW` |
| `opacity`, `visibility`, `cursor` | ✓ | Refinement OPACITY/VISIBILITY/CURSOR |
| `outline` / focus ring | ◐ | color only (`tree.c3:191`); Lumen `focus-ring` = 2-ring shadow → via `box-shadow` once state shadows exist |
| state styling on any property | ◐ | only hover/pressed bg + focus color today (`tree.c3:186-191`) → needs general conditional Refinement merge |
| `material:` (ours) / `backdrop-filter` | ✗ | no ordered backdrop sampling; window-level Mica/blur only (`window_background.c3:5`); blend-layers B2 → [engine-materials.md](engine-materials.md). Fallback always taken (D9) until E-M M5 ships; not lifted yet |
| `transition` | ✗ | needs style transitions over Timeline/easing/springs (`animation/values.c3:7`, `easing.c3:6`, `spring_values.c3:8`) |
| `transform`/`translate`/`scale`/`rotate` | ✗ | sprites only (`sprite_transform.c3`); "lift 2px" → `position: relative; top: -2px` |
| `mix-blend-mode`, `filter`, `z-index`, `direction`, `writing-mode` | ✗ | designs exist (blend-layers, layout-direction, writing-modes); filter = image grayscale only (`tree.c3:185`) |
| `color`, `font-family/size/weight/style/stretch`, `line-height`, `letter-spacing` | ✓ | TextRefinement (`typography/values.c3:30`), `Font` (`text/font.c3:5-7`) |
| `text-align` (start/center/end), `white-space`, `text-overflow`, `line-clamp` | ✓ | incl. start/middle truncation (`truncation/values.c3:6`); `justify` ✗ |
| `text-decoration`, `font-feature-settings` | ◐ | underline/strike/wavy (TextPaint); features ≤ limit (`features.c3:7`) |
| text inheritance | ◐ | compile-time flattening inside one template; cross-component needs 2A cascade (`text-style-cascade.md`) |
| `text-transform`, `@keyframes`/`animation`, `@container`, width `@media`, custom `--props` | ✗ | later; `@container` engine seam exists (`container_query.c3:11`) |

Values: hex/`rgb()`/`hsl()` colors; px rem % fr ms s deg; `var(--token)` only for tokens (compile-checked).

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
  - `motion` = `{duration, easing, reduced}`.
  - `material` = `{tint, blur, saturate, edge, rim, fallback}`.
- Aliases `{token}`; cycles → `UI4202`; type checked per use site.
- `$modes` axes: `appearance: light|dark` (follows `preferences.c3:6`), `contrast: normal|more` (`high_contrast`, `:9`),
  `transparency: full|reduced` (Lumen Lite; OS preference not read today → needs work). Per-mode values; missing mode → base.
- Theme = token file set. Swap loads a new table at runtime; no recompile, no host change.
- Material policy: engine takes `fallback` (solid tint) when backdrop capability absent, transparency reduced, or blur budget
  exceeded; reports which via inspector + diagnostic. Layout never changes between material and fallback. Fallback
  stays always-taken (D9) until E-M M5 ships (B2 superseded by [engine-materials.md](engine-materials.md)); not
  lifted yet.
- Motion:
  - `transition: <prop> var(--motion-x)` for animatable fields: colors, opacity, shadows, lengths. Lengths re-layout per
    frame → flagged in inspector.
  - Reduced motion (`frame_scheduler.c3:23`) → `reduced` duration (default 0) or cross-fade, as
    `Timeline.sample(reduce_motion)` already does (`timeline.c3:11,18`).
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
    <text class="text-body grow" ref="dnd-label">Do not disturb</text>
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
Token excerpt (`motion-fast`, `frost` illustrative; Lumen reference defines no motion tokens):
```json
{"$schema":"ui-tokens/1","$modes":{"appearance":["light","dark"],"transparency":["full","reduced"]},
 "accent":{"$type":"color","$value":{"light":"#0b7a70","dark":"#3fd0bc"}},
 "motion-fast":{"$type":"motion","$value":{"duration":"120ms","easing":"cubic-bezier(.2,0,0,1)","reduced":"0ms"}},
 "frost":{"$type":"material","$value":{"tint":"{glass-pane}","blur":"{blur-pane}","saturate":1.5,
          "edge":"{glass-edge}","rim":"{rim}","fallback":"{glass-solid}"}},
 "sans":{"$type":"font-family","$value":{"families":["fonts/Geist.ttf"],"fallback":"system"}}}
```
Host (C++): `qs.on_toggled([&](std::string_view id){ net.toggle(id); qs.tiles().update(row_of(id), ...); });`

## Versioning / format bumps
- Source: `@ui MAJOR[.MINOR]` mandatory (`UI1001` if missing). Compiler supports a version set. Minor = additive
  syntax/builtin, gated by declared minor. Major = any semantic change; migration via CLI rewrite (`ui migrate`).
- Metadata JSON (FW-A `format: 1`): additive optional keys `lang`, `content_slots`, `bindables`, `a11y` → minor, no major.
- Tokens: `ui-tokens/1`. Bundle sections (style programs, token table, source maps) + expression ISA versioned in FW-D.
  Bundle records each component's language version.

## Security review point
Bundles stay the runtime trust boundary (FW-D). Compiler, LSP and dev server parse workspace files (possibly untrusted
repos) → FW-C steps 1 and 6 get security review:
- Caps: file ≤ 4 MiB, ≤ 1M tokens, template depth ≤ 64, expression depth ≤ 64, ≤ 256 attributes/element, import depth
  ≤ 32, ≤ 4096 files, token JSON ≤ 4 MiB / depth 32.
- Import paths: relative, inside project root; reject `..`, `\`, `:` as asset names do (`assets/source/names.c3:9-25`).
- Never runs code, never fetches network. Format width ≤ 64.
- Each cap gets a test.

## File map (FW-C)
New:
- `src/framework/lang/{lexer,parser,ast,diag,source_map}.c3`
- `src/framework/lang/{types,builtins,expr_check,template_check,a11y_check,deps}.c3`
- `src/framework/style/{css_parse,support_table,selectors,cascade,utilities,tokens,programs}.c3`
- `src/framework/lang/ir.c3` (logical bundle input)
- `tools/ui/main.c3` (`ui check|build|migrate`; LSP later in FW-F/G)
- `src/framework/lang/primitives.json` (built-in element + a11y schemas, same metadata shape as plugins)

Tests: `tests/framework/lang/{parse,types,template,a11y,deps,css,tokens,cascade,ir}/` (`.uix` corpora + goldens).
Lead-only: `config/targets.json` (`ui` CLI target), runner registration.

Engine follow-ups this spec needs (not FW-C; separate roadmap items): Refinement `SHADOW` + conditional state merge;
`Justify` around/evenly, `Align` baseline; style transitions; element transforms; reduced-transparency preference; tooltip
markup primitive; backdrop blur (B2); text cascade 2A; tree capacity (1.5H; `tree.c3` LIMIT 64 / DEPTH 16).

## Steps (FW-C, one session each; cap 8)
1. [O] Lexer + parser for `.uix` (decls, template, handlers, expressions, `<style>` capture) → AST with byte ranges.
   Security review. Check: parse goldens; every-prefix truncation corpus no crash; each cap ± 1 test.
2. [O] Expression checker: types, optionals, builtins, constant folding, totality fallbacks, static instruction/stack
   bound. Check: typed goldens; negative corpus with expected code + range; `UI2501` at 4097 instructions.
3. [O] Template + interface + a11y checker: element schemas, attribute typing, slot kinds (F13), `@bind`, `@foreach` key,
   handlers, default roles, `UI33xx`. Check: diagnostics corpus; metadata JSON for Counter + QuickSettings equals FW-A
   schema golden; interface hash stable across template-only edits.
4. [O] Dependency graph: read sets, derived DAG, cycles, row scopes, token → element map. Check: graph-dump goldens;
   cycle names the chain; one-slot edit dirties only expected bindings (static count).
5. [S] CSS subset parser + support table as data (rows exactly as above) + selector/property/value validation.
   Check: one test per ✗ row and per rejected selector; support doc generated from the table, diffed.
6. [O] Token loader (types, aliases, modes, materials, motion, fonts incl. `bundled-only`) + Lumen `tokens.json` importer
   + utility vocabulary generation. Security review. Check: Lumen import golden; `UI4201`/`4202`/`4203`; utility
   expansion goldens.
7. [O] Cascade → style programs (layers, specificity, order, condition masks, text flattening, transitions).
   Check: QuickSettings goldens; randomized state sets: compiled merge = reference cascade evaluator.
8. [O] IR lowering + source maps + `ui check/build` CLI + JSON diagnostics. Binary bundle writer follows FW-D format doc
   (if not ready: IR only, writer moves to FW-D step 1). Check: IR goldens for both examples; CLI exit codes; diagnostics
   snapshot.

## Verification
- Every step: focused `-Fast` → optimized with lifetime checks → `check-portable`. New guards shown failing on old code.
- Phase end: full corpora, both examples compile clean, Lumen tokens import.
- FW-F proves runtime claims (dependent-only evals, a11y tree, material fallback). No rendering, IME or a11y qualification
  claimed passed here.

## Risks
- Language creep (QML lesson) → builtin/statement additions need decision entries.
- Static DAG may need runtime tracking → FW-F counters decide.
- CSS familiarity invites unsupported CSS → every ✗ row errors with a hint; table generated.
- Style gaps (transitions, materials, state shadows) block Lumen fidelity → engine follow-ups on roadmap before FW-I.
- a11y name inference can be wrong → `UI3305` warnings + inspector view.

## Open calls (defaults taken)
- D1: `.uix` components, `.css` subset (`@ui 1;`), `.tokens.json`; rename with product name.
- D2: keep `@slot` for content projection; docs say "content slot" vs "value slot".
- D3: saturating i64; `/0`, `%0` → 0; non-finite f64 → 0.0; counters + dev diagnostic.
- D4: no optional narrowing in v1.
- D5: no color/length expression types; dynamic style = class toggles + `style:prop.unit` on numeric fields.
- D6: bindables `text-input.value`, `scroll.offset-x/-y`, `popover.open`; `@state` targets only.
- D7: markup never writes rows or props.
- D8: layers design-system < component < utilities; no `!important`; no `dark:` variant.
- D9: `backdrop-filter` rejected → `material:` with mandatory fallback; fallback always taken until B2 ships
  (until E-M M5 ships; B2 superseded by engine-materials.md; not lifted yet).
- D10: classes resolved at compile time; token values late-bound by index (theme swap without recompile).
- D11: compiler in C3, one `ui` binary (CLI, later LSP/dev server), embeddable in dev runtime.
- D12: DTCG-shaped token JSON + `$modes`; Lumen importer. Unverified: whether DTCG 2025.10 has native modes.
- D13: `@foreach` over `model<R>` only inside `<virtual-list>`.
- D14: `len(string)` counts Unicode scalars; no case-mapping builtins in v1.
- D15: ≤ 3 compound selectors, own template only.
- D16: invariant formatting; locale/i18n decision later.
- D17: font fallback default `system` (F15 revised); strict bundled-only via token/theme flag.
- D18: positive `tabindex` local to nearest focus-scope; tree order otherwise.
