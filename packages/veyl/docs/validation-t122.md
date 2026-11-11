# T122 retained primary-face metric/query cache

T122 adapts selected pinned TextSystem/FontMetrics/glyph helper contracts into an
address-stable main-thread C3 service. FontId/GlyphId are checked copied values;
the private face, primary-file owner and fallback-policy owner remain in the
service. Existing Atlas selectors and renderer paths remain available through
`get_font_for_id`. See [API and limits](text-system.md).

An original metric font encodes `m` and `0` with deliberately different contours
and advances: at 20px, m bounds/advance are 18/20px and zero bounds/advance are
8/10px. A dedicated original OS/2 v2 table declares cap/x heights of 700/500
units; this avoids native heuristics for fields absent from earlier OS/2 versions.
Tooling independently checks table values, cmap deltas, glyph counts, advances,
extents, exact bytes and whole-font checksums. No external font is redistributed.

Actual native tests verify one retained face per admitted selector, exact hits
without another native face, source design values, signed/fractional scaling and
matching copied glyph output from the earlier scoped native query path. Private
native face shims forward the first real scalar/design requests and count them;
repeated/scaled queries run each native operation once. Injected native scalar
and design failures admit no failed corresponding query result. Real glyph-count
bounds reject an out-of-range ID before native access. Missing native family
admission leaves service count and tracked native references unchanged.

Primary ideal A advance remains 12px while actual calt shaping is 18px; disabling
calt yields a distinct selector/FontId and 12px shaped width. A missing primary B
still reports .notdef diagnostics while actual fallback width is 18px. Service
file/policy pins keep all sources live after the caller releases every owner.
The copied metric-font selector paints an ordinary responsive `m0m` Frame as
three rows at 22px. Parent registry close observes the service's explicit pins.
Clear invalidates previous IDs, closes faces before pins and retires now-unowned
sources. No atlas bytes/run entries are published by metric/shaping queries.

The fake provider separately tests constructor metric failure cleanup, immutable
snapshots, exact cache hits, fractional/em/ch/baseline helpers, primary missing
diagnostics, invalid scalar/ID/size admission, isolated-width options and later
configuration failure. Each scalar/design/width cache replaces entries at 64
without invalidating an earlier GlyphId. Closed/moved/foreign/thread/epoch guards
and 64-font pre-native capacity checks execute in optimized builds. Primary/policy
pins and every staged/retained face/layout close explicitly. These synthetic
counts establish cache/lifetime behavior, not native parsing or performance.

Verification commands, checked and optimized unchecked unless stated:

- `tools/check-text-system.ps1`: actual retained/native/failure queries and
  106 independent DirectWrite facts, including the ushort glyph-count return.
- `tools/check-portable.ps1`: shared core/UI and synthetic service cache/lifetimes.
- `tools/check-typography.ps1`: complete focused actual native typography.
- `tools/check.ps1 -Headless`: 27 tooling tests, 51 intended compile failures,
  checked/unchecked runtime, 106 DirectWrite / 951 wgpu facts, 288 wgpu defaults
  and final checked build.

No shader or row-raster behavior changes. Prior T121 color/wrapped GPU evidence
remains recorded separately; this increment adds CPU/native service evidence.
No project window, presentation, clipboard mutation or input injection is used.

Full retained line-cache/wrapper services, primary-resolution stacks/aliases,
global providers, missing-glyph reporting and Window/TextStyle/broad language/
DPI/IME/accessibility/performance/other-platform qualification remain. The wider
TEXT-08 category stays unearned: 52/100 overall, 52/90 Windows (58% rounded),
Kit excluded. Grouped audit contracts remain a partial ledger with coverage unset.
