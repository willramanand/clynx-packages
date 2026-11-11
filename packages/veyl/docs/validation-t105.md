# T105: owned named asset sources

Executed 2026-11-11 on Windows x64. The selected load/list/default-source contract
follows GPUI assets.rs at Zed f0d896f2c18a543335eb155f729d36b624695591, blob
cb8b47ed0166ba1bf67842766cd50cdd30e8a6d2 (133 lines). Apache-2.0 attribution is
retained. Copied names, explicit C3 byte/source ownership, private typed erasure,
scoped sinks and main-thread runtime guards are original.

Portable checked and optimized unchecked execution verifies binary input copies,
zero-byte owners versus missing, weak retirement/slot reuse, alias rejection,
explicit take, copied embedded names/bytes after caller mutation, prefix/all-name
listing, deterministic sorting, output capacity rollback, empty source behavior,
invalid names/UTF8, and duplicate embedded admission. Typed adopted and plain
provider adapters both execute. Their tests cover callback faults after staging,
found/written disagreement, duplicate writes, caught sink faults, invalid/duplicate/
overflow/faulted lists and unchanged caller list output.

Temporary independent owner pins permit external source retirement during a
callback. The model remains live until scope cleanup and disposes once; its saved
context already rejects during disposal. Saved load/list contexts reject on later
calls and after source reuse. Same-registry recursive load/list and lifecycle
mutation reject; nested different registries execute, while a forged context using
another registry pointer/current serial rejects its mismatched registry identity.
Wrong-kind/thread/moved/closed and serial exhaustion checks remain normal runtime
branches. Source pin lease exhaustion never invokes a callback. Failed typed
adoption preserves caller-owned model/blob, and full embedded-source admission
can be retried. Explicitly cloned existing blobs retain identity and survive model
retirement; foreign output registries reject without consuming provider ownership.

Windows headless verification includes both asset fixtures in checked/unchecked
runtime suites, generated/data/ABI/tooling checks, 49 intended compile-time
rejections (three new asset ownership/adoption cases), and final checked builds.
The suite opens no native window, performs no presentation and injects no input.
No new native dependency or GPU shader change is introduced. Existing offscreen
pixel evidence remains from T104; this milestone does not claim new GPU execution.

Planning estimates remain 48% overall / 53% Windows. SVG source caching is T106;
the general asynchronous Asset/CachedLoad, App services, Send/Sync semantics,
platform adapters and broad performance/IME/accessibility qualification remain open.
