# Native framework contract — DRAFT

2026-11-12. Implementation proposal for review, not an approved API freeze.
**2026-11-13: Svelte authoring, QuickJS and script sections superseded by
[framework-direction.md](architecture/framework-direction.md) (no JavaScript;
Razor-flavored markup; C++/C3 hosts first).** ABI, store, bundle/VM, reload and
first-slice sections remain the working base.
This document elaborates [product direction](product-direction.md) and the
[supplied design](reference/native-ui-framework-design.md); it does not supersede
SPEC.md, ROADMAP.md or the [Windows gate](windows-framework-gate.md).

## Sequence and implementation boundary

Finish and exercise the feature-complete Windows core prototype before pivoting
implementation to this runtime. Contract drafting may proceed alongside Windows
closure. Other OS execution follows the first Windows framework slice; the full
GPUI cross-platform backlog remains. An exhaustive global lexical/API audit is
not a prerequisite for that pivot.

Rendering, text, retained elements, checked Taffy layout, entities and effects are
existing foundations. Dynamic typed slots, bundle loading/template patching,
native expression VM, versioned C API, compiler, reload and QuickJS integration
are largely unimplemented product layers. Existing entity typing and frame
dependency capture do not establish these contracts. Retain working Taffy and
lifetime machinery instead of restarting from the reference's Clay proposal.

## C ABI, ownership and failures

Propose `ui_get_api(major, caller_size, out_table)` as the sole discovery symbol.
The returned function table starts with major/minor, byte size and capability
bits. Descriptors carry byte size; additions are append-only within a major.
Reject unsupported major versions, short required descriptors and unavailable
capabilities explicitly. Specify fixed-width integers, enum values, alignment and
calling convention in a generated C header; never expose C3 optionals, slices,
compiler layouts, Win32 pointers or wgpu structures through this ABI. Native C3
wrappers provide typed handles, values, slices, optionals and scoped macros.

Every fallible call returns a status and initializes output handles to invalid.
Statuses distinguish invalid argument, stale handle, wrong thread, type/schema
mismatch, missing import, unsupported feature, exhausted budget and callback/VM
failure. A caller-buffer diagnostic query copies UTF-8 details and source
location; correctness never depends on a global last-error string.

Handles identify app, resource kind, slot and generation. App storage must remain
alive until its children and callbacks are released. Owning references require
explicit clone/release; take operations invalidate the supplied owner wrapper.
Assignment does not retain, moves are not compiler-enforced, and weak upgrades
are checked. Optimized builds retain lifetime/alias checks. These conventions do
not establish memory safety, OS sandboxing or Arc-style sharing.

UTF-8 setters copy input before return. String/list/record replacements use
copy-on-write backing where useful; no mutable backing pointer escapes. Reads
either copy to caller storage or return an explicit scoped borrowed view with an
epoch token, invalid after scope end or mutation. Accessors check that epoch;
hosts must not retain raw view pointers. Invalid UTF-8 is rejected. All runtime
mutation and releases occur on the owning main thread; worker results arrive as
copied messages through an explicit queue.

Handler registration copies its signature and retains the registration, not the
host's context allocation. Argument views last only through the callback; returned
values are copied before return. Unregister prevents future dispatch; context
cleanup runs once after an active invocation returns. Nested event dispatch and
recursive flush return a reentrancy error; callback writes join its transaction.
Native callbacks return explicit errors, with no unwinding across the C boundary.

## Store, dependencies and retained patches

Schemas use stable qualified names and types: bool, i64, finite f64, UTF-8 string,
record, keyed list and registered opaque handle; optionality is explicit. No
implicit numeric/string coercion. Host business objects stay host-owned; published
slot values are engine-owned copies. Native data and handlers register under
manifest names such as `vortex.player` and `vortex.equip`, with checked signatures.

An explicit batch stages writes, validates types, then commits atomically. Handler
return ends its batch; queued native writes coalesce before the next scheduled
update. Equal values do not dirty subscribers. Binding dependencies are statically
enumerated by bytecode; derived values form a validated DAG. Reject dependency
cycles at load/reload, with names in the diagnostic. Effects run after commit;
their writes schedule another bounded update, never recursive evaluation.

Evaluate only dirty derived values and bindings, in dependency order. A staged
patch combines text/property changes, conditional mount/unmount and keyed list
insert/remove/move/update. Keys are unique typed scalar IDs; duplicates reject
the batch. Reordering preserves surviving node identity, focus and local state.
Removed nodes detach subscriptions and run cleanup once. Ancestor layout/paint
invalidation may still propagate; unrelated bindings must not re-evaluate.
Host updates, input binding and patches require no JS per frame.

## Bundle and VM validation

Propose a little-endian bundle with magic, format major/minor, total length,
section directory and required-feature bits. Indexed tables hold UTF-8 names,
schemas/defaults, imports/signatures, constants, styles/tokens, source maps,
template operations, expressions and optional script. No serialized pointers.
Version the expression instruction set separately. A checksum detects accidental
corruption; it does not authenticate a bundle.

Validate lengths with checked arithmetic, section overlap, indices, UTF-8, types,
import resolution, stack effects, branch targets and resource limits before mount.
Template operations cover create, static property, binding, conditional, keyed
repeat and child mount/projection; unsupported operations fail explicitly.
Expressions permit typed loads, field access, arithmetic/comparison, short-circuit
logic, select, concatenation and a small deterministic builtin table. Disallow
native calls, JS calls, mutation and backward branches in binding bytecode.

Initial configurable ceilings, provisional: 64 MiB bundle, 16,384 slots, 100,000
mounted nodes, 64 VM stack values, 4,096 instructions per expression evaluation,
1 MiB resulting string and, per update, 4,000,000 units + 32 MiB arena (configurable per app desc;
framework-bundle.md B3). Account list expansion and allocations separately; exceeding any limit reports the
responsible binding.
Stage store and tree changes together. Validation, evaluation or allocation
failure discards that transaction and retains the last committed UI; malformed
initial mount leaves no partial component. Suspend a repeatedly failing update
until new input or explicit retry. External host side effects cannot be rolled
back; diagnostics must distinguish their failure from transactional UI rollback.

## Authoring, styles and optional scripts

Pin the TypeScript compiler's Svelte parser version. Support an explicitly tested
subset: declared `$state`/`$derived`, text interpolation, conditional blocks, keyed
each blocks, native event handlers, `bind:value`, child components and projection.
Ambiguous null/empty initializers require annotations. Resolve imports solely
against a build manifest of qualified store, handler and component names;
runtime does not search arbitrary modules. Diagnostics include source ranges,
expected types and whether a script dependency would be introduced.

Compile component-scoped classes, compound classes, bounded descendant selectors
and hover/active/focus/disabled variants into copied native style values. Define
deterministic source-order precedence; reject unsupported selectors/properties
and `!important`. Typed global tokens support theme replacement; reject missing
tokens and token cycles. Theme changes dirty dependent styles. Existing layout
and text semantics remain authoritative. Dynamic backdrop blur requires ordered
sampling/compositing, clipping and explicit solid fallback; a static blurred
bitmap is not evidence of that capability.

Native bindings must never silently fall back to JS. Unsupported expressions
produce a diagnostic requiring an explicitly scripted handler/effect or future
script-binding opt-in; the first slice rejects script bindings. QuickJS loads only
when a mounted component declares script, with a versioned engine/compiler match.
Script accesses store proxies and registered native handlers through checked
signatures; missing handlers, exceptions and budget exhaustion are observable.
Bound execution/memory and release component contexts on unmount. QuickJS limits
are resource controls, not a security sandbox; native callbacks retain host powers.

## Reload and host embedding

Reload validates a candidate off to the side. Preserve slots only when qualified
component path, stable slot name and full type/schema match. Initialize added
slots; drop removed slots; diagnose incompatible resets. Preserve keyed children
only with matching component/schema identity. Successful swap unmounts replaced
nodes, cancels their subscriptions/tasks and runs cleanup once before new script
effects. Failed reload keeps the committed tree/store/script generation. Cleanup
cannot undo external side effects and must report failures without double cleanup.

The current desktop Host owns window/device creation per window. Initially expose
app/window/mount lifecycle over that boundary. Keep scene generation distinct from
platform window ownership. Host-provided/shared GPU devices, surfaces, compositor
embedding and game render-pass integration are future adapters using versioned
opaque interfaces, explicit resource ownership and synchronization contracts;
they must not leak platform/wgpu ABI into the initial public API.

## First slice and acceptance evidence

A C host and C3 wrapper load one hand-authored bundle: native counter handler,
editable text input, conditional content, stable keyed list and theme-token switch.
No compiler or script engine is needed. Observe binding evaluation counters to
prove changes update only dependent bindings, including native batched updates.

Required tests cover ABI negotiation, malformed bundles, wrong-thread/stale-handle
errors, copied/expired string views, schema mismatch, transaction rollback, derived
cycles, VM limits, duplicate keys, reorder identity/focus and exactly-once unmount
cleanup. Run real Windows input/resize and optimized ownership regressions;
record executed checks separately from deferred IME/accessibility qualification.

Measure declared hardware/build/DPI: startup, modules, idle wakes/CPU, total
private/working-set/GPU memory, and interaction/frame distributions including host
and native bridges. Later compare scripted and script-free runs. 144 Hz, interaction
CPU below 1 ms and effectively idle CPU remain draft goals, not passed criteria.
VeryaOS and Vortex custom screens are later distinct design proofs using their own
licensed fonts/assets, themes and material fallbacks; this slice is no fidelity claim.

## Provisional decisions to confirm

1. Function-table ABI negotiation and descriptor evolution policy.
2. Initial schema types, finite-number rule and typed key representation.
3. Static dependency DAG and post-commit effect scheduling.
4. Default resource ceilings and failure suspension/retry policy.
5. Exact authoring/style subset and explicit script fallback policy.
6. QuickJS packaging/version coupling and execution limits.
7. Reload identity/reset rules and cleanup-error handling.
8. First external-device/surface adapter after the owned-window slice.

These are review choices, not blockers to ongoing Windows completion.
