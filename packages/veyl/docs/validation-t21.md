# T21 owned composition transport

Windows host, 2026-11-09. Composition lifecycle events own up to 2048 UTF8 bytes
per update/result. Scalar-boundary byte cursors are checked before publication.
Input queues are now explicitly allocated; copied events retain their own bytes.

The private Win32 adapter handles IMM composition lifecycle and copies a result
before any following preedit from the same message. It queries and releases the
input context within one scope, checks exact byte counts, rejects malformed
surrogates/cursors and bounds conversion output. Result messages are consumed to
avoid default duplicate WM_CHAR delivery. The composition window is drawn by the
application; field presentation integration follows this transport increment.

Fake-IMM checks exercise result/update order, UTF16-to-UTF8 conversion, every query
failure/size mismatch, cursor inside a surrogate pair, conversion capacity and
one release after successful acquisition even on failure. No real input context
is acquired by those checks. C/C3 normalization tests check owned copying and
whole-batch preservation after an invalid later packet. The native ABI now has
58 independently compared layout/constant facts, a 2100-byte raw event and a
268836-byte raw batch.

`tools/check.ps1 -Headless` passed safe and unchecked focused Windows runtime,
ABI/default/compile-fail checks, offline generators and architecture checks; final
executables rebuilt safe. Portable safe checks passed. Live window/message-pump,
real IME, visual preedit/candidate behavior and broad IME qualification remain
pending. The live-window regression was compiled only.

References:
[IMM byte counts](https://learn.microsoft.com/en-us/windows/win32/api/imm/nf-imm-immgetcompositionstringw),
[composition messages](https://learn.microsoft.com/en-us/windows/win32/intl/wm-ime-composition),
[composition-window suppression](https://learn.microsoft.com/en-us/windows/win32/intl/wm-ime-setcontext).
