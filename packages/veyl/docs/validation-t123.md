# T123 checked primary-font resolution

T123 adapts pinned GPUI's ten-font default order and direct/missing/fallback
cache distinctions. Full fallback selectors retain their own properties.
`font_id` stays strict; `resolve_font` returns the actual retained face identity.
See [API and C3 policy differences](text-system.md#primary-font-resolution).

Actual DirectWrite tests use original bundled metric/sparse fonts. Confirmed
family absence is distinguished from successful face construction. A private
injected failing HRESULT with zero exists output is explicitly not absence.
Resolved hits share the strict direct FontId and keep native owner counts stable;
the returned regular selector differs from the missing bold/italic request.
Metrics and a responsive `m0m` Frame use that actual selector. Empty-stack failure
does not invalidate an earlier face ID.

A configured stack explicitly pins its primary file and per-character fallback
policy before resolution. Caller source/policy owners can all be released; actual
B shaping still uses the fallback's 18px advance while primary B remains missing.
Clear expires face/cache epochs but retains stack pins. A cached resolved request
with an expired weak primary source rejects before the cache hit. Clearing faces
then replacing the stack releases the final policy/source resources; all tracked
native owners return to baseline.

The fake backend counts real cache admissions and attempts independently of
native font availability. Checks cover full-selector ordering, direct versus
resolved fallback candidate distinction, repeated negative/hit reuse, all-missing
faults, FIFO replacement at 64 entries, and 64-face capacity before native work.
Native infrastructure and metric-construction failures propagate without
negative-cache publication. Wrong-thread, copied-owner and closed guards execute.

Configuration tests cover a late stale selector, oversized lists and separate
primary-file/per-character-policy lease exhaustion after a first candidate was
staged. Failed replacement preserves prior configuration, releases staged pins
and leaves the final available lease reusable. Successful replacement preserves
issued FontIds while invalidating resolution mappings. These synthetic tests
establish ownership/cache behavior, not native parsing or performance.

Verification commands completed in both checked and optimized unchecked builds:

- `tools/check-text-system.ps1`: native retained/resolution ownership and 106
  independent Windows SDK facts.
- `tools/check-portable.ps1`: complete portable core/UI and synthetic resolution
  cache, failure and staged ownership checks.
- `tools/check-typography.ps1`: broader actual native typography regression.

Project-wide `tools/check.ps1 -Headless` completed in PowerShell 7.6.9: 27 tooling
tests, 51 intended compile failures, checked/unchecked runtime, 106 DirectWrite /
951 wgpu ABI facts, 288 wgpu defaults and final checked build.
The first attempt used legacy Windows PowerShell 5.1: checked runtime/tooling
passed, then Stop handling treated intended compiler stderr as a terminating
shell error before rejection assertions. No product change was made for that
host difference. The complete PowerShell 7 rerun exited successfully.

No shader, row-raster algorithm, runtime dependency or font fixture changes.
This increment performs CPU/native service checks; prior GPU evidence remains
recorded separately. No project window, presentation, input injection or clipboard
mutation is used. Family aliases, retained line/wrapper/provider services,
missing-glyph reporting, full TextStyle/Window and broad font/language/DPI/IME/
accessibility/performance/non-Windows qualification remain. TEXT-08 stays unearned:
52/100 overall and 52/90 Windows (58% rounded), Kit excluded. The 57 grouped audit
contracts remain partial; audited API coverage is unset.
