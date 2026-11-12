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
Late native-query HRESULTs are recorded without inventing an AT-detach promise.
This is focused native service evidence, not general UIA, AT, focus, DPI, platform,
or desktop qualification. The ordinary automated suites do not run this check.

The isolated provider/client/pump arrangement follows the exact pinned
`accesskit_windows` 0.34.0 `src/tests/mod.rs` and `src/tests/simple.rs`; copyright
The AccessKit Authors, MIT OR Apache-2.0. The upstream focus/show test is excluded.
