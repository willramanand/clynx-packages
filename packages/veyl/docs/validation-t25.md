# T25 broader named keyboard transport

Windows host, 2026-11-09. Portable named keys now include A-Z, digits, F1-F24,
arrows/page/insert navigation and lock/print/pause keys: 80 nonzero named values.
`src/input/keys.c3` centralizes enum/modifier admission. Super is a copied modifier
bit; Super-modified key events cannot invoke existing editor commands, clipboard
shortcuts or button activation. Unicode scalar/composition delivery remains
separate from named keys, including AltGr text delivered by the OS.

The private Windows adapter maps SDK virtual keys, handles system-key down/up and
their Alt context bit, preserves repeat and passes standard system close/menu
keys to the default procedure. Broader raw keys are checked before enum conversion.
C/C3 input verification now compares 129 independent layout/constant facts.

Focused checks cover every admitted key, all 16 modifier combinations, unknown
modifier/raw-key rejection, named-key/text isolation and Super command isolation.
Pure native checks cover letter/digit/function/navigation mapping, unsupported
native keys and Unicode decoding. Native window tests cover ordered B/digit/F24
packets, Alt+Q down/up and a real default-procedure Alt+F4 close in a separate
test window. Existing ownership, focus, composition, clipping and overflow checks
remain active. Two mechanical integration failures were recorded: an invalid C3
enum constant in a negative test and C arrow/event constant-name collisions.

`tools/check.ps1` passed safe/unchecked focused checks, native message checks,
generators/architecture checks and three presented GPU frames with zero reported
GPU errors. Portable safe/unchecked checks passed without native linkage. The
final native Alt+F4 regression was rebuilt/rerun separately; final application/check
executables are safe builds.

No Windows/Super system shortcut was injected during UI automation. International
layout-specific punctuation, distinct numpad/scancodes, remaining IME/media keys,
full bindings/contexts/action propagation and broad physical-keyboard/OS coverage
remain follow-up work.

References: [virtual keys](https://learn.microsoft.com/en-us/windows/win32/inputdev/virtual-key-codes),
[system-key context/repeat bits](https://learn.microsoft.com/en-us/windows/win32/inputdev/wm-syskeydown).
