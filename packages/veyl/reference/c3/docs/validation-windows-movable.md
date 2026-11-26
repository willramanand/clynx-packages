# Windows custom movement policy evidence

T215 / V258 / B536 adds the copied custom-chrome movement option. The native
fake hit-test regression fails first at check 55 because the previous adapter
always returns a caption for a drag region. It passes after preserving the
pinned source's independent movable/resizable/minimizable decisions.

SDK-typed fake tests cover drag/client fallback, enabled minimize/maximize/close,
resizable top edges and disabled button nowhere hits. Existing default flags,
frame metrics, fullscreen, DWM attribute and chrome adapter regressions also
pass. Native option admission accepts the private opt-out bit, rejects unknown
bits and reports the new C/C3 ABI fact without changing packet layout.

`tests/unit/window_controls.c3` checks the default and explicit false value.
The actual fake Host transport in `tests/support/window_controls.c3` checks the
copied policy reaches its driver unchanged. Focused portable unchecked O0
checks pass for options, chrome and the Host transport. The SDK fake helper is
`.local/check-window-options-solo.ps1`; its current OLE/shell link libraries
include dependencies added after the historical T186 helper.

Complete native checked and portable unchecked O1 entries pass against frozen
wave `windows-movable-20261112a` (1,080 project inputs). All frozen and current
project input hashes match. Both executables retain the default 1 MiB stack
reservation. The API inventory check and eight inventory tooling tests pass,
with 68 reviewed mappings and global semantic coverage unset.

| Complete entry | SHA-256 |
|---|---|
| Windows checked O1 | `dca0a8791f9ce872230b728453fb655de1405b7aaa3818afb06e9554722cdc63` |
| Portable unchecked O1 | `5ff47778eac0d38927f3868a57315cf3be64ea3a3bf6ed8e0e6364bc483d58b0` |

 The behavioral source is pinned GPUI Windows
`handle_hit_test_msg` in `crates/gpui_windows/src/events.rs`, plus
`WindowOptions::is_movable`, commit
`f0d896f2c18a543335eb155f729d36b624695591` (Zed Industries, Apache-2.0).
The locally reviewed Windows window source SHA-256 remains
`f57b35718272a6feb67a49fd7a044eea3785605ceb6bcefbd7fc5fa54c649ca9`.

No real window/input/movement/snap, broad DPI/IME/accessibility or performance
qualification is claimed. Native material modes and initial maximized/fullscreen
construction remain open, so WINDOW-03 is still unearned. Fixed planning stays
60% overall / 67% Windows; global semantic API coverage remains unset.
