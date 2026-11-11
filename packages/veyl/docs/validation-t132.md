# T132 copied available-family snapshot evidence

V167 adds explicit FontNames/WeakFontNames snapshot resources. A private installed
snapshot and current provider feed a sorted, duplicate-free copied union. Sorting
scratch is temporary; persistent storage contains packed actual UTF8 bytes and
index spans. No native collection, file, provider or service owner is retained.

The native test independently enumerates installed FontSet families, extends an
installed provider with original regular/bold, sparse A/B and metric fonts, and
requires every installed family plus exactly four new families in the copied
union. It checks strict ordering, regular/bold and repeated-installed deduplication.
A private provider shim reports a family but fails its GetFontFamily HRESULT after
installed enumeration succeeds. Staged native references/buffers must close while
epoch/resolution entries and the original FontId remain valid. After provider
unset, native references return to baseline while the copied catalog still lists
the original families. A new snapshot reflects removal; the old one remains
readable after service close and owns only its explicit registry resource.

Synthetic tests use exact independent expected ordering for case-sensitive ASCII,
duplicates and UTF8 names. They check compact byte counts, bounded failure-atomic
copies, malformed/control names, source/union bounds, an exact 4096-name output
and 511/512-byte family-name boundaries.
They also cover empty results, native/enumeration failure, object/lease admission
cleanup, immutable old/new snapshots, alias/clone/take/weak and thread/foreign/
moved/closed parent guards. Every temporary native system snapshot closes once.

Fixture 56 independently rejects entity reads that copy FontNames, and is
registered in the complete compiler-rejection suite. All 28 tooling tests, focused
checked native, final checked/optimized portable and complete checked/optimized
runtime checks passed. Runtime includes 113 text/Windows and 951 wgpu ABI facts
plus 288 descriptor defaults. Prior compiler-rejection runs remain separately
recorded; no full 56-fixture sweep is inferred.
No new GPU run is required for copied family
enumeration; focused offscreen rendering evidence remains T131. No project window,
presentation, input injection or clipboard mutation.

Full physical glyph/row/paint/reporting/Window services and broad platform/language/
DPI/IME/accessibility/performance qualification remain. TEXT-08 stays unearned:
52/100 overall and 52/90 Windows (58% rounded), Kit excluded. The 57 grouped
contracts remain partial and audited API coverage stays unset.
