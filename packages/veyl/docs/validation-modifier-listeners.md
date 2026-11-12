# Modifier notification evidence

V257 / B534 / B535 adds typed modifier-change Element listeners. The draft first
rejected the new capture as a drag callback because admission used an unbounded
enum range. After admission was fixed, the real route test failed with no
notifications. Both cases pass after bounding the drag range and adding a
separate bubbling modifier pass.

`tests/unit/element_listeners.c3` checks typed admission/filter rejection,
registration order and leaf-to-root delivery, actual copied modifier state,
no-focus root synchronization, stop/fault cleanup, expired capture/control,
stale-layout rejection, exact capture disposal and actual cached paint reuse.
`tests/unit/key_interception.c3` checks synchronization without an invented key,
accepted modifier-binding suppression, captured raw paths after interception,
and raw stops suppressing post-resolution reports. Other listener, consumer,
pending input, focus, timeout and ownership checks run alongside them.

The focused helper is `.local/check-key-interception-solo.ps1`; source/native
hashes and optimization/binary identity are recorded in
`.local/key-interception-solo/*/inputs.json`. Native checked and portable
unchecked optimized focused executions pass separately. The complete native
checked and portable unchecked O1 entries also pass against immutable wave
`modifier-listeners-20261112a` (1,080 verified frozen inputs), including internal
drag and existing listener suites. Both complete binaries retain the default
1 MiB stack reservation. Eight API inventory tooling tests and the inventory
check pass, with 67 reviewed mappings and semantic coverage unset.

| Complete entry | SHA-256 |
|---|---|
| Windows checked O1 | `4832efd98d2197c4cd1162c91a64553af2ad79feadbf992c4619cd4afb354c94` |
| Portable unchecked O1 | `4909e0604032d3ca15d2fd85ce51faf723889b6aff3f131c5a7f7cf454d83154` |
 No desktop input, broad
IME/accessibility or performance qualification is claimed.

The behavioral source and C3 adaptation are documented in
[the API guide](keyboard-modifiers.md). T211 remains active for interceptor-stop
policy review and remaining closure. Fixed planning stays 60% overall and 67%
Windows; semantic API coverage remains unset.
