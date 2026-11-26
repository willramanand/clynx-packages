# Draft upstream PR: AccessKit Windows SetValue panic

Status: **not to be sent (user decision 2026-11-13).** Kept as a record of the local patch rationale only; the fix stays vendored. Target repository:
https://github.com/AccessKit/accesskit (`platforms/windows`), against current `main` (our
vendored base is `accesskit_windows` 0.34.0, commit `c88605b96d04431f9c3c792464a0f2f253480e94`).
Before filing, check whether `main` already changed `SetValue` and rebase the diff. Our local-only
additions (`RejectedRequests` counter, stale-getter checks, `client_top_left` and text-range
fixes) are listed in `native/accessibility/vendor/accesskit_windows-0.34.0/PROVENANCE.md`. They
can go in follow-up PRs or issues.

---

## Title

windows: don't panic in `IValueProvider::SetValue` on ill-formed UTF-16

## Body

`IValueProvider::SetValue` currently converts the client string with
`unsafe { value.to_string() }.unwrap()`. `PCWSTR::to_string` fails on ill-formed UTF-16 (an
unpaired surrogate), so the `unwrap` panics. The panic happens inside a COM method called on a
UIA worker thread. A panic cannot unwind out of the `extern "system"` vtable shim, so the
process aborts (we observed `STATUS_STACK_BUFFER_OVERRUN` / `0xC0000409`, "panic in a function
that cannot unwind").

Any UIA client on the same desktop with equal or higher integrity can trigger it. One
`IUIAutomationValuePattern::SetValue` call with a BSTR containing `0xD800` is enough. No
assistive technology or user interaction is required, and the application cannot catch the
panic, because it never runs on an application thread.

This PR:

- converts with `String::from_utf16` and returns `E_INVALIDARG` on failure (and on a null
  pointer), so no action request is sent for invalid input;
- optionally bounds the scan of the NUL-terminated string before converting. The provider then
  never allocates or forwards arbitrarily large client strings. The cap is a public constant so
  applications can match their own limits. This part is up to the maintainers: it could be
  dropped, made configurable, or set to a generous default.

`SysStringLen` is not used, because the parameter is declared `LPCWSTR` in the IDL and is not
guaranteed to be a `BSTR`.

### Diff (against 0.34.0 `src/node.rs` / `src/util.rs` / `src/lib.rs`)

```rust
// src/lib.rs
/// Longest `IValueProvider::SetValue` string, in UTF-16 code units, that is
/// converted and forwarded to the action handler.
pub const MAX_SET_VALUE_UTF16_UNITS: usize = 2048; // value open for discussion

// src/util.rs
/// Copies a NUL-terminated UTF-16 string, reading at most `max_units + 1` units.
/// Returns `None` for null, over-length, or ill-formed UTF-16.
///
/// # Safety
/// `value` must be null or point to a readable NUL-terminated UTF-16 string.
pub(crate) unsafe fn bounded_wide_to_string(value: PCWSTR, max_units: usize) -> Option<String> {
    if value.is_null() {
        return None;
    }
    let mut len = 0usize;
    while unsafe { *value.0.add(len) } != 0 {
        if len == max_units {
            return None;
        }
        len += 1;
    }
    let units = unsafe { std::slice::from_raw_parts(value.0, len) };
    String::from_utf16(units).ok()
}

// src/node.rs, IValueProvider
fn SetValue(&self, value: &PCWSTR) -> Result<()> {
    self.do_complex_action(|node, target_node, target_tree| {
        if node.is_disabled() {
            return Err(element_not_enabled());
        }
        let Some(value) = (unsafe {
            bounded_wide_to_string(*value, crate::MAX_SET_VALUE_UTF16_UNITS)
        }) else {
            return Err(invalid_arg());
        };
        Ok(Some(ActionRequest {
            action: Action::SetValue,
            target_tree,
            target_node,
            data: Some(ActionData::Value(value.into())),
        }))
    })
}
```

### Testing

To write before filing (not written yet): a test in `src/tests/` (same harness as
`simple.rs`) calls `ValuePattern.SetValue`:

- with `"ab\u{D800}cd"` (passed as raw UTF-16): expect `Err(E_INVALIDARG)` and no action
  request; the test process stays alive. Before the fix the test process aborts.
- with `MAX_SET_VALUE_UTF16_UNITS + 1` units: expect `Err(E_INVALIDARG)` and no action request.
- with exactly `MAX_SET_VALUE_UTF16_UNITS` units: expect `Ok` and one `ActionData::Value`.

Downstream evidence: our hidden-window UIA smoke test (an out-of-tree C++ client against the
0.34.0 adapter) aborts with `0xC0000409` on the surrogate before the fix and returns
`0x80070057` after it. Our vendored copy also has unit tests for the bounded copy
(`util.rs`: null, NUL before the cap, exactly the cap, cap + 1, lone low surrogate, surrogate
pair split at the cap).

### Related (possible follow-ups, separate PRs/issues)

- Pattern property getters (`patterns!` macro) do not re-check `is_*_pattern_supported`. A
  client that keeps an `IToggleProvider` or `IRangeValueProvider` after the node loses
  `toggled` / `numeric_value` reaches `toggle_state()` / `numeric_value()`, which `unwrap()`
  `None` and abort.
- `util::client_top_left` `unwrap()`s `ClientToScreen`. A client calling `BoundingRectangle` /
  `ElementProviderFromPoint` after the window is destroyed aborts the process.
- `text::move_position` calls `count.abs()` on a client `i32`. `i32::MIN` overflows (panics with
  overflow checks).
- `text.rs` `as_impl()` on client-supplied `ITextRangeProvider` arguments (`Compare`,
  `CompareEndpoints`, `MoveEndpointByRange`) assumes every range in the process is
  AccessKit's. A range from another in-process provider (common file dialog, `TaskDialog`) is
  reinterpreted as `PlatformRange`. Fixed in our copy with
  `cast_object_ref::<PlatformRange>()` (windows-core `DYNAMIC_CAST_IID`; foreign object →
  `E_NOINTERFACE`) mapped to `E_INVALIDARG`, with a unit test that passes a foreign
  `#[implement(ITextRangeProvider)]` object to all three methods. Separate PR.
- `Compare` / `CompareEndpoints` with the range itself as the argument take the same `RwLock`
  read lock twice; a recursive shared acquire can block behind a queued writer. Our copy
  short-circuits the same-object case.
- `accesskit_consumer` text-position helpers reached from `RangeFromPoint` and range moves
  were not audited for panics.
