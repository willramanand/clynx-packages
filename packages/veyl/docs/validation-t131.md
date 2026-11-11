# T131 transactional font additions

V166 adds TextSystem.add_fonts with borrowed FontBytes slices, and add_font_files
with existing explicit file owners. A complete batch stages copied byte resources,
flattened original/addition file pins and native aggregation before provider
publication. Successful publication uses the existing checked font-epoch change.
The new provider owns no recursive chain of previous collections.

The native test overwrites its original caller byte storage immediately after
addition, then resolves the authored regular face at 12 pixels. A later batch
contains a valid bold font followed by malformed bytes; failure must preserve the
provider epoch/FontId and native reference baseline. A second probe appends the
actual original collection successfully, then injects a failed native query on
the added file; partial builder/set/file references must close without publication.

Appending bold bytes preserves regular 12-pixel and adds bold 18-pixel advances.
Old 24-pixel AB and its two-row wrapper remain usable. Lazy cache refresh produces
the new 36-pixel bold AB. After obsolete independent line/wrapper owners release,
the old collection expires while its original file remains alive through flattened
replacement pins. Adding the metric family feeds an ordinary Frame layout/paint/
commit. Final unset retires that original file. An installed-family snapshot plus
64 repeated file additions exercises all 65 private native sources and preserves
installed/custom families. The cumulative 65th file rejects without mutation.
All tracked native references return to baseline.

Synthetic checks add empty-input no-op, valid-then-invalid byte staging, stale
later files, native extension failure, collection-object exhaustion, one-free-lease
late publication failure, epoch exhaustion, exact flattened file count, original
weak retirement, installed snapshot and every staged/admitted backend close.

Focused checked native, checked/optimized portable, complete checked/optimized
manifest runtime and 28 tooling tests passed. Runtime verification includes 113
text/Windows and 951 wgpu ABI facts plus 288 descriptor defaults.

Existing offscreen color-text regressions passed in both modes: 14 frames and
430,080 channel comparisons per mode, zero mismatches, maximum ideal error 1/255.
Wrapped-text regressions passed in both modes: 16 frames and 491,520 comparisons
per mode, zero mismatches, maximum ideal error 1/255.
Adapter: RTX 5090, driver 621.14, backend enum 6. These are focused
existing rendering cases, not broad driver qualification or a new font-addition
GPU oracle.

No shader, project window, presentation, input injection or clipboard mutation.
No new owning public type or compiler-rejection fixture; the registered rejection
count remains 55, with prior runs separately recorded. Broad platform/language/
DPI/IME/accessibility/performance qualification remains deferred. Full name,
physical glyph/row/paint/Window services remain; TEXT-08 stays unearned at
52/100 overall and 52/90 Windows (58% rounded), Kit excluded, 57 partial grouped
contracts and API coverage unset.
