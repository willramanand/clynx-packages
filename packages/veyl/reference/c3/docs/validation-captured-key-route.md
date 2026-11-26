# Captured keyboard dispatch routes

V255 / B531 / B532 correct two reproduced routing faults in T211. Before the
change, an interceptor selecting another sibling redirected the arriving key's
binding and raw listeners. A buffered Tab down also redirected its replayed
release after Tab's default changed focus. Both regressions failed against the
previous behavior and pass with explicit private captured-origin helpers.

`tests/unit/key_interception.c3` exercises numeric and actual named-predicate
maps, action handler identity, raw sibling listeners, copied completion contexts,
clearing focus, registered and lexical interception, and both directions of
editable/noneditable input preference. The replay regression checks Tab down/up
on one raw path, actual Tab focus change and fresh-key binding on its original
arrival path. Existing default/editor and standalone Tree stale-route suites
continue to run. The implementation never temporarily replaces actual focus.

Focused native checked and portable unchecked O0 entries pass using
`.local/check-key-interception-solo.ps1`. Optimized complete-entry verification
passes against frozen wave `captured-key-route-20261112a` (1,080 project inputs).
Frozen input hashes and all current C3 hashes match. Both binaries retain their
default 1 MiB PE stack reservation. The API inventory check and its eight tooling
tests also pass.

| Entry | SHA-256 |
|---|---|
| Windows checked O1 | `fd4d8180c1769c18eb349cb256338a13c75c5a3c0e1e792f9ded602a284c9cab` |
| Portable unchecked O1 | `47620710784f7f2627df97396455b46258a55fd86711bc73126f2497175b731d` |

Reference: pinned GPUI `Window::dispatch_key_event` and `replay_pending_input`
in `crates/gpui/src/window.rs`, commit
`f0d896f2c18a543335eb155f729d36b624695591`. Explicit checked scopes, owned packet
replay and native key-ticket acknowledgement remain documented C3 adaptations.
The subsequent [V256 check](validation-resolved-key-candidates.md) covers ordered
binding candidates supplied through a resolved numeric Keymap. T211 remains open
for remaining key-listener/API policy closure; native key-ticket/live
qualification remains separately tracked by T43. Fixed planning progress stays 60% overall
and 67% Windows. No native desktop, broad IME/accessibility or performance
qualification is claimed.
