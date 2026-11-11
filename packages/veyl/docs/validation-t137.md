# T137 common scoped application context evidence

V172 adds a reusable generic facade over existing checked App/entity/global/
construction/window origins. One-shot self construction owns only its private
reservation; publication consumes it and every unconsumed exit cancels it. B383
records the normal-early-return cleanup correction and regression.

Focused tests cover origin expression evaluated once, stale saved scopes,
thread/anchor/app identity, foreign targets before mutation, explicit owned
adoption/insertion/construction, callback failure, capacity cleanup, early return,
read/update conflicts, notifications and retained render dependency capture.
The checked focused runtime and final frozen Windows/portable runtime checks in
both checked and optimized modes passed (`displays-integrated-20261111a`, 531
inputs). The isolated compiler-rejection fixture 57 rejects disposable
state through the copy facade; it is registered in the complete suite. No full
57-fixture sweep is inferred.

Three deterministic generator tests and no-write --check passed. Generated code
is limited to simple forwarding; lifecycle logic remains handwritten. No new
native window/presentation/input/clipboard work. CORE-08 remains partial; fixed
planning score stays 52% overall / 58% Windows, Kit excluded.
