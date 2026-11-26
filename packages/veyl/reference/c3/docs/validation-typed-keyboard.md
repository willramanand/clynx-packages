# Typed keyboard and named-map validation

T259/V299 and T260/V300 pass full optimized Windows checked and portable unchecked
runtime suites from1,222 selected inputs. Manifest SHA-256:
`36b682691fcd59609aae90e07f29839ecd63ffbd9773083084d2b5d6373fff4c`.
All1,220 selected tracked inputs match the preserved index after standard newline
normalization; two external pinned headers are separately hashed. Both executables
retain the normal1MiB stack reserve.

The physical typed Window/Host consumer uses existing interception, action,
default, native-ticket and raw-replay paths. Tests cover concrete payload delivery,
numeric isolation, App fallback, one owned report clone when observed, no clone
without observers, callback cancellation/removal/faults and report discard.
Current-map rematching covers replacement, clear, timer/pause changes, complete
and partial shortcuts, interleaved down/up/repeat packets and retained suffixes.
Five bounded review findings were fixed and covered by regressions; control-only
named-map aliases and source-address reuse also have executed checks.

The injected desktop Driver proof runs through Host.next and actual typed Host
wrappers, including duplicate-ticket fencing and failed-send retry without callback
replay. It does not establish OS-issued keyboard input, visible UI or IME behavior.
Named predicate/depth/source precedence, canonical-name Unbind across unequal
payloads, explicit clone/take, map identities, capacities and fault rollback pass.
Native attachment of those ordered named maps is a subsequent slice.

Eight selected API inventory tests and regeneration/check pass:96 sources,
5,177 lexical items and104 reviewed mappings. Global semantic coverage remains
unset. Earlier compiler-guard/tooling/GPU evidence retains its own scope; this
milestone does not rerun or broaden those checks. SDK/toolchain/driver/dependency
caches remain external; no hermetic build claim is made.

[Hashed results](typed-keyboard-results.json) record binaries, logs, input/index
proofs and compiler/scripts. Broader Windows, DPI, accessibility, performance,
other OS and release qualification remain open. The fixed planning estimate stays
62% overall /69% Windows.
