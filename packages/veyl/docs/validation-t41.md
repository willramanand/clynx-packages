# T41: committed tree chord transport and Windows demo

Executed on Windows x64, 2026-11-09.

Checked/unchecked shared suites verify a pending chord surviving matching
committed redraws and aborted context changes, while focus out/back, committed
context replacement, target disable, blur/refocus, composition and layout changes
retire it. Completed commands route through the existing committed action engine.
Lifecycle generations prevent old single-key and chord matches reviving after
blur/refocus; an injected final generation latches exhaustion without wrapping.

Failed-prefix tests replay actual key-down/up/repeat order. A Tab prefix replays
once despite repeats, moves focus, then the original Enter is retried and activates
the new control. Overlapping Enter/F5 down/up packets replay in their original
order and activate once. Timeout fallback precedes only the unmatched suffix.
Same-revision map replacement cancels old packets. Invalid clock/map and replay
queue overflow preserve admitted state; 128 packets replay exactly after an
overflow rejection. Modifier changes on a repeated key restore the ordinary text
path. Sequences containing possible text are excluded before consuming a prefix.

`tools/check.ps1` passes generated-file identity, five tooling/architecture tests,
native ordered-message/wait checks, checked/unchecked suites and compile-fail
fixtures. GPU smoke presents three frames with zero reported GPU errors. A final
headless pass checks the additional legacy-consumer and generation guards; final
Windows binaries are checked. Portable checked/unchecked runners exercise the
same tree/transport scenarios without native linkage.

Live Windows review confirmed Ctrl+I increments and an overlapping Ctrl+K+R input
resets through the native multi-key route. Ctrl+K alone then swaps the buttons
after the idle deadline without another application input. With the editor
focused, Ctrl+A, an ordinary x and Ctrl+Z select/replace/undo successfully;
Ctrl+I and combined Ctrl+K+R preserve its text/selection while updating/resetting
the counter. Separate key-release ordering and delayed retry are covered by the
focused transport tests, not a broad keyboard-layout or timing qualification.
Alt+F4 closed the reviewed instance and window-list absence was confirmed.

The example rebuilds between every replayed event/action and processes the
current event only after its retry request. Native polling uses the resolver's
deadline interval and checks expiry even with an empty batch. Bindings containing
plain printable or AltGr strokes remain excluded until key/text correlation is
implemented. Context predicates, binding DSL/source precedence and broader keys
also remain. Real IME/language, clipboard interoperability, accessibility,
performance and other-platform qualification remain unverified or deferred.
