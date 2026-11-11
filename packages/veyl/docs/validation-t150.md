# T150 notifying mutable-borrow evidence

V183 adds a distinct checked non-owning MutableBorrow view. Silent value/resource
edits finish with one revision increment and one notification operation even when
unchanged, faulting or returning early. Fresh pending/effect authority is reserved
before mutable access; all nested producers account for that hold. Body effects
precede fresh exit notification. App.flush remains explicit.

Four focused O1 modes passed: native and portable, each checked/optimized. The
`build/t150-checks/manifest.json` records eight owned files, compiler/link hashes
and four binaries. Root's 572-input frozen integration wave passed both complete
runtime suites in both modes. All 64 tooling tests and the full 61 compiler
rejections passed, including both new disposable mutable-read/set rejections.

Tests cover unchanged/multiple-set exact revision, body defers, fault/nonlocal
return, queued-target deduplication/full queue, actual nested notifications/events
and exit order, capacity holds against global/deferred/task work, revision/scope/
pin pressure, resource clone/adopt/take and source alias preservation, dispose
reentry guard, final caller-owner release, one borrow invalidation, observer
reborrow after exclusivity/pin release, next-wave notification and five origin
kinds including retained windows. White-box near-effect-limit tests are labeled
and restore valid counters before cleanup. Ordinary Context behavior remains.

B412/B413 record harness scope and mechanical fixture corrections. The narrowed
harness also moved to frozen relative inputs after unfinished probe imports and
Windows argument length; production behavior did not fail its runtime checks.
No entity.c3 refactor, UI mutation, native window/input or clipboard work occurred.
The public view has no notify/close/Context/raw pointer escape API. Assignment
copies an expiring view; it does not retain. Final entity retirement can separately
invalidate state. No implicit destructor/move/memory-safety claim is implied.

Full common constructors/background/effects and broader qualification remain;
fixed progress stays 52% overall / 58% Windows, Kit excluded; API coverage unset.
