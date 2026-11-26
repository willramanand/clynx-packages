# Internal typed drag integration

T213 is implemented. The1055-input internal-drag-20261112a snapshot passes complete native Windows checked and portable unchecked O1 runtime entries. Current-source focused native/portable checked O1 drag suites pass;103 intentional compiler rejections pass, including two new drag ownership cases. Existing native rich-text overflow/depth16 executes on the default1MiB stack. Runtime lifetime checks remain enabled.

Typed immutable drag values use explicit adopt/clone/take/release/weak operations and scoped weak-model callbacks. Tests execute strict2logical-pixel start threshold, matching-type capture movement, take-before-can_drop, rejected/accepted drops, MouseUp fault/stop cleanup, stale callback scope, ownership/capacity/thread/moved guards, cross-Tree same-App transfer and source-Window retirement. Real AnyView previews share Frame/Atlas, use explicit logical size and a terminal deferred class; guard cleanup, failed paint and cached drag-dependent volatile reads execute.

The solo integration added a missing separation regression: external FILE movement/submit previously invoked internal typed handlers. The original code fails that assertion. The corrected route skips internal handlers when copied file context exists; native/portable tests confirm the internal session survives external events and is consumed by its own admitted mouse release.

The preserved draft's offscreen GPU test renders actual text previews at1x/1.5x/2x/return1x, terminal colors and edge clipping. Its pixel evidence predates the file-routing-only correction; no visible native window/user cursor/input operation was performed. Full current-source runtime checks establish integration; broad native drag interoperability/performance/gesture qualification is not claimed.

Fixed progress remains60%overall/67%Windows, Kit excluded. Full INPUT-07 remains open for remaining common gesture/input facade work. No native outbound OLE promotion or arbitrary external/internal path unification is implemented. Keyboard-consumption draft remains separate and incomplete.
