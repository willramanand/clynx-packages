# Provenance: accesskit_windows 0.34.0 (vendored)

| Field | Value |
|---|---|
| Crate | `accesskit_windows` |
| Version | 0.34.0 (exact version selected by the pinned Zed `Cargo.lock`) |
| Registry | `registry+https://github.com/rust-lang/crates.io-index` |
| `.crate` SHA256 | `106c2b961215864d1c2e703ee63269c25c4e80a577ffb2c1017b9c17dcdf83a1` (matches the former `Cargo.lock` checksum and `native/accessibility/pin.json`) |
| Upstream repository | https://github.com/AccessKit/accesskit |
| Upstream commit | `c88605b96d04431f9c3c792464a0f2f253480e94` (`.cargo_vcs_info.json`), path `platforms/windows` |
| License | MIT OR Apache-2.0, copyright The AccessKit Authors |
| Wiring | `[patch.crates-io]` in `native/accessibility/Cargo.toml` |

Extracted byte-for-byte from the checksum-verified `.crate` archive (all archive files kept,
including `Cargo.toml.orig`, `Cargo.lock` and `.cargo_vcs_info.json`). The archive omits root
license files; `LICENSE-MIT` and `LICENSE-APACHE` are copied from
`third_party/accessibility/accesskit_windows-0.34.0/`, which records them from the upstream
commit above (hashes in `third_party/accessibility/provenance.json`). `.gitattributes` in
`native/accessibility/vendor/` keeps these bytes free of line-ending conversion.

## Local changes

Pristine import is commit `d1f8c23`; every local hunk is marked `gpui-c3 local patch` in
source. `git diff d1f8c23 -- native/accessibility/vendor` shows the complete patch.
`gpui-c3` is the former name of this project (now Ptah); the patch markers and the `gpui_c3_*_tests` module names keep it (two-track-plan.md C11).
Threat: any same-user, same-desktop process can drive UIA patterns (UIPI blocks only lower
integrity). A Rust panic inside a COM method cannot unwind across `extern "system"` and
aborts the process (observed `0xC0000409`), and our bridge's `catch_unwind` does not cover
UIA worker threads.

1. **`IValueProvider::SetValue`** (`src/node.rs`, upstream line 1350): replaced
   `value.to_string().unwrap()` with `util::bounded_wide_to_string`, which reads at most
   `MAX_SET_VALUE_UTF16_UNITS + 1` code units of the NUL-terminated `PCWSTR` before any
   conversion/allocation, then `String::from_utf16` (no unwrap). Null, over-length or
   ill-formed UTF-16 → `E_INVALIDARG` and the adapter's rejected-request counter +1; no
   action request is sent. `SysStringLen` is deliberately not used: the parameter is IDL
   `LPCWSTR`, not guaranteed to be a `BSTR`, so reading a length prefix could read out of
   bounds. Note: COM/RPC still marshals the full client string into this process before the
   provider runs; the cap bounds our conversion, allocation and forwarding only.
2. **`MAX_SET_VALUE_UTF16_UNITS = 2048`** (`src/lib.rs`): equals the bridge's 2048-byte
   UTF-8 cap (`packet::REQUEST_TEXT`); the bridge asserts equality at compile time. A string
   within the UTF-8 byte cap never exceeds it in UTF-16 units, so nothing valid is lost.
3. **`RejectedRequests` / `Adapter::rejected_requests()`** (`src/context.rs`,
   `src/adapter.rs`, `src/lib.rs`): shared atomic counter, read by the bridge and added to
   `Status.unsupported`. Local API addition; not part of the upstream proposal's minimum.
4. **Stale pattern getters** (`patterns!` macro, `src/node.rs`): each COM property getter
   now re-checks `is_*_pattern_supported` and returns `UIA_E_ELEMENTNOTAVAILABLE`. A client
   may keep e.g. an `IToggleProvider`/`IRangeValueProvider` after an update removes
   `toggled`/`numeric_value`; `toggle_state()`/`numeric_value()` then `unwrap()`ed `None`.
5. **`client_top_left`** (`src/util.rs`, `src/context.rs`; callers `BoundingRectangle`,
   `ElementProviderFromPoint`, `RangeFromPoint`, `GetBoundingRectangles`): returns
   `Result`; `ClientToScreen` failure (window destroyed while a client still holds a
   provider) → `UIA_E_ELEMENTNOTAVAILABLE` instead of `unwrap()` panic.
6. **Text ranges** (`src/text.rs`): `move_position` uses `count.unsigned_abs()` (client
   `Move`/`MoveEndpointByUnit` with `i32::MIN` overflowed `abs()` under overflow checks) and
   a saturating move count; `CompareEndpoints` maps a `None` `partial_cmp` to
   `E_INVALIDARG`; `GetAttributeValue` propagates a `UiaGetReservedNotSupportedValue` error.
7. **Foreign text ranges** (`src/text.rs` `PlatformRange::range_param`; callers `Compare`,
   `CompareEndpoints`, `MoveEndpointByRange`): upstream cast the client-supplied
   `ITextRangeProvider` with unchecked `as_impl()`, assuming every range in the process is
   AccessKit's. Any other in-process provider (common file dialog, `TaskDialog`, a hosted
   control) breaks that: its object was reinterpreted as `PlatformRange` (type confusion,
   out-of-bounds read). Now `cast_object_ref::<PlatformRange>()` (windows-core 0.62
   `DYNAMIC_CAST_IID` query; a foreign object answers `E_NOINTERFACE`) → `E_INVALIDARG`.
   Test: `text::gpui_c3_foreign_range_tests` (own `#[implement(ITextRangeProvider)]`
   dummy). Against the `as_impl` version `Compare` returns `Ok(FALSE)` and the test fails;
   the other two happen to return `E_INVALIDARG` there only because the dummy's zeroed bytes
   read as a context pointer that differs (undefined behaviour, not a check).
8. **Same-range lock** (`src/text.rs` `Compare`, `CompareEndpoints`): with `other == self`
   upstream took the range's `RwLock` read lock twice in one expression; a second shared
   acquire may block behind a queued writer (std documents recursive read as possibly
   deadlocking). `Compare` now returns `TRUE` for the same object and `CompareEndpoints`
   reads both endpoints under one guard.
9. **Stale range root** (`src/text.rs` `upgrade_range`): `WeakTextRange::upgrade` resolves
   each endpoint's run by id but never checks it is still under the range root. A client
   keeps a range while an update moves that same-id `TextRun` into another text root;
   every later call that compares positions (`GetText`, `Move*`, `CompareEndpoints`,
   `ExpandToEnclosingUnit`, `GetAttributeValue`, `GetBoundingRectangles`) reached
   `accesskit_consumer` `node.rs:980` `parent_and_index().unwrap()` → abort. Now a range
   whose start or end run is not a descendant of its root → `UIA_E_ELEMENTNOTAVAILABLE`.
   Test: `text::gpui_c3_consumer_guard_tests::upgrade_range_rejects_run_moved_out_of_root`.
10. **Bounded text moves** (`src/text.rs` `move_position`, `MAX_TEXT_MOVE_STEPS = 16384` in
    `src/lib.rs`): steps capped at `min(|count|, MAX_TEXT_MOVE_STEPS)`; the loop stops
    (without counting) when a consumer step returns the same position or a character index
    past its run. Upstream `MoveEndpointByUnit(End, Format, i32::MAX)` over two runs with
    different language spun 2^31 no-progress steps (~8-16 min) holding the tree read lock;
    empty-run shapes stored indices past the run (`usize::MAX` after an underflow in
    release). The bridge asserts at compile time that the cap is at least
    `CHARACTERS + NODES + 1` (more steps than a bounded document has positions), so valid
    moves keep upstream counts. Tests: `text::gpui_c3_consumer_guard_tests::move_position_*`
    (no-progress and invalid-index cases under a 10 s timeout).
11. **Unit end inside its run** (`src/text.rs` `move_forward_to_end`): before a trailing empty
    run (a shape the bridge accepts), the end of the previous run is not the document end, and
    the consumer's unit end from there is an index past the empty run. `ExpandToEnclosingUnit`
    and `Move` stored it as the range end, so the next call on that range failed with
    `UIA_E_ELEMENTNOTAVAILABLE` (no panic or hang). Now such an end is replaced by the start
    position (an empty unit). Test: `text::gpui_c3_consumer_guard_tests::move_forward_to_end_stays_in_run`.

## Swept, not changed (reasoning)

Every `unwrap`/`expect`/`panic!`/`unreachable!` in non-test sources was reviewed for reach
from a COM entry point with client-controlled input.

- `fmt::Write` unwraps into `WideString` (`node.rs` name/description/value/aria
  properties, `util.rs` `StrWrapper`, toolkit description, `text.rs` `GetText`):
  `WideString::write_str` is infallible.
- `node.rs` `AriaCurrent::False => unreachable!()`: guarded by the preceding match on
  non-false values.
- `text.rs` `Select`/`ScrollIntoView` `locate_node(..).unwrap()`: the node was just
  resolved from the same locked tree state, so its tree index is mapped.
- `RwLock`/`Mutex` `.unwrap()` (`context.rs` `read_tree`, `platform_nodes`, action-handler
  wrapper; `text.rs` range state): fail only when poisoned by an earlier panic while held.
  Tree writes happen on the owning thread inside our bridge's `catch_unwind` (which faults
  the provider) after the bridge has already validated the update with `Tree::new` under
  `catch_unwind`; the action handler (`Shared::enqueue`) is panic-free and poison-tolerant.
  Not reachable from client input alone. Residual: a poisoned tree lock would turn later
  UIA calls into aborts; making `read_tree` fallible is a wider upstream change.
- `util.rs` SAFEARRAY `panic!`/`try_into().unwrap()`: allocation failure (OOM) or > `i32`
  elements; lengths come from our bounded tree (≤ 256 nodes, 65536 text bytes).
- `util.rs` `UiaGetReservedMixedAttributeValue().unwrap()` (`From` impl, cannot propagate):
  fails only if UIA core cannot return its own sentinel; not client controlled.
- `adapter.rs` `UiaRaiseAutomationEvent`/`UiaRaiseAutomationPropertyChangedEvent`
  `.unwrap()`: run on the owning thread from `QueuedEvents::raise`, inside the bridge's
  `catch_unwind`; not a COM entry point.
- `subclass.rs` panics: `SubclassingAdapter` is not used by the bridge.
- `IRangeValueProvider::SetValue(f64)`: NaN/inf pass through without panic; the bridge's
  `normalize` rejects non-finite numbers (counted unsupported, not queued).
- `ElementProviderFromPoint`/`RangeFromPoint` with NaN/inf coordinates: float math only, no
  panic.

**Fixed:** the former open `as_impl()` type confusion is local change 7.

**Consumer swept (2026-11-13):** `accesskit_consumer` 0.38.0 stays a registry dependency
(not vendored). `docs/reviews/accesskit-consumer-sweep-2026-11-13.md` traces every COM entry
point into it. Guards sit at our choke points instead of patching the consumer:

- D (stale range root → `node.rs:980` unwrap): local change 9.
- C/B2-B4 (count-bounded spins, invalid stored indices): local change 10.
- A (`TextRun` without value → `text.rs:72`/`:696` unwrap) and B1 (empty run before another
  run of the same text root → `backward_to_paragraph_start` never returns, holding the
  tree read lock so the next app update blocks): rejected before any adapter sees the tree
  by the bridge's `model.rs` `validate` — a `TextRun` must carry characters (hence a value)
  and be a leaf, and an empty `TextRun` must be the last run, in preorder, within every
  text-root ancestor (`Label`, `Document`, `Terminal`, text inputs; consumer
  `Node::supports_text_ranges`). Tests in the bridge's `src/tests.rs` project each shape
  and, if accepted, run consumer navigation under a 10 s timeout.
  The C3 editor projection never produces the rejected empty-run shape: it omits each empty
  editor run that a later run follows inside a shared text root (`src/ui/accessibility/semantics_editor_projection.c3`
  `plan_editor_runs`), so only other producers see `INVALID` (→ `PROVIDER_FAILED`).
- Latent, unreachable because the bridge never sets the property: `next_on_line` /
  `previous_on_line` unwraps and cycles, `character_positions` / `character_widths`
  length, `word_starts` truncation and order. Validate before the bridge projects them.
- Residual: `GetText` ignores `maxLength` (bounded by the 64 KiB text cap); release builds
  run without overflow checks; a poisoned tree lock still aborts later calls (above).

**Open (upstream hang risk):** change 8 removes the recursive read lock on the same range;
`MoveEndpointByRange` with `other == self` drops the read guard before taking the write lock,
so it does not recurse. Poisoned-lock `.unwrap()` remains (see above).
