// Portable fallback is explicitly unavailable. Focused tests install authored
// copied snapshots; no platform preference or theme capability is fabricated.
module platform::preferences;
fn Snapshot? read_snapshot() @private=>UNAVAILABLE~;
