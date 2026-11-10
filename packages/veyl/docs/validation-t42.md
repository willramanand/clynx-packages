# T42: Windows key-text preview and decision tickets

Executed on Windows x64, 2026-11-10.

Portable checked/unchecked tests cover copied UTF8 previews and typed window/
sequence ticket values, independent copies, capacity/malformed text, ticket
placement, replay-ticket rejection and character-preference gates. Native input
normalization copies preview bytes and rejects malformed later payloads without
replacing the previously published batch. New input structures/modes/ticket
offsets participate in independent C/C3 ABI facts.

Fake native API checks verify nonmutating translation flags, UTF16/UTF8 including
Greek/supplementary text, control filtering, dead-key preference, preserved
Shift/Caps state during modifier comparison, AltGr-like character differences,
maximum output bounds, malformed surrogates and atomic API/count failures.
They do not alter the user's keyboard state or install/select a layout.

The real queue regression consumes a posted A key, preserves an unrelated posted
! character and translates an explicitly passed B key. Polling with an unresolved
key faults; wrong-window, stale, duplicate and invalid decisions reject. A later
window rejects a ticket from the retired earlier window. Older ordered-input
checks acknowledge and aggregate decision chunks while retaining click/wheel/
key/lifecycle/IME/overflow assertions. Dedicated protocol checks use raw poll to
verify the pause itself. Existing system Alt+F4 behavior remains checked.

`tools/check.ps1` passes generated-file identity, five tooling tests, native
queue/wait/preview checks, checked/unchecked suites and compile-fail ownership
fixtures. Three GPU frames present with zero reported GPU errors. Final Windows
binaries are checked; the portable unchecked runner also passes the value tests.

Live review confirms focused Ctrl+A, x replacement and Ctrl+Z restoration through
unconsumed native translation. Ctrl+I increments and an overlapping Ctrl+K+R input
resets without changing the selected editor text. The reset was confirmed in a
settled follow-up capture after an initial capture preceded its rendered update.
Alt+F4 closed the reviewed instance; window-list absence was confirmed.

Public code receives copied values only. Native MSG, keyboard state and layout
handles remain private. The version probe enables nonmutating preview only under
the Windows 10 1607+ contract; this is not execution evidence for other OS versions.
Preview metadata is not inserted directly or used for printable tree bindings yet.
That consumer/replay work follows. Real dead-key/AltGr layouts, broad keyboard
timing, IME/languages, clipboard interoperability, accessibility/performance and
other-platform qualification remain unverified or deferred.

References: [pinned behavior/source map](port-map.md#t42-windows-key-preview-and-translation-decision),
[ToUnicodeEx](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-tounicodeex),
[TranslateMessage](https://learn.microsoft.com/en-us/windows/win32/api/winuser/nf-winuser-translatemessage),
[RtlGetVersion](https://learn.microsoft.com/en-us/windows/win32/devnotes/rtlgetversion).
