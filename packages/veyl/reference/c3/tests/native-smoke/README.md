# Hidden provider smoke

`check-provider.ps1` is an explicit opt-in native service check. It compiles the
captured production `NativeWindow` adapter and pinned AccessKit bridge, then
starts one hidden child process with its own unshown window and owning pump.
A separate balanced COM MTA client uses only that window's `ElementFromHandle`
subtree. No renderer/GPU, shown window, activation, focus change, keyboard/mouse
input, clipboard operation, desktop enumeration, or external AT is involved.
The owning client sets and reads back its instance-local `AutoSetFocus=FALSE`
before any pattern action. UI Automation otherwise focuses even a hidden target
before Invoke by default ([Microsoft API contract](https://learn.microsoft.com/en-us/windows/win32/api/uiautomationclient/nf-uiautomationclient-iuiautomation2-put_autosetfocus)).
This does not change another client, provider options, or system policy. The
production poll's copied focus and own-thread Win32 focus remain checked.

Run from the repository root:

```powershell
./tests/native-smoke/check-provider.ps1
# Or reuse an immutable source wave:
./tests/native-smoke/check-provider.ps1 -Manifest build/verification-waves/NAME/manifest.json
```

The runner otherwise captures a new source wave, uses locked offline existing
dependencies, checks its own source hashes, and enforces an own-child deadline.
Large native input/snapshot buffers are heap allocated. The child also has its
own watchdog. Only its own window/process may be closed or terminated.

The protocol checks null-snapshot installation, placeholder demand, duplicate
activation, first full publication, native role/name/device bounds, synthetic
Invoke-to-copied-action delivery, removed/reintroduced incarnations, clear and
destruction, and production generation/property/wake recipient rejection.
The T261 extension adds a synthetic editable node with a copied Unicode text
run. Actual UIA `ValuePattern.SetValue` and `TextPattern` range `Select` must
produce owned UTF-8 values and source-node/character selection positions with
the correct tree, revision, ID and incarnation. Both published packet storage
and client BSTR storage are overwritten after their calls. Exact 2048-byte
values are admitted. Hostile client input (1.5S): a value with an unpaired
surrogate (`0xD800`), a 1 MiB value and a 2049-unit value each fail the client
call (`E_INVALIDARG` from the vendored provider, before conversion), add one
unsupported admission each and queue nothing; the child must stay alive. A
1025 x U+00E9 value (within the UTF-16 cap, 2050 UTF-8 bytes) returns `S_OK` and
the bridge counts it unsupported without queueing (total 4). Against
the unpatched 0.34.0 crate the surrogate aborts the child (`0xC0000409`, panic at
`node.rs:1350`) and the 1 MiB call returns `S_OK`. The 128-request queue preserves FIFO, drops two excess requests and
survives a nonconsuming zero-capacity drain. A queued request retains its old
revision across later publication. Malformed copied character lengths and
selection endpoints preserve the last valid publication. Late Value/Select
references are checked after removal, reincarnation, clear and destruction.
Late native-query HRESULTs are recorded without inventing an AT-detach promise.
This is focused native service evidence, not general UIA, AT, focus, DPI, platform,
or desktop qualification. The ordinary automated suites do not run this check.

Native UIA focus remains an explicit gap.
Although pinned `accesskit_windows` `src/node.rs` implements provider `SetFocus`
as a `Focus` action request, that does not prove client
`IUIAutomationElement.SetFocus` avoids an OS focus change. It is excluded;
`AutoSetFocus=FALSE` only disables automatic focus before other pattern actions.
The pinned provider's Value implementation converted `PCWSTR` with
`to_string().unwrap()`; the vendored patch (see
`native/accessibility/vendor/accesskit_windows-0.34.0/PROVENANCE.md`) rejects it.
The separate native payload/unit checks and C3 editor/focus integration checks
remain distinct from this actual UIA transport evidence. This extension does
not earn full A11Y-02 focus/selection/value delivery qualification.

The isolated provider/client/pump arrangement follows the exact pinned
`accesskit_windows` 0.34.0 `src/tests/mod.rs` and `src/tests/simple.rs`; copyright
The AccessKit Authors, MIT OR Apache-2.0. The upstream focus/show test is excluded.
