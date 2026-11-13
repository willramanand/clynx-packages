# App facade (W2 2B part 1, CORE-10)

Windows-real subset of pinned GPUI `App` platform facade. Pinned refs: `gpui_windows/src/platform.rs` = `W:`,
`gpui/src/app.rs` = `A:`, `gpui/src/platform.rs` = `P:` (f0d896f2). Window chrome items → part 2.

## Item table

| Item | Pinned Windows behaviour | C3 plan / OOS |
|---|---|---|
| restart (+set_restart_path, restart args, on_app_restart) | A:2069-2093 observers then `W:633-692`: PowerShell script waits for pid, `Start-Process` exe with `encode_restart_arguments` (W:489-520) via env vars, then `PostQuitMessage` | `Runtime.restart/set_restart_path/set_restart_arguments/on_restart` (RESTART callback). Args encoded in C3 (pinned vectors W:1986-2000). Spawn deferred like quit. Absolute `%SystemRoot%` PowerShell, not PATH search (deviation, hijack-safe) |
| set_quit_mode / quit | A:2096, A:3294-3297 (`Default` → last-window-closed off macOS); W:599 `PostQuitMessage` | `Runtime.set_quit_mode/quit_mode/quit_if_last_window_closed`; quit = existing `request_quit`. Desktop host must call `quit_if_last_window_closed` after removal (wiring = host/lead) |
| refresh_windows | A:1420 `Effect::RefreshWindows` (coalesced) | `App.refresh_windows` marks every retained window dirty (dirty bit coalesces) |
| window_stack | P:402 default `None`; Windows no override | OOS (trait default) |
| keyboard_layout | W:542-548 + `keyboard.rs:93-111`: `GetKeyboardLayoutNameW` id, HKLM `Keyboard Layouts\{id}\Layout Text` name, fallback `unknown` | `Runtime.keyboard_layout() -> KeyboardLayout` (bounded copy, validated) |
| on_keyboard_layout_change | W:554, W:1393; `events.rs:156` WM_INPUTLANGCHANGE → platform callback | KEYBOARD_LAYOUT_CHANGE callback; window.c bumps thread counter on WM_INPUTLANGCHANGE, `poll_events` delivers |
| should_auto_hide_scrollbars | W:1025, W:1703 `UISettings.AutoHideScrollBars`, error → false | `Runtime.should_auto_hide_scrollbars()` (IUISettings5) |
| set_app_identity | W:898-914: skip if package identity (W:1503), else `SetCurrentProcessExplicitAppUserModelID`; stored for toasts | `Runtime.set_app_identity(id,name)`; process-scoped, no registry. Rejects `\`, controls, >128 UTF-16 (MS AUMID limit) |
| register_url_scheme | W:1130 returns error "unimplemented" | `Runtime.register_url_scheme` → `UNSUPPORTED`; no registry write |
| on_open_urls | W:778 stores callback; never invoked on Windows (no single-instance forwarding) | OPEN_URLS callback slot stored, never fired on Windows. No OS URL source → no trust boundary yet (backlog: validate when forwarding lands) |
| add_recent_document | P:501 default no-op; Windows no override | OOS (trait default) |
| set_dock_menu / update_jump_list / perform_dock_menu_action | W:323-370, W:1134-1153, W:1374, `destination_list.rs` (ICustomDestinationList: removed items, "Recent Folders", user tasks `--dock-action N`) | `Runtime.set_dock_menu/update_jump_list/perform_dock_menu_action`; C3 builds args/filters removed, thin native COM. Synchronous on main STA (pinned: background) |
| cursor_hide_mode | A:1384-1392 App-stored policy | `Runtime.cursor_hide_mode/set_cursor_hide_mode`; consumption in window key dispatch = window owner follow-up |
| thermal_state / on_thermal_state_change | W:562-566 constant `Nominal`, change no-op | `Runtime.thermal_state()` → NOMINAL; change callback OOS (no-op) |
| power_mode / on_power_mode_change | W:237-243 initial `GetSystemPowerStatus`, W:871-896 `GUID_POWER_SAVING_STATUS`, W:1401-1452 | Power source window adds power-setting notification; POWER_MODE_CHANGE callback on change only |
| prevent_idle_sleep | W:147-181, W:568 `PowerCreateRequest`+`PowerRequestSystemRequired`, guard drop clears | `Runtime.prevent_idle_sleep(reason) -> IdleSleepGuard`, explicit `release`; close releases rest |
| play_system_bell | `window.rs:1077` `MessageBeep(MB_OK)` (window ignored) | `Runtime.play_system_bell()`; Window forwarder = part 2 / window owner |
| system notifications | W:916-941, `system_notifications.rs`: toast XML, tag hashed to 16 hex, HKCU `Software\Classes\AppUserModelId\{id}` DisplayName, Activated → response | `Runtime.show/dismiss_system_notification`, NOTIFICATION_RESPONSE callback. XML escaped in C3; FNV-1a tag hash (pinned SipHash; width only matters) |

## Trust boundary (security)

OS-supplied input: toast activation args, jump-list removed descriptions, keyboard layout id/name.
App-supplied input crossing to OS: restart path/args (command line), AUMID (registry key name), toast text (XML).
All bounded in C3 before/after native: counts, byte/UTF-16 sizes, strict UTF-16↔UTF-8, NUL rejection,
`\` rejected in AUMID (registry path traversal), XML escape. Registry write only inside explicit
`show_system_notification` (HKCU, pinned behaviour). Tests use fake driver; native smoke only reads.

## Verification

`tests/unit/app_facade.c3` (fake driver, portable); `tests/platform/windows/app_facade_native.c3` (read-only
real Win32 smoke). Human check: toast appearance + click response, jump list in taskbar, restart relaunch, bell.

## Implementation notes

Files: `src/platform/application/facade_values.c3` (types, limits, private driver), `facade_text.c3` (argv quoting,
strict UTF-16 decode, FNV tag, XML escape), `facade.c3` (Runtime methods, poll), `src/platform/windows/application/facade.c3`
(extern seam + `facade_abi_ok`), `native/app_facade.h` (included by `window.c`), `native/window_power.h`
(GUID_POWER_SAVING_STATUS), `src/ui/window/app_refresh.c3` (`App.refresh_windows -> sz` marked).

- Facade state lives behind `State.facade` (heap); App size unchanged. Driver injected via `init_driver(..., FacadeDriver)`.
- Event payloads: `Event` unchanged. Response read via `Runtime.notification_response()` inside the
  NOTIFICATION_RESPONSE callback only; layout/power via `keyboard_layout()` / `power_mode()` queries.
- Keyboard layout changes since the last `poll_events` coalesce into one callback (pinned: one per message).
- Explicit faults where pinned logs: `MISSING_APP_IDENTITY` (unpackaged toast w/o identity), `UNSUPPORTED` (no driver),
  `PLATFORM_FAILED`. `set_app_identity` stores identity only after the OS call succeeds (pinned stores regardless).
- Active toasts bounded at 32; full table evicts the oldest handle without hiding (its later activation is dropped).
- Jump-list `"path"` arguments double trailing backslashes (pinned does not; `C:\` would escape its quote).
- Removed jump-list entries: strict decode into caller `RemovedJumpList`; invalid ones counted in `rejected`, never
  matched. Dock action indices re-checked at delivery; queue bounded (16).
- Restart cancelled by `finish`, failed `start` and facade close; spawn failure records `last_error`, no quit.
- Restart callable from any callback (pinned: any action handler). Busy → RESTART observers deferred to the spawn;
  spawn flushed inside a callback → kept (`restart_due`), finished by the next `poll_events`. Path/arguments taken at
  spawn. Restart path must end `.exe` (Start-Process on `.cmd`/`.bat` → cmd re-parses `&`; pinned has no restart path
  validation). Native restart overwrites + clears `GPUI_C3_RESTART_*` env vars in the parent process.
- Quit same pattern (lifecycle `post_quit`): flushed inside a callback → kept (`quit_due`), posted by next
  `poll_events` (old code dropped it with BUSY). Pinned App::quit works from any action handler.
- Human checks (desktop-visible, not automated): toast shows + click/action delivers response; jump list in taskbar
  + task launches; restart relaunches with arguments; restart from menu/dock action relaunches; bell sounds;
  battery-saver toggle fires POWER_MODE_CHANGE.
- `power_mode()` live query each call (pinned caches from its subscription); with a live power source it reads the
  source's cached broadcast state, else `GetSystemPowerStatus`.
- `set_app_identity` rejects empty app name (pinned accepts any string).
- Native notifier, response queue and apartment are process-wide/main-thread: C3 counts open facades; only the last
  close calls `driver.shutdown`. Native `toast_open` rejects a second owner thread. Shared response queue: a
  response for Runtime A's toast drained by Runtime B is rejected as unknown tag (single-Runtime apps unaffected).
- Toast XML bounded in UTF-16 units on both sides (C3 32766; native `facade_wide_units`), checked before the previous
  same-tag toast is retired.
- Mutation guards (each mitigation removed → `tests/unit/app_facade.c3` fails): jump quote, UTF-16 NUL, AUMID `\`,
  response bounds (safe-mode bounds panic), jump trailing backslash, restart trailing backslash.
  Regression tests added after review: restart inside COMMAND callback / flushed inside callback, shared shutdown,
  `.cmd`/`.bat` restart path, removed count > 16, 32-toast eviction, failed-start and facade-close cancel, attribute
  and `'` escaping, native power packet decode (`platform_power_saving_decode` hook).
- Follow-ups (other owners): desktop host calls `quit_if_last_window_closed`; window key dispatch reads
  `cursor_hide_mode`; `Window.play_system_bell` forwarder; URL forwarding when single-instance lands.
