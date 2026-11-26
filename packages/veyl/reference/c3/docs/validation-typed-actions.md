# Typed action delivery, keybindings and metadata validation

T255–T258 pass the combined frozen gate from 1,214 selected inputs. Manifest
SHA-256: `51c7502a16bf55892569fa7d088c5c98732ce26477180bc56bf9f1bed0b9de7a`.
All 1,212 selected tracked inputs match the preserved index after standard
newline normalization; two external pinned wgpu headers remain separately hashed.
Every current input matched at initial staging, before keyboard work continued.

Both full optimized suites pass: Windows checked and portable unchecked. They
execute typed delivery, typed binding/resolver and metadata checks, including
semantic clone/drop, cross-App rejection, numeric/typed consumer coexistence,
request-time native-active selection, captured focus, cancellation, faults,
retirement and expired views. Pending typed binding input rematches replaced maps;
clear/replay, clock/deadline boundaries, clone failure and capacity rollback pass.
Metadata checks cover aliases, schema state, copied lifetimes, explicit-empty
presence and resource/lease capacity. Both executables retain the normal 1 MiB
stack reserve. Explicit-empty metadata has a separate focused red/green regression.

Two new capture-copy guards fail with the intended
`Disposable action capture requires adopt` diagnostic. They compile 581 frozen
production sources plus separately hashed live fixtures. Those two fixtures are
outside the 1,214-input runtime manifest; their hashes, logs and compiler selection
are recorded separately. Only these two guards ran here, not the full canonical
126. The 73-tooling-test result remains scoped to prior commit `d00488b`; no tooling
implementation changed beyond the canonical fixture entries. GPU evidence also
retains its earlier text-milestone scope and is not broadened by this action slice.

[Hashed results](typed-action-results.json) record exact source/index proofs,
executable/log/script/compiler hashes and guard evidence. SDK/driver/compiler and
dependency caches are external; this is not a hermetic build. The selected API
inventory passes regeneration/check: 96 sources, 5,177 lexical items and 99 reviewed
mappings, with semantic coverage unset.

Native typed keyboard and accepted-observer transport, named/logical bindings,
canonical-name Unbind and full Action/derive/schema-generation closure remain
later work. No broad visible native activation, DPI/font/script, IME, AT, idle
performance, macOS/Linux or release qualification is established. The fixed
planning estimate remains 62% overall / 69% Windows, Kit excluded.
